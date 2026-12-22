//
//  ADAppData.m
//  AppData
//
//  Created by Fouad Raheb on 6/28/20.
//

#import "ADAppData.h"
#import "ADTCC.h"
#import "ADTerminator.h"
#import "NRFileManager.h"

#import <unistd.h>
#import <stdlib.h>
#import <dlfcn.h>
#import <Foundation/Foundation.h>


/// iTunesMetadata.plist 可能在 .app 里，也可能在 .app 上一层的容器目录（App Store 安装的都在上一层）
static NSDictionary *ADITunesMetadataForBundleURL(NSURL *bundleURL) {
    if (![bundleURL isKindOfClass:[NSURL class]] || !bundleURL.path.length) return nil;
    NSArray<NSString *> *paths = @[
        [bundleURL.path stringByAppendingPathComponent:@"iTunesMetadata.plist"],
        [[bundleURL.path stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"iTunesMetadata.plist"],
    ];
    for (NSString *path in paths) {
        NSDictionary *metadata = [NSDictionary dictionaryWithContentsOfFile:path];
        if ([metadata isKindOfClass:[NSDictionary class]]) return metadata;
    }
    return nil;
}

/// CLLocationManager 的私有类方法统一回主线程调用（后台队列里 dispatch_sync 过去）
static void ADResetLocationPermissionsForBundle(NSString *bundleIdentifier) {
    if (!bundleIdentifier.length) return;
    void (^block)(void) = ^{
        [CLLocationManager setAuthorizationStatusByType:kCLAuthorizationStatusNotDetermined forBundleIdentifier:bundleIdentifier];
    };
    if ([NSThread isMainThread]) block();
    else dispatch_sync(dispatch_get_main_queue(), block);
}

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)uninstallApplication:(NSString *)bundleIdentifier withOptions:(id)options;
@end

@interface ADAppData ()
@property (nonatomic, strong) SBApplication *sbApplication;

@property (nonatomic, strong) LSApplicationProxy *appProxy;

/// installType 要探路径、查收据、扫 jbroot，面板里每行都会问一次，算一遍缓存起来
@property (nonatomic, assign) BOOL installTypeResolved;
@property (nonatomic, assign) ADAppInstallType cachedInstallType;
@end

@implementation ADAppData

#pragma mark - Helpers

+ (SBApplication *)sbApplicationForBundleIdentifier:(NSString *)bundleIdentifier {
    if ([[NSClassFromString(@"SBApplicationController") sharedInstance] respondsToSelector:@selector(applicationWithBundleIdentifier:)]) {
        return [[NSClassFromString(@"SBApplicationController") sharedInstance] applicationWithBundleIdentifier:bundleIdentifier];
    }
    return nil;
}

#pragma mark - Initializers

+ (ADAppData *)appDataForBundleIdentifier:(NSString *)bundleIdentifier iconImage:(UIImage *)iconImage {
    ADAppData *data = [[ADAppData alloc] initWithBundleIdentifier:bundleIdentifier];
    data.iconImage = iconImage;
    return data;
}

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier {
    if (self = [super init]) {
        self.sbApplication = [self.class sbApplicationForBundleIdentifier:bundleIdentifier];
        self.appProxy = [LSApplicationProxy applicationProxyForIdentifier:bundleIdentifier];
        [self loadData];
    }
    return self;
}

