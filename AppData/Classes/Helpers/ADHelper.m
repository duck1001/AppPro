//
//  ADHelper.m
//  AppData
//
//  Created by Fouad Raheb on 6/29/20.
//

#import "ADHelper.h"

#import <spawn.h>
#import <sys/wait.h>

extern char **environ;

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)installApplication:(NSURL *)appBundleURL withOptions:(NSDictionary *)options;
@end

@interface ADHelper ()
@property (nonatomic, strong) NSBundle *resoucesBundle;
@end

@implementation ADHelper

+ (instancetype)sharedInstance {
    static dispatch_once_t p = 0;
    __strong static ADHelper *_sharedInstance = nil;
    dispatch_once(&p, ^{
        _sharedInstance = [[self alloc] init];
        // Create resources bundle
        NSString *jbroot = @"/";
        if ([[NSFileManager defaultManager] fileExistsAtPath:@"/var/jb"]) jbroot = @"/var/jb";
        NSString *resPath = [jbroot stringByAppendingPathComponent:@"Library/Application Support/AppData/Resources.bundle"];
        _sharedInstance.resoucesBundle = [NSBundle bundleWithPath:resPath];
    });
    return _sharedInstance;
}

#pragma mark - Resources

+ (UIImage *)imageNamed:(NSString *)imageName {
    return [UIImage imageNamed:imageName inBundle:ADHelper.sharedInstance.resoucesBundle];
}

#pragma mark - Helpers

