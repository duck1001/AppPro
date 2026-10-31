//
//  ADHelper.m
//  AppData
//
//  Created by Fouad Raheb on 6/29/20.
//

#import "ADHelper.h"
#import "ADZipArchive.h"

#import <dlfcn.h>

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)installApplication:(NSURL *)appBundleURL withOptions:(NSDictionary *)options;
@end

@interface ADHelper ()
@property (nonatomic, strong) NSBundle *resoucesBundle;

+ (NSURL *)URLWithScheme:(NSString *)scheme path:(NSString *)encodedPath;
+ (void)openCandidateURLs:(NSArray<NSURL *> *)urls atIndex:(NSUInteger)index fromController:(UIViewController *)controller;
+ (void)showOpenDirectoryFailureFromController:(UIViewController *)controller;
@end

@implementation ADHelper


+ (NSString *)primaryJBRoot {
    // 插件自身就装在 jbroot 里：从 dyld 记录的镜像路径反推，不依赖枚举目录
    // （SpringBoard 沙盒下列不出 .jbroot-* 条目，枚举并不可靠）
    Dl_info info;
    if (dladdr((__bridge const void *)self, &info) && info.dli_fname) {
        NSString *imagePath = [NSString stringWithUTF8String:info.dli_fname];
        for (NSString *marker in @[@"/Library/MobileSubstrate/DynamicLibraries/",
                                   @"/Library/TweakInject/",
                                   @"/usr/lib/",
                                   @"/Library/"]) {
            NSRange range = [imagePath rangeOfString:marker];
            if (range.location == NSNotFound || range.location == 0) continue;
            return [imagePath substringToIndex:range.location];
        }
    }
    // 兜底：/var/jb 符号链接
    if ([[NSFileManager defaultManager] fileExistsAtPath:@"/var/jb"]) return @"/var/jb";
    return nil;
}

+ (NSArray<NSString *> *)jbrootPaths {
    static NSArray *cached;
    static NSDate *cachedAt;
    // 同一次运行里 10 秒内复用（重启后 dylib 会重载，静态变量归零，不存在跨重启脏缓存）
    if (cached && cachedAt && -[cachedAt timeIntervalSinceNow] > -10) return cached;

    NSMutableArray *roots = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];

    // 0) 从插件自身镜像反推，最可靠
    NSString *primary = [self primaryJBRoot];
    if (primary.length) [roots addObject:primary];

    // 1) /var/mobile/Containers/Shared/AppGroup/.jbroot-*
    for (NSString *name in [fm contentsOfDirectoryAtPath:@"/var/mobile/Containers/Shared/AppGroup" error:nil]) {
        if ([name hasPrefix:@".jbroot-"]) {
            [roots addObject:[@"/var/mobile/Containers/Shared/AppGroup" stringByAppendingPathComponent:name]];
        }
    }
    // 2) /var/containers/Bundle/Application/.jbroot-*
    for (NSString *name in [fm contentsOfDirectoryAtPath:@"/var/containers/Bundle/Application" error:nil]) {
        if ([name hasPrefix:@".jbroot-"]) {
            [roots addObject:[@"/var/containers/Bundle/Application" stringByAppendingPathComponent:name]];
        }
    }
    // 3) /var/jb 符号链接（如果存在，指向当前 jbroot）
    if ([fm fileExistsAtPath:@"/var/jb"]) [roots addObject:@"/var/jb"];
    // 4) 环境变量
    NSString *env = NSProcessInfo.processInfo.environment[@"JBROOT"];
    if (env.length) [roots addObject:env];

    // 去重，保持顺序
    NSMutableArray *unique = [NSMutableArray array];
    for (NSString *root in roots) {
        if (!root.length) continue;
        if (![unique containsObject:root]) [unique addObject:root];
    }

    cached = [unique copy];
    cachedAt = [NSDate date];
    return cached;
}