- (void)loadData {
    // Version
    self.version = @"N/A";
    if ([self.appProxy respondsToSelector:@selector(shortVersionString)]) {
        if (self.appProxy.shortVersionString) {
            self.version = self.appProxy.shortVersionString;
        } else if ([self.appProxy respondsToSelector:@selector(bundleVersion)]) {
            self.version = self.appProxy.bundleVersion;
        }
    }
    
    // Bundle ID
    if ([self.appProxy respondsToSelector:@selector(bundleIdentifier)] && self.appProxy.bundleIdentifier) {
        self.bundleIdentifier = self.appProxy.bundleIdentifier;
    } else {
        self.bundleIdentifier = @"N/A";
    }
    
    // Vendable
    if ([self.appProxy respondsToSelector:@selector(isAppStoreVendable)]) {
        self.appStoreVendable = self.appProxy.isAppStoreVendable;
    }
    
    // Bundle URL
    if ([self.appProxy respondsToSelector:@selector(bundleURL)]) {
        if (self.appProxy.bundleURL) {
            self.bundleURL = self.appProxy.bundleURL;
        } else if ([self.appProxy respondsToSelector:@selector(bundleContainerURL)]) {
            self.bundleURL = self.appProxy.bundleContainerURL;
        }
    }
    
    // Data URL
    if ([self.appProxy respondsToSelector:@selector(dataContainerURL)]) {
        self.dataContainerURL = self.appProxy.dataContainerURL;
    }
    
    if ([self.appProxy respondsToSelector:@selector(groupContainerURLs)]) {
        NSMutableArray *appGroups = [NSMutableArray new];
        NSArray *sortedKeys = [self.appProxy.groupContainerURLs.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        for (NSString *key in sortedKeys) {
            NSURL *url = [self.appProxy.groupContainerURLs objectForKey:key];
            ADAppDataGroup *group = [ADAppDataGroup groupWithIdentifier:key url:url];
            [appGroups addObject:group];
        }
        self.appGroups = appGroups;
    }
    
    // Disk Usage
    if ([self.appProxy respondsToSelector:@selector(staticDiskUsage)]) {
        self.diskUsage = [self.appProxy.staticDiskUsage integerValue];
        self.diskUsageString = [NSByteCountFormatter stringFromByteCount:[self.appProxy.staticDiskUsage longLongValue] countStyle:NSByteCountFormatterCountStyleFile];
    }
    
    // Info for more page
    [self loadMoreInfo];
}

- (void)loadMoreInfo {
    // 同步读完：Info.plist 就在 bundle 里，读一次是毫秒级；
    // 异步写属性会和表格读取抢数据，还拿不到 reload 时机。
    self.entitlements = self.appProxy.entitlements;
    NSArray *keys = self.entitlements.allKeys;
    self.entitlementsIdentifiers = [keys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];

    NSURL *infoPlistURL = [self.bundleURL URLByAppendingPathComponent:@"Info.plist"];
    NSDictionary *infoDictionary = [NSDictionary dictionaryWithContentsOfURL:infoPlistURL];
    if (![infoDictionary isKindOfClass:[NSDictionary class]]) {
        return;
    }

    // URL Schemes
    NSArray *bundleURLTypes = [infoDictionary objectForKey:@"CFBundleURLTypes"];
    if ([bundleURLTypes isKindOfClass:[NSArray class]]) {
        if (bundleURLTypes.firstObject && [bundleURLTypes.firstObject isKindOfClass:[NSDictionary class]]) {
            id urlSchemes = [bundleURLTypes.firstObject objectForKey:@"CFBundleURLSchemes"];
            if ([urlSchemes isKindOfClass:[NSArray class]]) {
                self.urlSchemes = urlSchemes;
            }
        }
    }

    // Queries Schemes
    id queriesSchemes = [infoDictionary objectForKey:@"LSApplicationQueriesSchemes"];
    if ([queriesSchemes isKindOfClass:[NSArray class]]) {
        self.queriesSchemes = queriesSchemes;
    }

    // Activity Types
    id activityTypes = [infoDictionary objectForKey:@"NSUserActivityTypes"];
    if ([activityTypes isKindOfClass:[NSArray class]]) {
        self.activityTypes = activityTypes;
    }

    // Background Modes
    id backgroundModes = [infoDictionary objectForKey:@"UIBackgroundModes"];
    if ([backgroundModes isKindOfClass:[NSArray class]]) {
        self.backgroundModes = backgroundModes;
    }

    // Versions
    self.minimumOSVersion = [infoDictionary objectForKey:@"MinimumOSVersion"];
    self.internalVersion = [infoDictionary objectForKey:@"CFBundleVersion"];
    self.platformVersion = [infoDictionary objectForKey:@"DTPlatformVersion"];
}

- (NSString *)name {
    return [self.sbApplication respondsToSelector:@selector(displayName)] ? self.sbApplication.displayName : nil;
}

- (BOOL)isApplication {
    return self.sbApplication != nil;
}

#pragma mark - Icon Name

- (NSString *)customIconName {
    return [ADSettings customAppNameForBundleIdentifier:self.bundleIdentifier];
}

- (void)setCustomIconName:(NSString *)name {
    [ADSettings setCustomAppName:name forBundleIdentifier:self.bundleIdentifier];
    if (self.iconView && [self.iconView respondsToSelector:@selector(_updateLabel)]) {
        [self.iconView _updateLabel];
    }
}

#pragma mark - Install Type

- (ADAppInstallType)installType {
    if (!self.installTypeResolved) {
        self.cachedInstallType = [self computeInstallType];
        self.installTypeResolved = YES;
    }
    return self.cachedInstallType;
}

- (ADAppInstallType)computeInstallType {
    NSString *path = self.bundleURL.path.length ? self.bundleURL.path : @"";
    if (!path.length && [self.appProxy respondsToSelector:@selector(bundleURL)]) {
        NSURL *proxyURL = [self.appProxy performSelector:@selector(bundleURL)];
        if ([proxyURL isKindOfClass:[NSURL class]]) path = proxyURL.path ?: @"";
    }

    // 系统应用 = 固件自带的 /System/，以及 RootHide jbroot 里的 Applications
    // （实际路径形如 /var/containers/Bundle/Application/.jbroot-XXXXXXXX/Applications，
    //   随机段重启会变，所以走 ADHelper.jbrootPaths 现扫，不写死）
    // jbroot 内的 Applications 归为「系统」类：Sileo/Zebra 装的 deb 由包管理器管理，
    // 插件不提供删除，也不提供降级。
    if ([path hasPrefix:@"/System/"]) return ADAppInstallTypeSystem;
    // 固件自带的用户应用都在 /Applications（备忘录、快捷指令、设置…），
    // 它们没有 iTunesMetadata、也可能没收据，不先拦住会被下面判成巨魔，卸载按钮就不灰了
    if ([path hasPrefix:@"/Applications/"]) return ADAppInstallTypeSystem;
    // 兜底：不依赖 jbrootPaths 探测，直接认路径特征 —— 任何 ".jbroot-8 位以上HEX" 段
    // 后面跟 /Applications/ 的，都是 RootHide 的受管应用
    NSRange jb = [path rangeOfString:@".jbroot-"];
    if (jb.location != NSNotFound) {
        // 检查段后是否紧跟 HEX + /Applications/
        NSUInteger start = NSMaxRange(jb);
        NSUInteger i = start;
        while (i < path.length) {
            unichar c = [path characterAtIndex:i];
            BOOL hex = (c >= '0' && c <= '9') || (c >= 'A' && c <= 'F') || (c >= 'a' && c <= 'f') || c == '-';
            if (!hex) break;
            i++;
        }
        if (i - start >= 8) {
            NSString *rest = [path substringFromIndex:i];
            if ([rest hasPrefix:@"/Applications/"] || [rest hasPrefix:@"/var/jb/Applications/"]) {
                ADLog(@"[AppPro] %@ 判定为 jbroot 受管应用（路径特征匹配）", path);
                return ADAppInstallTypeSystem;
            }
        }
    }
    for (NSString *root in [ADHelper jbrootPaths]) {
        if ([path hasPrefix:[root stringByAppendingPathComponent:@"/Applications/"]] ||
            [path hasPrefix:[root stringByAppendingPathComponent:@"/var/jb/Applications/"]]) {
            return ADAppInstallTypeSystem;
        }
        NSString *relative = nil;
        if ([root isEqualToString:@"/var/jb"] && [path hasPrefix:@"/var/jb/"]) {
            relative = [path substringFromIndex:@"/var/jb".length];
        } else if ([path hasPrefix:root]) {
            relative = [path substringFromIndex:root.length];
        }
        if (relative && [relative hasPrefix:@"/Applications/"]) return ADAppInstallTypeSystem;
    }

    NSFileManager *manager = [NSFileManager defaultManager];

    // 巨魔 / 侧载先判：这类包里往往留着原包的 iTunesMetadata.plist（decrypted IPA 直接搬过来的），
    // 只看收据和 metadata 会把它们误判成 App Store，于是给出降级入口、点下去必然被商店拒。
    // 特征（按可靠度排序）：
    //   1) TrollStore 的标记文件 _TrollStore 在 .app 的上一级目录（bundle 容器目录）：
    //      /private/var/containers/Bundle/Application/<UUID>/_TrollStore
    //      UUID 每个 app 不同，动态取 .app 的父目录，不写死
    //   2) 重签过：没有 App Store 的 _CodeSignature，也没有开发者描述文件
    if (path.length) {
        NSString *containerPath = [path stringByDeletingLastPathComponent];
        BOOL hasTrollStoreMark = containerPath.length && [manager fileExistsAtPath:[containerPath stringByAppendingPathComponent:@"_TrollStore"]];
        if (hasTrollStoreMark) return ADAppInstallTypeTrollStore;

        BOOL hasCodeSignature = [manager fileExistsAtPath:[path stringByAppendingPathComponent:@"_CodeSignature/CodeResources"]];
        BOOL hasProvision = [manager fileExistsAtPath:[path stringByAppendingPathComponent:@"embedded.mobileprovision"]];
        if (!hasCodeSignature && !hasProvision) {
            return ADAppInstallTypeTrollStore;
        }
    }

    // App Store 应用判定：收据是硬证据；iTunesMetadata 单独不算数
    // （TrollStore 装的解密 IPA 里经常留着原包的 iTunesMetadata.plist，
    //   只看它会把巨魔应用误判成 App Store，降级入口就不该亮）
    NSString *receipt = [path stringByAppendingPathComponent:@"_MASReceipt/receipt"];
    if (path.length && [manager fileExistsAtPath:receipt]) return ADAppInstallTypeAppStore;

    NSDictionary *metadata = ADITunesMetadataForBundleURL(self.bundleURL);
    if (metadata && self.appStoreVendable) return ADAppInstallTypeAppStore;

    if (self.appStoreVendable) return ADAppInstallTypeAppStore;

    // 其余用户应用视为巨魔/侧载
    return ADAppInstallTypeTrollStore;
}

- (BOOL)isRemovable {
    // 仅 App Store 与巨魔/侧载应用可删；
    // 系统应用（含 /Applications 下的固件应用）、jbroot 里的越狱商店 deb 应用（由 Sileo/Zebra 管理）一律不可删。
    if (self.installType == ADAppInstallTypeSystem) return NO;
    if (self.installType == ADAppInstallTypeAppStore) return YES;
    if (self.installType == ADAppInstallTypeTrollStore) return YES;
    return NO;
}

/// 卸载按钮的说明文字：越狱 deb 应用要跟系统应用区分开
- (NSString *)uninstallDetailText {
    if (self.isRemovable) return @"含数据";
    if (self.isJailbreakApp) return @"越狱应用";
    return @"系统应用";
}

/// 是否 jbroot 里由包管理器（Sileo/Zebra）安装的 deb 应用
- (BOOL)isJailbreakApp {
    NSString *path = self.bundleURL.path.length ? self.bundleURL.path : @"";
    if (!path.length && [self.appProxy respondsToSelector:@selector(bundleURL)]) {
        NSURL *proxyURL = [self.appProxy performSelector:@selector(bundleURL)];
        if ([proxyURL isKindOfClass:[NSURL class]]) path = proxyURL.path ?: @"";
    }
    if (!path.length) return NO;

    if ([path rangeOfString:@"/var/jb/Applications/"].location != NSNotFound) return YES;
    // /private/var/containers/Bundle/Application/.jbroot-XXXX/Applications/...
    NSRange jb = [path rangeOfString:@".jbroot-"];
    if (jb.location != NSNotFound) {
        NSRange apps = [path rangeOfString:@"/Applications/" options:0 range:NSMakeRange(jb.location, path.length - jb.location)];
        if (apps.location != NSNotFound) return YES;
    }
    for (NSString *root in [ADHelper jbrootPaths]) {
        if ([path hasPrefix:[root stringByAppendingPathComponent:@"/Applications/"]]) return YES;
    }
    return NO;
}

- (ADAppInstallSource)installSource {
    // 越狱包管理器（Sileo/Zebra）装在 jbroot 的 deb 应用
    if ([self isJailbreakApp]) return ADAppInstallSourceSileo;
    ADAppInstallType type = self.installType;
    if (type == ADAppInstallTypeTrollStore) return ADAppInstallSourceTrollStore;
    if (type == ADAppInstallTypeAppStore) return ADAppInstallSourceAppStore;
    return ADAppInstallSourceUnknown;
}

- (NSString *)installSourceIconName {
    switch ([self installSource]) {
        case ADAppInstallSourceAppStore:   return @"AppStoreButton";
        case ADAppInstallSourceSileo:      return @"SileoButton";
        case ADAppInstallSourceTrollStore: return @"TrollStoreButton";
        default:                           return nil;
    }
}

- (NSString *)installSourceTitle {
    switch ([self installSource]) {
        case ADAppInstallSourceAppStore:   return @"App Store";
        case ADAppInstallSourceSileo:      return @"Sileo";
        case ADAppInstallSourceTrollStore: return @"TrollStore";
        default:                           return @"系统应用";
    }
}

- (BOOL)isDowngradeable {
    // 降级只对 App Store 安装的第三方应用开放：
    //   · 系统自带 / 苹果官方应用（即使从商店装过）→ 不给降级
    //   · TrollStore / 侧载 → 不给降级
    if (self.installType != ADAppInstallTypeAppStore) return NO;
    if ([self isAppleBundledApp]) return NO;
    return YES;
}

/// 苹果官方应用判定：bundle 在固件自带的 Applications/CoreServices，或 bundleID 前缀是 com.apple.
- (BOOL)isAppleBundledApp {
    NSString *identifier = self.bundleIdentifier ?: @"";
    if ([identifier hasPrefix:@"com.apple."]) return YES;

    NSString *path = self.bundleURL.path.length ? self.bundleURL.path : @"";
    if (!path.length && [self.appProxy respondsToSelector:@selector(bundleURL)]) {
        NSURL *proxyURL = [self.appProxy performSelector:@selector(bundleURL)];
        if ([proxyURL isKindOfClass:[NSURL class]]) path = proxyURL.path ?: @"";
    }
    if ([path hasPrefix:@"/System/"] ||
        [path hasPrefix:@"/Applications/"] ||
        [path hasPrefix:@"/System/Library/"] ||
        [path hasPrefix:@"/System/Library/CoreServices/"]) return YES;

    return NO;
}

#pragma mark - AppStore

- (BOOL)hasAppStoreApp {
    return [self.appProxy respondsToSelector:@selector(itemID)] && [self.appProxy.itemID integerValue] != 0;
}

- (void)openInAppStore {
    NSString *appStoreLink = [NSString stringWithFormat:@"itms-apps://apps.apple.com/app/id%@", [self storeItemID]];
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:appStoreLink] options:@{} completionHandler:nil];
}