+ (void)openDirectoryAtURL:(NSURL *)url fromController:(UIViewController *)controller {
    NSString *path = [url.path stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    if ([[UIApplication sharedApplication] canOpenURL:[NSURL URLWithString:@"filza://"]]) {
        NSURL *filzaURL = [NSURL URLWithString:[@"filza://view" stringByAppendingString:path]];
        [[UIApplication sharedApplication] openURL:filzaURL options:@{} completionHandler:nil];
    } else if ([[UIApplication sharedApplication] canOpenURL:[NSURL URLWithString:@"ifile://"]]) {
        NSURL *ifileURL = [NSURL URLWithString:[@"ifile://file://" stringByAppendingString:path]];
        [[UIApplication sharedApplication] openURL:ifileURL options:@{} completionHandler:nil];
    } else {
        UIAlertController *alertController = [UIAlertController alertControllerWithTitle:@"App Pro" message:@"需要安装 Filza 才能打开所选目录" preferredStyle:UIAlertControllerStyleAlert];
        [alertController addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [controller presentViewController:alertController animated:YES completion:nil];
    }
}

+ (SBSApplicationShortcutItem *)applicationShortcutItem {
    SBSApplicationShortcutItem *shortcutItem = [[NSClassFromString(@"SBSApplicationShortcutItem") alloc] init];
    shortcutItem.localizedTitle = @"App Pro";
    shortcutItem.type = kSBApplicationShortcutItemType;
    
    NSData *imageData = nil;
    if (@available(iOS 13, *)) {
        if ([UITraitCollection currentTraitCollection].userInterfaceStyle == UIUserInterfaceStyleDark) {
            imageData = UIImagePNGRepresentation([[self imageNamed:@"AppDataIconWhite"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]);
        } else {
            imageData = UIImagePNGRepresentation([[self imageNamed:@"AppDataIcon"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]);
        }
    } else {
        imageData = UIImagePNGRepresentation([[self imageNamed:@"AppDataIcon12"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]);
    }
    if (imageData) {
        SBSApplicationShortcutCustomImageIcon *iconImage = [[NSClassFromString(@"SBSApplicationShortcutCustomImageIcon") alloc] initWithImagePNGData:imageData];
        [shortcutItem setIcon:iconImage];
    }
    return shortcutItem;
}


#pragma mark - SF Symbols

+ (UIImage *)sfSymbol:(NSString *)symbolName pointSize:(CGFloat)pointSize {
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightMedium];
        UIImage *image = [UIImage systemImageNamed:symbolName withConfiguration:config];
        if (image) return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    return nil;
}

+ (UIImage *)actionImage:(NSString *)symbolName fallback:(NSString *)fallbackName {
    UIImage *image = nil;
    if (@available(iOS 13.0, *)) {
        image = [self sfSymbol:symbolName pointSize:20.0];
    }
    return image ?: [self imageNamed:fallbackName];
}


#pragma mark - 运行中 App 缓存清理

+ (NSArray *)runningApplicationContainers {
    NSMutableArray *items = [NSMutableArray array];

    Class controllerClass = NSClassFromString(@"SBApplicationController");
    id controller = [controllerClass respondsToSelector:@selector(sharedInstance)] ? [controllerClass performSelector:@selector(sharedInstance)] : nil;
    SEL allSel = NSSelectorFromString(@"allApplications");
    if (controller && [controller respondsToSelector:allSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        id apps = [controller performSelector:allSel];
#pragma clang diagnostic pop
        if ([apps isKindOfClass:[NSArray class]]) {
            for (id app in (NSArray *)apps) {
                NSString *bundleID = [app respondsToSelector:@selector(bundleIdentifier)] ? [app valueForKey:@"bundleIdentifier"] : nil;
                if (![bundleID isKindOfClass:[NSString class]] || bundleID.length == 0) continue;

                // 只处理用户安装的 App（App Store / 巨魔），系统应用与守护进程一律跳过
                if ([bundleID hasPrefix:@"com.apple."] || [bundleID hasPrefix:@"com.opa334."]) continue;

                // 拿不到运行状态时按运行中处理：清缓存本身无副作用
                BOOL running = YES;
                if ([app respondsToSelector:NSSelectorFromString(@"isRunning")]) {
                    running = [[app valueForKey:@"isRunning"] boolValue];
                }
                if (!running) continue;

                Class proxyClass = NSClassFromString(@"LSApplicationProxy");
                id proxy = [proxyClass respondsToSelector:@selector(applicationProxyForIdentifier:)]
                    ? [proxyClass performSelector:@selector(applicationProxyForIdentifier:) withObject:bundleID]
                    : nil;
                NSURL *container = [proxy respondsToSelector:@selector(dataContainerURL)] ? [proxy valueForKey:@"dataContainerURL"] : nil;
                if (![container isKindOfClass:[NSURL class]]) continue;

                // 系统应用本体在 /System 或 /Applications 下，容器不参与清理
                NSURL *bundleURL = [proxy respondsToSelector:@selector(bundleURL)] ? [proxy valueForKey:@"bundleURL"] : nil;
                NSString *bundlePath = [bundleURL isKindOfClass:[NSURL class]] ? bundleURL.path : @"";
                if ([bundlePath hasPrefix:@"/System/"] || [bundlePath hasPrefix:@"/Applications/"] || [bundlePath hasPrefix:@"/var/jb/Applications/"]) continue;

                [items addObject:container];
            }
        }
    }
    return items;
}

+ (unsigned long long)directorySize:(NSURL *)url {
    unsigned long long total = 0;
    NSDirectoryEnumerator *en = [[NSFileManager defaultManager] enumeratorAtURL:url
                                                    includingPropertiesForKeys:@[NSURLFileSizeKey]
                                                                       options:0
                                                                  errorHandler:nil];
    for (NSURL *file in en) {
        NSNumber *size = nil;
        [file getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
        total += size.unsignedLongLongValue;
    }
    return total;
}

+ (void)clearDirectoryContents:(NSURL *)dir {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *children = [fm contentsOfDirectoryAtURL:dir includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
    for (NSURL *child in children) {
        [fm removeItemAtURL:child error:nil];
    }
}

+ (NSString *)formattedBytes:(unsigned long long)bytes {
    if (bytes == 0) return @"0 KB";
    NSByteCountFormatter *formatter = [[NSByteCountFormatter alloc] init];
    formatter.countStyle = NSByteCountFormatterCountStyleFile;
    formatter.allowedUnits = NSByteCountFormatterUseKB | NSByteCountFormatterUseMB | NSByteCountFormatterUseGB;
    formatter.zeroPadsFractionDigits = NO;
    return [formatter stringFromByteCount:(long long)bytes];
}

+ (unsigned long long)sizeOfDirectory:(NSURL *)url {
    if (!url.path.length) return 0;
    NSFileManager *manager = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![manager fileExistsAtPath:url.path isDirectory:&isDir]) return 0;
    if (!isDir) return [[[manager attributesOfItemAtPath:url.path error:nil] objectForKey:NSFileSize] unsignedLongLongValue];

    unsigned long long total = 0;
    NSDirectoryEnumerator *enumerator = [manager enumeratorAtURL:url
                                     includingPropertiesForKeys:@[NSURLFileSizeKey, NSURLIsRegularFileKey]
                                                        options:NSDirectoryEnumerationSkipsHiddenFiles
                                                   errorHandler:nil];
    for (NSURL *file in enumerator) {
        NSNumber *size = nil;
        [file getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
        total += size.unsignedLongLongValue;
    }
    return total;
}

+ (void)clearCachesOfRunningApplicationsWithProgress:(void (^)(NSInteger, NSInteger, unsigned long long))progress
                                          completion:(void (^)(NSInteger, unsigned long long))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *containers = [self runningApplicationContainers];
        NSInteger total = containers.count;
        if (total == 0) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (progress) progress(0, 0, 0);
                if (completion) completion(0, 0);
            });
            return;
        }

        dispatch_group_t group = dispatch_group_create();
        dispatch_queue_t queue = dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0);
        __block NSInteger done = 0;
        __block NSInteger cleaned = 0;
        __block unsigned long long bytes = 0;
        NSObject *lock = [NSObject new];

        for (NSURL *container in containers) {
            dispatch_group_async(group, queue, ^{
                BOOL did = NO;
                unsigned long long appBytes = 0;
                for (NSURL *dir in @[[container URLByAppendingPathComponent:@"Library/Caches"],
                                     [container URLByAppendingPathComponent:@"tmp"]]) {
                    if (![[NSFileManager defaultManager] fileExistsAtPath:dir.path]) continue;
                    appBytes += [self sizeOfDirectory:dir];
                    [self clearDirectoryContents:dir];
                    did = YES;
                }
                @synchronized (lock) {
                    done++;
                    if (did) cleaned++;
                    bytes += appBytes;
                    NSInteger d = done, t = total;
                    unsigned long long b = bytes;
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (progress) progress(d, t, b);
                    });
                }
            });
        }

        dispatch_group_notify(group, dispatch_get_main_queue(), ^{
            if (completion) completion(cleaned, bytes);
        });
    });
}