+ (UIViewController *)topViewController {
    UIWindow *window = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isKeyWindow) { window = w; break; }
        }
        if (window) break;
    }
    if (!window) window = [UIApplication sharedApplication].windows.firstObject;

    UIViewController *controller = window.rootViewController;
    while (controller.presentedViewController && !controller.presentedViewController.isBeingDismissed) {
        controller = controller.presentedViewController;
    }
    if ([controller isKindOfClass:[UINavigationController class]]) {
        controller = ((UINavigationController *)controller).topViewController;
    } else if ([controller isKindOfClass:[UITabBarController class]]) {
        controller = ((UITabBarController *)controller).selectedViewController ?: controller;
    }
    return controller ?: window.rootViewController;
}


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
    if (!url.path.length) {
        [self showOpenDirectoryFailureFromController:controller];
        return;
    }

    // URLPathAllowedCharacterSet 保留 "/"，空格/中文会被编码，Filza 能正确解析
    NSString *encodedPath = [url.path stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]] ?: url.path;

    NSMutableArray<NSURL *> *candidates = [NSMutableArray array];
    ADFileManagerKind preferred = [ADSettings fileManager];
    if (preferred == ADFileManagerKindFila) {
        [candidates addObject:[self URLWithScheme:@"fila" path:encodedPath]];
        [candidates addObject:[NSURL URLWithString:[NSString stringWithFormat:@"fila://open?path=%@",
                                                    [encodedPath stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]] ?: encodedPath]]];
        [candidates addObject:[self URLWithScheme:@"filza" path:encodedPath]];
    } else {
        [candidates addObject:[self URLWithScheme:@"filza" path:encodedPath]];
        [candidates addObject:[self URLWithScheme:@"fila" path:encodedPath]];
    }
    [candidates addObject:[NSURL URLWithString:[@"ifile://file://" stringByAppendingString:encodedPath]]];

    [self openCandidateURLs:candidates atIndex:0 fromController:controller];
}

/// 依次尝试候选 scheme，全都打不开才提示
+ (void)openCandidateURLs:(NSArray<NSURL *> *)urls atIndex:(NSUInteger)index fromController:(UIViewController *)controller {
    if (index >= urls.count) {
        [self showOpenDirectoryFailureFromController:controller];
        return;
    }
    NSURL *candidate = urls[index];
    if (!candidate || !candidate.scheme.length) {
        [self openCandidateURLs:urls atIndex:index + 1 fromController:controller];
        return;
    }
    [[UIApplication sharedApplication] openURL:candidate options:@{} completionHandler:^(BOOL success) {
        if (success) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self openCandidateURLs:urls atIndex:index + 1 fromController:controller];
        });
    }];
}

+ (NSURL *)URLWithScheme:(NSString *)scheme path:(NSString *)encodedPath {
    // filza://view/var/mobile/... 这种形式，路径部分保持 "/" 不转义
    return [NSURL URLWithString:[NSString stringWithFormat:@"%@://view%@", scheme, encodedPath]];
}

+ (void)showOpenDirectoryFailureFromController:(UIViewController *)controller {
    NSString *selected = [ADSettings titleForFileManager:[ADSettings fileManager]];
    NSString *message = [NSString stringWithFormat:@"需要安装 %@ 才能打开所选目录（也可以在 App Pro 设置里切换 Filza / Fila）。", selected];
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *host = controller ?: [self topViewController];
        if (!host) return;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"App Pro"
                                                                       message:message
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [host presentViewController:alert animated:YES completion:nil];
    });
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
    if (image) return image;
    return fallbackName.length ? [self imageNamed:fallbackName] : nil;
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

                // 只跳过固件自带 + jbroot 里的系统位应用；/Applications 下的 deb 应用照常清理
                NSURL *bundleURL = [proxy respondsToSelector:@selector(bundleURL)] ? [proxy valueForKey:@"bundleURL"] : nil;
                NSString *bundlePath = [bundleURL isKindOfClass:[NSURL class]] ? bundleURL.path : @"";
                BOOL systemApp = [bundlePath hasPrefix:@"/System/"];
                if (!systemApp) {
                    for (NSString *root in [self jbrootPaths]) {
                        if ([bundlePath hasPrefix:root] && [bundlePath containsString:@"/Applications/"]) {
                            systemApp = YES; break;
                        }
                    }
                }
                if (systemApp) continue;

                [items addObject:container];
            }
        }
    }
    return items;
}