- (unsigned long long)proxyItemID {
    for (NSString *key in @[@"itemID", @"storeItemIdentifier", @"applicationItemID", @"itemIdentifier"]) {
        @try {
            id value = [self.appProxy valueForKey:key];
            if ([value isKindOfClass:[NSNumber class]]) return [value unsignedLongLongValue];
            if ([value isKindOfClass:[NSString class]]) return strtoull([value UTF8String], NULL, 10);
        } @catch (NSException *exception) {
        }
    }
    return 0;
}

- (NSString *)storeItemID {
    unsigned long long itemID = 0;

    // 1) App Store 安装的 App 一定有 iTunesMetadata.plist（bundle 内或上一层容器目录）
    NSDictionary *metadata = ADITunesMetadataForBundleURL(self.bundleURL);
    if (metadata) {
        itemID = [[metadata objectForKey:@"itemId"] unsignedLongLongValue];
        if (!itemID) itemID = [[metadata objectForKey:@"itemID"] unsignedLongLongValue];
    }

    // 2) LSApplicationProxy
    if (!itemID) itemID = [self proxyItemID];

    // App Store trackId 长度 5~12 位
    if (itemID >= 10000ULL && itemID <= 999999999999ULL) {
        return [NSString stringWithFormat:@"%llu", itemID];
    }
    return @"0";
}

