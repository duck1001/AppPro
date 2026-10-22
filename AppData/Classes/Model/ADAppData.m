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


@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)uninstallApplication:(NSString *)bundleIdentifier withOptions:(id)options;
@end

@interface ADAppData ()
@property (nonatomic, strong) SBApplication *sbApplication;

@property (nonatomic, strong) LSApplicationProxy *appProxy;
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
    // Other Info
    self.entitlements = self.appProxy.entitlements;
    self.entitlementsIdentifiers = self.entitlements.allKeys;
    
    ASYNC({
        NSURL *infoPlistURL = [self.bundleURL URLByAppendingPathComponent:@"Info.plist"];
        NSDictionary *infoDictionary = [NSDictionary dictionaryWithContentsOfURL:infoPlistURL];
        
        if (infoDictionary) {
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
    });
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
                NSLog(@"[AppPro] %@ 判定为 jbroot 受管应用（路径特征匹配）", path);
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
    // 特征：TrollStore 重签过，没有 App Store 的 _CodeSignature，也没有开发者描述文件。
    if (path.length) {
        BOOL hasCodeSignature = [manager fileExistsAtPath:[path stringByAppendingPathComponent:@"_CodeSignature/CodeResources"]];
        BOOL hasProvision = [manager fileExistsAtPath:[path stringByAppendingPathComponent:@"embedded.mobileprovision"]];
        if (!hasCodeSignature && !hasProvision) {
            return ADAppInstallTypeTrollStore;
        }
    }

    // App Store 应用判定：收据 / iTunesMetadata / isAppStoreVendable 任一命中即可
    NSString *receipt = [path stringByAppendingPathComponent:@"_MASReceipt/receipt"];
    if (path.length && [manager fileExistsAtPath:receipt]) return ADAppInstallTypeAppStore;

    NSString *metadata = [path stringByAppendingPathComponent:@"iTunesMetadata.plist"];
    if (path.length && [manager fileExistsAtPath:metadata]) return ADAppInstallTypeAppStore;

    if (self.appStoreVendable) return ADAppInstallTypeAppStore;

    // 其余用户应用视为巨魔/侧载
    return ADAppInstallTypeTrollStore;
}

- (BOOL)isRemovable {
    // 仅 App Store 与巨魔/侧载应用可删；
    // 系统应用、jbroot 里的越狱商店 deb 应用（由 Sileo/Zebra 管理）一律不可删。
    if (self.installType == ADAppInstallTypeSystem) return NO;
    if (self.installType == ADAppInstallTypeAppStore) return YES;
    if (self.installType == ADAppInstallTypeTrollStore) return YES;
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

    // 1) App Store 安装的 App 里一定有 iTunesMetadata.plist
    if (self.bundleURL.path.length) {
        NSString *metadataPath = [self.bundleURL.path stringByAppendingPathComponent:@"iTunesMetadata.plist"];
        NSDictionary *metadata = [NSDictionary dictionaryWithContentsOfFile:metadataPath];
        if ([metadata isKindOfClass:[NSDictionary class]]) {
            itemID = [[metadata objectForKey:@"itemId"] unsignedLongLongValue];
            if (!itemID) itemID = [[metadata objectForKey:@"itemID"] unsignedLongLongValue];
        }
    }

    // 2) LSApplicationProxy
    if (!itemID) itemID = [self proxyItemID];

    // App Store trackId 长度 5~12 位
    if (itemID >= 10000ULL && itemID <= 999999999999ULL) {
        return [NSString stringWithFormat:@"%llu", itemID];
    }
    return @"0";
}

- (NSString *)purchaseAccount {
    if (!self.bundleURL.path.length) return nil;
    NSString *path = [self.bundleURL.path stringByAppendingPathComponent:@"iTunesMetadata.plist"];
    NSDictionary *metadata = [NSDictionary dictionaryWithContentsOfFile:path];
    if (![metadata isKindOfClass:[NSDictionary class]]) return nil;
    id info = metadata[@"com.apple.iTunesStore.downloadInfo"];
    id accountInfo = [info isKindOfClass:[NSDictionary class]] ? info[@"accountInfo"] : nil;
    id appleID = [accountInfo isKindOfClass:[NSDictionary class]] ? accountInfo[@"AppleID"] : nil;
    return [appleID isKindOfClass:[NSString class]] ? appleID : nil;
}

+ (NSString *)currentStoreAccount {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.apple.AppStore"];
    for (NSString *key in @[@"AppleID", @"StoreAccountAppleID"]) {
        NSString *value = [defaults stringForKey:key];
        if (value.length) return value;
    }
    return nil;
}

#pragma mark - Uninstall