+ (void)clearCachesOfRunningApplicationsWithCompletion:(void (^)(NSInteger, NSString *))completion {
    [self clearCachesOfRunningApplicationsWithProgress:nil completion:^(NSInteger count, unsigned long long bytes) {
        if (completion) completion(count, [self formattedBytes:bytes]);
    }];
}


#pragma mark - IPA 安装（原地覆盖）

+ (NSString *)unzipPath {
    for (NSString *path in @[@"/var/jb/usr/bin/unzip", @"/usr/bin/unzip", @"/bin/unzip"]) {
        if ([[NSFileManager defaultManager] isExecutableFileAtPath:path]) return path;
    }
    return nil;
}

+ (NSDictionary *)infoPlistForIPAAtPath:(NSString *)path {
    NSString *unzip = [self unzipPath];
    if (!unzip || !path.length) return nil;

    NSString *workDir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"AppProMeta"];
    NSFileManager *manager = [NSFileManager defaultManager];
    [manager removeItemAtPath:workDir error:nil];
    [manager createDirectoryAtPath:workDir withIntermediateDirectories:YES attributes:nil error:nil];

    pid_t pid = 0;
    const char *argv[] = {unzip.UTF8String, "-q", "-o", path.UTF8String, "Payload/*.app/Info.plist", "-d", workDir.UTF8String, NULL};
    if (posix_spawn(&pid, unzip.UTF8String, NULL, NULL, (char *const *)argv, environ) != 0) return nil;
    int waitStatus = 0;
    waitpid(pid, &waitStatus, 0);

    NSString *payload = [workDir stringByAppendingPathComponent:@"Payload"];
    for (NSString *item in [manager contentsOfDirectoryAtPath:payload error:nil]) {
        if (![[item pathExtension].lowercaseString isEqualToString:@"app"]) continue;
        NSString *plistPath = [[payload stringByAppendingPathComponent:item] stringByAppendingPathComponent:@"Info.plist"];
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:plistPath];
        if ([info isKindOfClass:[NSDictionary class]]) {
            [manager removeItemAtPath:workDir error:nil];
            return info;
        }
    }
    [manager removeItemAtPath:workDir error:nil];
    return nil;
}

+ (void)installIPAAtPath:(NSString *)path completion:(void (^)(BOOL, NSString *))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        void (^finish)(BOOL, NSString *) = ^(BOOL ok, NSString *message) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(ok, message);
            });
        };

        NSString *unzip = [self unzipPath];
        if (!unzip) {
            finish(NO, @"缺少 unzip，无法解包 IPA");
            return;
        }

        NSString *workDir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"AppProIPA"];
        [[NSFileManager defaultManager] removeItemAtPath:workDir error:nil];
        [[NSFileManager defaultManager] createDirectoryAtPath:workDir withIntermediateDirectories:YES attributes:nil error:nil];

        pid_t pid = 0;
        const char *argv[] = {unzip.UTF8String, "-q", "-o", path.UTF8String, "-d", workDir.UTF8String, NULL};
        int status = posix_spawn(&pid, unzip.UTF8String, NULL, NULL, (char *const *)argv, environ);
        if (status != 0) {
            finish(NO, @"解包失败");
            return;
        }
        int waitStatus = 0;
        waitpid(pid, &waitStatus, 0);

        NSString *payload = [workDir stringByAppendingPathComponent:@"Payload"];
        NSArray *items = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:payload error:nil];
        NSString *appPath = nil;
        for (NSString *item in items) {
            if ([[item pathExtension].lowercaseString isEqualToString:@"app"]) {
                appPath = [payload stringByAppendingPathComponent:item];
                break;
            }
        }
        if (!appPath) {
            finish(NO, @"IPA 结构异常");
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
            id workspace = [workspaceClass respondsToSelector:@selector(defaultWorkspace)] ? [workspaceClass performSelector:@selector(defaultWorkspace)] : nil;
            SEL installSel = @selector(installApplication:withOptions:);
            BOOL ok = NO;
            if (workspace && [workspace respondsToSelector:installSel]) {
                typedef BOOL (*ADInstallFn)(id, SEL, NSURL *, NSDictionary *);
                ADInstallFn function = (ADInstallFn)[workspace methodForSelector:installSel];
                if (function) ok = function(workspace, installSel, [NSURL fileURLWithPath:appPath], nil);
            }
            if (completion) completion(ok, ok ? nil : @"installd 拒绝安装");
        });
    });
}