- (void)resolveDiskUsageIfNeededWithCompletion:(void (^)(void))completion {
    if (self.diskUsage > 0 && self.diskUsageString.length) {
        if (completion) dispatch_async(dispatch_get_main_queue(), completion);
        return;
    }
    NSURL *bundleURL = self.bundleURL ?: (self.appProxy ? [self.appProxy bundleURL] : nil);
    if (!bundleURL.path.length) {
        if (completion) dispatch_async(dispatch_get_main_queue(), completion);
        return;
    }

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        unsigned long long total = 0;
        [[NSFileManager defaultManager] nr_getAllocatedSize:&total ofDirectoryAtURL:bundleURL error:nil];
        if (total == 0) {
            // 兜底：逐文件累加，兼容 nr_getAllocatedSize 返回失败的情况
            NSDirectoryEnumerator *enumerator = [[NSFileManager defaultManager] enumeratorAtURL:bundleURL
                                                                     includingPropertiesForKeys:@[NSURLFileSizeKey, NSURLIsRegularFileKey]
                                                                                        options:0
                                                                                   errorHandler:nil];
            for (NSURL *file in enumerator) {
                NSNumber *isRegular = nil;
                NSNumber *size = nil;
                [file getResourceValue:&isRegular forKey:NSURLIsRegularFileKey error:nil];
                if (!isRegular.boolValue) continue;
                [file getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
                total += size.unsignedLongLongValue;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (total > 0) {
                self.diskUsage = (NSInteger)total;
                self.diskUsageString = [NSByteCountFormatter stringFromByteCount:(long long)total countStyle:NSByteCountFormatterCountStyleFile];
            }
            if (completion) completion();
        });
    });
}