- (void)uninstallAppKeepingData:(BOOL)keepData completion:(void (^)(BOOL))completion {
    NSString *bundleID = self.bundleIdentifier;
    NSURL *bundleURL = self.bundleURL;
    ADAppInstallType type = self.installType;

    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL ok = NO;

        // 系统应用直接拒绝
        if (type == ADAppInstallTypeSystem) {
            if (completion) completion(NO);
            return;
        }

        @try {
            Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
            id workspace = [workspaceClass respondsToSelector:@selector(defaultWorkspace)] ? [workspaceClass performSelector:@selector(defaultWorkspace)] : nil;
            SEL uninstallSel = @selector(uninstallApplication:withOptions:);
            BOOL supportsUninstall = workspace && [workspace respondsToSelector:uninstallSel];

            if (keepData) {
                if (type == ADAppInstallTypeAppStore) {
                    // App Store 应用：下架为占位符，数据保留
                    Class coordinator = NSClassFromString(@"IXAppInstallCoordinator");
                    SEL demote = NSSelectorFromString(@"demoteAppToPlaceholderWithBundleID:forReason:waitForDeletion:completion:");
                    if (coordinator && [coordinator respondsToSelector:demote]) {
                        typedef void (*ADDemoteFn)(id, SEL, NSString *, NSInteger, BOOL, id);
                        ADDemoteFn function = (ADDemoteFn)[coordinator methodForSelector:demote];
                        if (function) {
                            function(coordinator, demote, bundleID, 0, YES, ^(NSError *error) {
                                NSLog(@"[AppPro] demote finished: %@", error);
                            });
                            ok = YES;
                        }
                    }
                } else {
                    // 巨魔/侧载：bundle 可写，直接移除 .app，数据容器不动
                    if (bundleURL.path.length && access(bundleURL.path.fileSystemRepresentation, W_OK) == 0) {
                        ok = [[NSFileManager defaultManager] removeItemAtURL:bundleURL error:NULL];
                    } else if (supportsUninstall) {
                        typedef BOOL (*ADUninstallFn)(id, SEL, NSString *, NSDictionary *);
                        ADUninstallFn function = (ADUninstallFn)[workspace methodForSelector:uninstallSel];
                        // 部分系统版本支持 KEEP_DATA 选项
                        NSDictionary *options = @{@"ApplicationType": @"User", @"KeepData": @YES};
                        if (function) ok = function(workspace, uninstallSel, bundleID, options);
                    }
                }
            } else {
                // 彻底删除：系统卸载，数据容器一并清掉
                if (supportsUninstall) {
                    // 该方法返回 BOOL，不能用 performSelector（会被当成对象 retain，必崩）
                    typedef BOOL (*ADUninstallFn)(id, SEL, NSString *, NSDictionary *);
                    ADUninstallFn function = (ADUninstallFn)[workspace methodForSelector:uninstallSel];
                    if (function) ok = function(workspace, uninstallSel, bundleID, nil);
                }
                // 巨魔应用系统卸载失败时，退回到直接删 bundle + 数据容器
                if (!ok && type == ADAppInstallTypeTrollStore) {
                    NSFileManager *manager = [NSFileManager defaultManager];
                    if (bundleURL.path.length && access(bundleURL.path.fileSystemRepresentation, W_OK) == 0) {
                        ok = [manager removeItemAtURL:bundleURL error:NULL];
                    }
                    if (ok && self.dataContainerURL.path.length) {
                        [manager removeItemAtURL:self.dataContainerURL error:NULL];
                    }
                }
            }
        } @catch (NSException *exception) {
            NSLog(@"[AppPro] uninstall failed: %@", exception);
            ok = NO;
        }

        // 卸载成功后系统会自行刷新图标，这里不再触碰 App 数据对象
        if (completion) completion(ok);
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
    if ([self.sbApplication respondsToSelector:@selector(setBadgeValue:)]) {
        [self.sbApplication setBadgeValue:[NSNumber numberWithInteger:badgeCount]];
    } else {
        [self.sbApplication setBadgeNumberOrString:[NSNumber numberWithInteger:badgeCount]];
    }
}

#pragma mark - Permissions

- (NSArray <NSDictionary *> *)getPermissions {
    CFBundleRef bundle = CFBundleCreate(kCFAllocatorDefault, (CFURLRef)self.appProxy.bundleURL);
    if (bundle) {
        NSArray *information = TCCAccessCopyInformationForBundle(bundle);
        CFRelease(bundle);
        return information;
    }
    return nil;
}

- (void)resetAllAppPermissions {
    SBSApplicationTerminationAssertionRef assertion = SBSApplicationTerminationAssertionCreateWithError(NULL, self.bundleIdentifier, 1, NULL);
    
    [self _resetAllAppPermissions];
    
    if (assertion) {
        SBSApplicationTerminationAssertionInvalidate(assertion);
    }
}

- (void)_resetAllAppPermissions {
    CFBundleRef bundle = CFBundleCreate(kCFAllocatorDefault, (CFURLRef)self.appProxy.bundleURL);
    if (bundle) {
        TCCAccessResetForBundle(kTCCServiceAll, bundle);
        CFRelease(bundle);
    }
    
    // Reset location permission
    [CLLocationManager setAuthorizationStatusByType:kCLAuthorizationStatusNotDetermined forBundleIdentifier:self.bundleIdentifier];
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
        
        // Reset all permissions
        if (self.appStoreVendable) {
            [self _resetAllAppPermissions];
        }

        if (assertion) {
            SBSApplicationTerminationAssertionInvalidate(assertion);
        }
        
        dispatch_async(dispatch_get_main_queue(), ^{
            completion();
        });
    });
}

#pragma mark - Offload App

@end

@implementation ADAppDataGroup

+ (ADAppDataGroup *)groupWithIdentifier:(NSString *)identifier url:(NSURL *)url {
    ADAppDataGroup *group = [ADAppDataGroup new];
    group.identifier = identifier;
    group.url = url;
    return group;
}

@end