#pragma mark - 长按菜单项（实时状态）

+ (NSString *)bundleIdentifierForIconView:(id)iconView {
    @try {
        id icon = [iconView respondsToSelector:@selector(icon)] ? [iconView valueForKey:@"icon"] : nil;
        id application = [icon respondsToSelector:@selector(application)] ? [icon valueForKey:@"application"] : nil;
        NSString *bundleID = [application respondsToSelector:@selector(bundleIdentifier)] ? [application valueForKey:@"bundleIdentifier"] : nil;
        if ([bundleID isKindOfClass:[NSString class]] && bundleID.length) return bundleID;
    } @catch (NSException *e) {}
    return nil;
}

+ (SBSApplicationShortcutItem *)shortcutItemWithTitle:(NSString *)title type:(NSString *)type symbol:(NSString *)symbol {
    SBSApplicationShortcutItem *item = [[NSClassFromString(@"SBSApplicationShortcutItem") alloc] init];
    item.localizedTitle = title;
    item.type = type;
    NSData *iconData = nil;
    if (@available(iOS 13.0, *)) {
        UIImage *image = [self sfSymbol:symbol pointSize:26];
        if (image) iconData = UIImagePNGRepresentation(image);
    }
    if (iconData) {
        SBSApplicationShortcutCustomImageIcon *iconImage = [[NSClassFromString(@"SBSApplicationShortcutCustomImageIcon") alloc] initWithImagePNGData:iconData];
        [item setIcon:iconImage];
    }
    return item;
}

+ (BOOL)rootHideAvailable {
    Class managerClass = NSClassFromString(@"ADRoothideManager");
    id manager = [managerClass respondsToSelector:@selector(sharedInstance)] ? [managerClass performSelector:@selector(sharedInstance)] : nil;
    if (!manager) return NO;
    typedef BOOL (*ADBoolFn)(id, SEL);
    ADBoolFn function = (ADBoolFn)[manager methodForSelector:@selector(isAvailable)];
    return function ? function(manager, @selector(isAvailable)) : NO;
}

+ (BOOL)isBlacklisted:(NSString *)bundleID {
    Class managerClass = NSClassFromString(@"ADRoothideManager");
    id manager = [managerClass respondsToSelector:@selector(sharedInstance)] ? [managerClass performSelector:@selector(sharedInstance)] : nil;
    if (!manager) return NO;
    typedef BOOL (*ADBoolArgFn)(id, SEL, NSString *);
    ADBoolArgFn function = (ADBoolArgFn)[manager methodForSelector:@selector(isAppBlacklisted:)];
    return function ? function(manager, @selector(isAppBlacklisted:), bundleID) : NO;
}

+ (NSArray *)applicationShortcutItems {
    return [self applicationShortcutItemsForBundleIdentifier:nil];
}

+ (NSArray *)applicationShortcutItemsForBundleIdentifier:(NSString *)bundleIdentifier {
    NSMutableArray *items = [NSMutableArray array];

    SBSApplicationShortcutItem *appItem = [self applicationShortcutItem];
    if (appItem) [items addObject:appItem];

    if ([ADSettings shortcutClearCachesEnabled]) {
        [items addObject:[self shortcutItemWithTitle:@"清理 app 缓存"
                                                type:kSBApplicationShortcutClearCachesType
                                              symbol:@"sparkles"]];
    }

    if ([ADSettings shortcutRootHideEnabled] && bundleIdentifier.length && [self rootHideAvailable]) {
        BOOL blacklisted = [self isBlacklisted:bundleIdentifier];
        [items addObject:[self shortcutItemWithTitle:(blacklisted ? @"移出 RootHide 黑名单" : @"加入 RootHide 黑名单")
                                                type:(blacklisted ? kSBApplicationShortcutBlacklistRemoveType : kSBApplicationShortcutBlacklistAddType)
                                              symbol:(blacklisted ? @"shield.slash" : @"shield.lefthalf.filled")]];
    }
    return items;
}

@end