#pragma mark - Uninstall

- (void)uninstallApp:(void (^)(BOOL))completion {
    NSString *bundleID = self.bundleIdentifier;
    NSURL *bundleURL = self.bundleURL;
    NSURL *dataURL = self.dataContainerURL;
    ADAppInstallType type = self.installType;

    // 卸载走 XPC 到 installd，放后台队列，别卡 SpringBoard 主线程
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
        BOOL ok = NO;

        // 系统应用直接拒绝
        if (type == ADAppInstallTypeSystem) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(NO);
            });
            return;
        }

        @try {
            Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
            id workspace = [workspaceClass respondsToSelector:@selector(defaultWorkspace)] ? [workspaceClass performSelector:@selector(defaultWorkspace)] : nil;
            SEL uninstallSel = @selector(uninstallApplication:withOptions:);
            BOOL supportsUninstall = workspace && [workspace respondsToSelector:uninstallSel];

            // 系统卸载，数据容器一并清掉
            if (supportsUninstall) {
                // 该方法返回 BOOL，不能用 performSelector（会被当成对象 retain，必崩）
                typedef BOOL (*ADUninstallFn)(id, SEL, NSString *, NSDictionary *);
                ADUninstallFn function = (ADUninstallFn)[workspace methodForSelector:uninstallSel];
                if (function) ok = function(workspace, uninstallSel, bundleID, nil);
            }
            // 巨魔应用系统卸载失败时，退回到直接删整层容器目录（含 .app 与元数据）+ 数据容器
            if (!ok && type == ADAppInstallTypeTrollStore) {
                NSFileManager *manager = [NSFileManager defaultManager];
                NSString *bundlePath = bundleURL.path ?: @"";
                NSString *containerDir = bundlePath.length ? bundlePath.stringByDeletingLastPathComponent : @"";
                BOOL hasContainerDir = containerDir.length && [containerDir containsString:@"/var/containers/Bundle/Application/"];
                NSString *targetPath = hasContainerDir ? containerDir : bundlePath;
                if (targetPath.length && access(targetPath.fileSystemRepresentation, W_OK) == 0) {
                    // bundle 容器与数据容器互不依赖，并行删，少等一轮 IO
                    dispatch_group_t group = dispatch_group_create();
                    dispatch_queue_t queue = dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0);
                    __block BOOL removed = NO;
                    dispatch_group_async(group, queue, ^{
                        removed = [manager removeItemAtPath:targetPath error:NULL];
                    });
                    if (dataURL.path.length) {
                        dispatch_group_async(group, queue, ^{
                            [manager removeItemAtURL:dataURL error:NULL];
                        });
                    }
                    dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
                    ok = removed;
                }
                if (ok) {
                    // 直接删文件后让 LaunchServices 重建记录，图标才会跟着消失
                    Class workspaceClass2 = NSClassFromString(@"LSApplicationWorkspace");
                    id ws = [workspaceClass2 respondsToSelector:@selector(defaultWorkspace)] ? [workspaceClass2 performSelector:@selector(defaultWorkspace)] : nil;
                    SEL rebuildSel = NSSelectorFromString(@"rebuildApplicationDatabasesForSystem:internal:");
                    if (ws && [ws respondsToSelector:rebuildSel]) {
                        typedef void (*ADRebuildFn)(id, SEL, BOOL, BOOL);
                        ADRebuildFn rebuild = (ADRebuildFn)[ws methodForSelector:rebuildSel];
                        if (rebuild) rebuild(ws, rebuildSel, NO, YES);
                    }
                }
            }
        } @catch (NSException *exception) {
            ADLog(@"[AppPro] uninstall failed: %@", exception);
            ok = NO;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(ok);
        });
    });
}

