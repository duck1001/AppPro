//
//  ADHelper.m
//  AppData
//
//  Created by Fouad Raheb on 6/29/20.
//

#import "ADHelper.h"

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
                if ([container isKindOfClass:[NSURL class]]) [items addObject:container];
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

+ (void)clearCachesOfRunningApplicationsWithCompletion:(void (^)(NSInteger, NSString *))completion {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray *containers = [self runningApplicationContainers];
        NSInteger cleaned = 0;
        unsigned long long freed = 0;

        for (NSURL *container in containers) {
            NSArray *targets = @[[container URLByAppendingPathComponent:@"Library/Caches"],
                                 [container URLByAppendingPathComponent:@"tmp"]];
            BOOL didClean = NO;
            for (NSURL *dir in targets) {
                if (![fm fileExistsAtPath:dir.path]) continue;
                freed += [self directorySize:dir];
                NSArray *children = [fm contentsOfDirectoryAtURL:dir includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
                for (NSURL *child in children) {
                    if ([fm removeItemAtURL:child error:nil]) didClean = YES;
                }
            }
            if (didClean) cleaned++;
        }

        NSString *formatted = [NSByteCountFormatter stringFromByteCount:(long long)freed countStyle:NSByteCountFormatterCountStyleFile];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(cleaned, formatted);
        });
    });
}


+ (NSArray *)applicationShortcutItems {
    NSMutableArray *items = [NSMutableArray array];

    SBSApplicationShortcutItem *appItem = [self applicationShortcutItem];
    if (appItem) [items addObject:appItem];

    SBSApplicationShortcutItem *clearItem = [[NSClassFromString(@"SBSApplicationShortcutItem") alloc] init];
    clearItem.localizedTitle = @"清理全部缓存";
    clearItem.type = kSBApplicationShortcutClearCachesType;
    NSData *iconData = nil;
    if (@available(iOS 13.0, *)) {
        UIImage *image = [self sfSymbol:@"sparkles" pointSize:26];
        if (image) iconData = UIImagePNGRepresentation(image);
    }
    if (iconData) {
        SBSApplicationShortcutCustomImageIcon *iconImage = [[NSClassFromString(@"SBSApplicationShortcutCustomImageIcon") alloc] initWithImagePNGData:iconData];
        [clearItem setIcon:iconImage];
    }
    if (clearItem) [items addObject:clearItem];
    return items;
}

@end