+ (void)clearDirectoryContents:(NSURL *)dir {
    NSFileManager *fm = [NSFileManager defaultManager];
    // 不清隐藏文件会导致"清完体积还在"，和面板里的清缓存保持一致
    NSArray *children = [fm contentsOfDirectoryAtURL:dir includingPropertiesForKeys:nil options:0 error:nil];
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
                                                        options:0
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
                    if (did && appBytes > 0) cleaned++;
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

+ (BOOL)installAppBundleAtPath:(NSString *)appPath error:(NSString **)errorMessage {
    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    id workspace = [workspaceClass respondsToSelector:@selector(defaultWorkspace)] ? [workspaceClass performSelector:@selector(defaultWorkspace)] : nil;
    SEL installSel = @selector(installApplication:withOptions:);
    if (!workspace || ![workspace respondsToSelector:installSel]) {
        if (errorMessage) *errorMessage = @"系统不支持安装接口";
        return NO;
    }

    typedef BOOL (*ADInstallFn)(id, SEL, NSURL *, NSDictionary *);
    ADInstallFn function = (ADInstallFn)[workspace methodForSelector:installSel];
    if (!function) {
        if (errorMessage) *errorMessage = @"安装接口不可用";
        return NO;
    }

    NSURL *appURL = [NSURL fileURLWithPath:appPath];
    // 覆盖安装：同 bundle id，保留数据容器；允许降级
    NSArray<NSDictionary *> *optionSets = @[
        @{@"ApplicationType": @"User", @"IsUserInitiated": @YES, @"AllowDowngrade": @YES},
        @{@"ApplicationType": @"User"},
        @{}
    ];
    for (NSDictionary *options in optionSets) {
        @try {
            if (function(workspace, installSel, appURL, options)) return YES;
        } @catch (NSException *exception) {
            NSLog(@"[AppPro] install threw: %@", exception);
        }
    }
    if (errorMessage) *errorMessage = @"installd 拒绝安装";
    return NO;
}

+ (void)installIPAAtPath:(NSString *)path completion:(void (^)(BOOL, NSString *))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        void (^finish)(BOOL, NSString *) = ^(BOOL ok, NSString *message) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(ok, message);
            });
        };

        if (!path.length) {
            finish(NO, @"安装包路径无效");
            return;
        }

        NSString *workDir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"AppProIPA"];
        NSFileManager *manager = [NSFileManager defaultManager];
        [manager removeItemAtPath:workDir error:nil];
        [manager createDirectoryAtPath:workDir withIntermediateDirectories:YES attributes:nil error:nil];

        NSError *unzipError = nil;
        BOOL extracted = [ADZipArchive extractArchiveAtPath:path toDirectory:workDir error:&unzipError];

        NSString *payload = [workDir stringByAppendingPathComponent:@"Payload"];
        NSString *appPath = nil;
        for (NSString *item in [manager contentsOfDirectoryAtPath:payload error:nil]) {
            if ([[item pathExtension].lowercaseString isEqualToString:@"app"]) {
                appPath = [payload stringByAppendingPathComponent:item];
                break;
            }
        }
        if (!appPath) {
            [manager removeItemAtPath:workDir error:nil];
            NSString *message = unzipError.localizedDescription.length
                ? unzipError.localizedDescription
                : (extracted ? @"安装包里没有 Payload/*.app" : @"解包失败");
            finish(NO, message);
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *reason = nil;
            BOOL ok = [self installAppBundleAtPath:appPath error:&reason];
            // 装完把解包出来的整份 App 删掉，别把 tmp 撑爆
            [[NSFileManager defaultManager] removeItemAtPath:workDir error:nil];
            finish(ok, reason);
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

+ (BOOL)isSystemAppBundle:(NSString *)bundleIdentifier {
    Class proxyClass = NSClassFromString(@"LSApplicationProxy");
    id proxy = [proxyClass respondsToSelector:@selector(applicationProxyForIdentifier:)]
        ? [proxyClass performSelector:@selector(applicationProxyForIdentifier:) withObject:bundleIdentifier]
        : nil;
    NSURL *bundleURL = [proxy respondsToSelector:@selector(bundleURL)] ? [proxy valueForKey:@"bundleURL"] : nil;
    NSString *path = [bundleURL isKindOfClass:[NSURL class]] ? bundleURL.path : @"";
    for (NSString *prefix in @[@"/System/", @"/Applications/", @"/var/jb/Applications/"]) {
        if ([path hasPrefix:prefix]) return YES;
    }
    return NO;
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

    if ([ADSettings shortcutRootHideEnabled] && bundleIdentifier.length && [self rootHideAvailable] && ![self isSystemAppBundle:bundleIdentifier]) {
        BOOL blacklisted = [self isBlacklisted:bundleIdentifier];
        [items addObject:[self shortcutItemWithTitle:(blacklisted ? @"移出 RootHide 黑名单" : @"加入 RootHide 黑名单")
                                                type:(blacklisted ? kSBApplicationShortcutBlacklistRemoveType : kSBApplicationShortcutBlacklistAddType)
                                              symbol:(blacklisted ? @"shield.slash" : @"shield.lefthalf.filled")]];
    }
    return items;
}

@end