#pragma mark - Caches

- (NSURL *)cacheDirectoryURL {
    
    return [self.dataContainerURL URLByAppendingPathComponent:@"/Library/Caches/"];
}

- (NSURL *)tmpDirectoryURL {
    return [self.dataContainerURL URLByAppendingPathComponent:@"/tmp/"];
}

- (NSArray *)cacheDirectoriesURLs {
    NSMutableArray *caches = [NSMutableArray new];
    
    NSURL *cacheDirectoryURL = [self cacheDirectoryURL];
    if (cacheDirectoryURL) [caches addObject:cacheDirectoryURL];
    
    NSURL *tmpDirectoryURL = [self tmpDirectoryURL];
    if (tmpDirectoryURL) [caches addObject:tmpDirectoryURL];
    
    return caches;
}

- (void)getCachesDirectorySizeWithCompletion:(void(^)(NSString *formattedSize))completion {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        unsigned long long int totalSize = 0;
        NSArray <NSURL *> *cacheDirectoriesURLs = [self cacheDirectoriesURLs];
        for (NSURL *url in cacheDirectoriesURLs) {
            if (url && [[NSFileManager defaultManager] fileExistsAtPath:url.path]) {
                unsigned long long int folderSize = 0;
                [[NSFileManager defaultManager] nr_getAllocatedSize:&folderSize ofDirectoryAtURL:url error:nil];
                totalSize += folderSize;
            }
        }
        NSString *formattedSize = [NSByteCountFormatter stringFromByteCount:totalSize countStyle:NSByteCountFormatterCountStyleFile];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(formattedSize);
        });
    });
}

- (void)clearAppCachesWithCompletion:(void(^)())completion {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{

        NSArray <NSURL *> *cacheDirectoriesURLs = [self cacheDirectoriesURLs];
        for (NSURL *url in cacheDirectoriesURLs) {
            [self.class deleteContentsOfDirectoryAtURL:url];
        }
        
        dispatch_async(dispatch_get_main_queue(), ^{
            completion();
        });
    });
}

+ (void)deleteContentsOfDirectoryAtURL:(NSURL *)url {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDirectoryEnumerator *enumerator = [fm enumeratorAtURL:url includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsSubdirectoryDescendants errorHandler:nil];
    NSURL *child;
    while ((child = [enumerator nextObject])) {
        [fm removeItemAtURL:child error:NULL];
    }
}

#pragma mark - App Badges

- (NSInteger)appBadgeCount {
    if ([self.sbApplication respondsToSelector:@selector(badgeValue)]) {
        return [[self.sbApplication badgeValue] integerValue];
    } else if ([self.sbApplication respondsToSelector:@selector(badgeNumberOrString)]) {
        return [[self.sbApplication badgeNumberOrString] integerValue];
    }
    return 0;
}

- (void)setAppBadgeCount:(NSInteger)badgeCount {
    if (badgeCount < 0) badgeCount = 0;
    if ([self.sbApplication respondsToSelector:@selector(setBadgeValue:)]) {
        [self.sbApplication setBadgeValue:[NSNumber numberWithInteger:badgeCount]];
    } else if ([self.sbApplication respondsToSelector:@selector(setBadgeNumberOrString:)]) {
        [self.sbApplication setBadgeNumberOrString:[NSNumber numberWithInteger:badgeCount]];
    }
}

#pragma mark - Permissions

- (NSArray <NSDictionary *> *)getPermissions {
    CFBundleRef bundle = CFBundleCreate(kCFAllocatorDefault, (__bridge CFURLRef)self.appProxy.bundleURL);
    if (bundle) {
        NSArray *information = TCCAccessCopyInformationForBundle(bundle);
        CFRelease(bundle);
        return information;
    }
    return nil;
}

- (NSInteger)resetAllAppPermissions {
    SBSApplicationTerminationAssertionRef assertion = SBSApplicationTerminationAssertionCreateWithError(NULL, self.bundleIdentifier, 1, NULL);

    NSInteger failures = [self _resetAllAppPermissions];

    if (assertion) {
        SBSApplicationTerminationAssertionInvalidate(assertion);
    }
    return failures;
}

- (void)resetAllAppPermissionsWithCompletion:(void (^)(NSInteger))completion {
    NSString *bundleID = self.bundleIdentifier;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        SBSApplicationTerminationAssertionRef assertion = SBSApplicationTerminationAssertionCreateWithError(NULL, bundleID, 1, NULL);
        NSInteger failures = [self _resetAllAppPermissions];
        if (assertion) SBSApplicationTerminationAssertionInvalidate(assertion);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(failures);
        });
    });
}

/// 逐个服务重置：iOS 16 上 kTCCServiceAll 不一定被 tccd 接受，逐个服务最稳。
/// 返回失败项数；-1 表示 bundle 构造失败或 TCC 符号缺失。
- (NSInteger)_resetAllAppPermissions {
    if (!ADTCCIsAvailable()) {
        ADLog(@"[AppPro] 重置权限失败：TCC 符号未加载");
        return -1;
    }
    NSURL *bundleURL = self.appProxy.bundleURL ?: self.bundleURL;
    CFBundleRef bundle = bundleURL ? CFBundleCreate(kCFAllocatorDefault, (__bridge CFURLRef)bundleURL) : NULL;
    if (!bundle) {
        ADLog(@"[AppPro] 重置权限失败：拿不到 %@ 的 bundle", self.bundleIdentifier);
        return -1;
    }

    // 1) 已授予过的服务：从 TCC 里读出来
    NSMutableOrderedSet<NSString *> *services = [NSMutableOrderedSet orderedSet];
    NSArray<NSDictionary *> *information = TCCAccessCopyInformationForBundle(bundle);
    for (NSDictionary *permission in information) {
        for (id value in permission.allValues) {
            if ([value isKindOfClass:[NSString class]] && [value hasPrefix:@"kTCCService"]) {
                [services addObject:value];
            }
        }
    }

    // 2) 常用服务兜底：没读过权限、或 App 只被系统记了部分服务时也能清干净
    NSArray<NSString *> *common = @[
        @"kTCCServiceCamera", @"kTCCServiceMicrophone", @"kTCCServicePhotos",
        @"kTCCServicePhotosAdd", @"kTCCServiceAddressBook", @"kTCCServiceCalendar",
        @"kTCCServiceReminders", @"kTCCServiceLocation", @"kTCCServiceBluetoothAlways",
        @"kTCCServiceBluetoothPeripheral", @"kTCCServiceMotion", @"kTCCServiceMediaLibrary",
        @"kTCCServiceSpeechRecognition", @"kTCCServiceUserTracking", @"kTCCServiceHealth",
        @"kTCCServiceSiri", @"kTCCServiceFaceID", @"kTCCServiceFocusStatus",
        @"kTCCServiceNearbyInteraction", @"kTCCServicePasteboard",
    ];
    for (NSString *service in common) {
        if (![services containsObject:service]) [services addObject:service];
    }

    NSInteger failed = 0;
    for (NSString *service in services) {
        int result = TCCAccessResetForBundle(service, bundle);
        if (result != 0) {
            failed++;
            ADLog(@"[AppPro] TCC reset 失败 %@ -> %d", service, result);
        }
    }
    // 再补一次全量重置，覆盖列表外的服务
    int allResult = TCCAccessResetForBundle(kTCCServiceAll, bundle);
    if (allResult != 0) {
        ADLog(@"[AppPro] TCC reset 全部失败 -> %d（已逐项失败 %td 项）", allResult, failed);
    }

    CFRelease(bundle);

    // 定位权限不在 TCC 的服务表里，单独清（内部保证回主线程）
    ADResetLocationPermissionsForBundle(self.bundleIdentifier);

    return failed;
}

#pragma mark - Reset App

- (NSURL *)appLibraryDirectoryURL {
    return [self.dataContainerURL URLByAppendingPathComponent:@"/Library/"];
}

- (NSURL *)appDocumentsDirectoryURL {
    return [self.dataContainerURL URLByAppendingPathComponent:@"/Documents/"];
}

- (NSArray *)appGroupDirectoryURLs {
    NSMutableArray *appGroupDirectoryURLs = [NSMutableArray new];
    for (ADAppDataGroup *group in self.appGroups){
        [appGroupDirectoryURLs addObject:group.url];
    }
    return appGroupDirectoryURLs;
}

- (NSArray *)appUsageDirectoriesURLs {
    NSMutableArray *appUsageDir = [NSMutableArray new];
    
    NSURL *appLibraryDirectoryURL = [self appLibraryDirectoryURL];
    if (appLibraryDirectoryURL) [appUsageDir addObject:appLibraryDirectoryURL];
    
    NSURL *tmpDirectoryURL = [self tmpDirectoryURL];
    if (tmpDirectoryURL) [appUsageDir addObject:tmpDirectoryURL];
    
    NSURL *appDocumentsDirectoryURL = [self appDocumentsDirectoryURL];
    if (appDocumentsDirectoryURL) [appUsageDir addObject:appDocumentsDirectoryURL];
    
    return appUsageDir;
}

- (void)getAppUsageDirectorySizeWithCompletion:(void(^)(NSString *formattedSize))completion {
//    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
//        unsigned long long int dynamicSize = [[LSApplicationProxy applicationProxyForIdentifier:self.bundleIdentifier].dynamicDiskUsage unsignedLongLongValue];
//        NSString *formattedSize = [NSByteCountFormatter stringFromByteCount:dynamicSize countStyle:NSByteCountFormatterCountStyleFile];
//        dispatch_async(dispatch_get_main_queue(), ^{
//            completion(formattedSize);
//        });
//    });
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        unsigned long long int totalSize = 0;
        NSArray <NSURL *> *appUsageDirectoriesURLs = [self appUsageDirectoriesURLs];
        for (NSURL *url in appUsageDirectoriesURLs) {
            if (url && [[NSFileManager defaultManager] fileExistsAtPath:url.path]) {
                unsigned long long int folderSize = 0;
                [[NSFileManager defaultManager] nr_getAllocatedSize:&folderSize ofDirectoryAtURL:url error:nil];
                totalSize += folderSize;
            }
        }
        NSString *formattedSize = [NSByteCountFormatter stringFromByteCount:totalSize countStyle:NSByteCountFormatterCountStyleFile];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(formattedSize);
        });
    });
}

- (void)resetDiskContentWithCompletion:(void(^)())completion {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        SBSApplicationTerminationAssertionRef assertion = SBSApplicationTerminationAssertionCreateWithError(NULL, self.bundleIdentifier, 1, NULL);
        
        NSArray <NSURL *> *appUsage = [self appUsageDirectoriesURLs];
        for (NSURL *url in appUsage) {
            [self.class deleteContentsOfDirectoryAtURL:url];
        }
        
        // Recreate Preferences folder
        if ([self appLibraryDirectoryURL]) {
            [[NSFileManager defaultManager] createDirectoryAtURL:[[self appLibraryDirectoryURL] URLByAppendingPathComponent:@"Preferences" isDirectory:YES] withIntermediateDirectories:YES attributes:nil error:NULL];
        }
        
        // 清完数据把权限也复位，保证"下次打开像第一次"
        [self _resetAllAppPermissions];

        if (assertion) {
            SBSApplicationTerminationAssertionInvalidate(assertion);
        }
        
        dispatch_async(dispatch_get_main_queue(), ^{
            completion();
        });
    });
}


@end

@implementation ADAppDataGroup

+ (ADAppDataGroup *)groupWithIdentifier:(NSString *)identifier url:(NSURL *)url {
    ADAppDataGroup *group = [ADAppDataGroup new];
    group.identifier = identifier;
    group.url = url;
    return group;
}

@end
