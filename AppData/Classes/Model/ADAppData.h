//
//  ADAppData.h
//  AppData
//
//  Created by Fouad Raheb on 6/28/20.
//

#import <Foundation/Foundation.h>

@interface ADAppDataGroup : NSObject
@property (nonatomic, strong) NSString *identifier;
@property (nonatomic, strong) NSURL *url;
+ (ADAppDataGroup *)groupWithIdentifier:(NSString *)identifier url:(NSURL *)url;
@end

typedef NS_ENUM(NSInteger, ADAppInstallType) {
    ADAppInstallTypeSystem = 0,     // 系统原生应用，不可删除
    ADAppInstallTypeAppStore = 1,   // App Store 安装
    ADAppInstallTypeTrollStore = 2, // 巨魔 / 侧载安装
};

/// 顶部右侧的来源徽标：App Store / Sileo / TrollStore
typedef NS_ENUM(NSInteger, ADAppInstallSource) {
    ADAppInstallSourceUnknown = 0,
    ADAppInstallSourceAppStore = 1,
    ADAppInstallSourceSileo = 2,
    ADAppInstallSourceTrollStore = 3,
};

@interface ADAppData : NSObject

@property (nonatomic, strong) SBIconView *iconView;

@property (nonatomic, strong) UIImage *iconImage;

- (NSString *)name;
@property (nonatomic, strong) NSString *version;
@property (nonatomic, strong) NSString *bundleIdentifier;

@property (nonatomic, assign) BOOL appStoreVendable;

/// 安装来源：系统 / App Store / 巨魔
@property (nonatomic, assign, readonly) ADAppInstallType installType;
/// 系统应用不允许删除
@property (nonatomic, assign, readonly) BOOL isRemovable;
/// 卸载按钮的说明文字（含数据 / 越狱应用 / 系统应用）
- (NSString *)uninstallDetailText;
/// 是否 jbroot 里由 Sileo/Zebra 安装的 deb 应用
- (BOOL)isJailbreakApp;

/// 安装来源（顶部右侧徽标）：jbroot deb → Sileo，_TrollStore → TrollStore，其余按 installType
- (ADAppInstallSource)installSource;
/// 来源图标资源名：AppStoreButton / SileoButton / TrollStoreButton；未知来源为 nil
- (NSString *)installSourceIconName;
/// 来源名称（无障碍标签 / 调试日志）
- (NSString *)installSourceTitle;
/// 是否提供降级：只有 App Store 安装的第三方应用可以，苹果官方（系统自带或商店装的）与巨魔一律不行
@property (nonatomic, assign, readonly) BOOL isDowngradeable;

/// 苹果官方应用（系统自带或 com.apple. 前缀）
- (BOOL)isAppleBundledApp;

@property (nonatomic, strong) NSURL *bundleURL;
@property (nonatomic, strong) NSURL *dataContainerURL;
@property (nonatomic, strong) NSArray <ADAppDataGroup *> *appGroups;

@property (nonatomic, assign) NSInteger diskUsage;
@property (nonatomic, strong) NSString *diskUsageString;

/// LSApplicationProxy.staticDiskUsage 为 0 时（TrollStore / Sileo 装的 App）现场扫 bundle 目录补算占用
- (void)resolveDiskUsageIfNeededWithCompletion:(void (^)(void))completion;

// More Info
@property (nonatomic, strong) NSDictionary *entitlements;
@property (nonatomic, strong) NSArray <NSString *> *entitlementsIdentifiers;
@property (nonatomic, strong) NSString *minimumOSVersion;
@property (nonatomic, strong) NSString *internalVersion;
@property (nonatomic, strong) NSString *platformVersion;
@property (nonatomic, strong) NSArray <NSString *> *urlSchemes;
@property (nonatomic, strong) NSArray <NSString *> *queriesSchemes;
@property (nonatomic, strong) NSArray <NSString *> *activityTypes;
@property (nonatomic, strong) NSArray <NSString *> *backgroundModes;

+ (ADAppData *)appDataForBundleIdentifier:(NSString *)bundleIdentifier iconImage:(UIImage *)iconImage;

- (BOOL)isApplication;

#pragma mark - Icon Name

- (NSString *)customIconName;
- (void)setCustomIconName:(NSString *)name;

#pragma mark - AppStore

- (BOOL)hasAppStoreApp;
- (void)openInAppStore;
- (NSString *)storeItemID;


#pragma mark - Uninstall

/// 彻底删除：应用与数据容器一起清除
- (void)uninstallApp:(void (^)(BOOL success))completion;

#pragma mark - Permissions

- (NSArray <NSDictionary *> *)getPermissions;
/// 重置该 App 的全部权限（逐个 TCC 服务 + kTCCServiceAll 兜底）
/// 返回 0 = 全部成功；>0 = 有失败项；-1 = 拿不到 App 的 bundle 或 TCC 不可用
- (NSInteger)resetAllAppPermissions;

/// 异步版：TCC / 定位权限在后台队列处理，主线程只等结果，不卡 SpringBoard
- (void)resetAllAppPermissionsWithCompletion:(void (^)(NSInteger failures))completion;

#pragma mark - Reset App
- (void)getAppUsageDirectorySizeWithCompletion:(void(^)(NSString *formattedSize))completion;
- (void)resetDiskContentWithCompletion:(void(^)())completion;

#pragma mark - Caches

- (void)getCachesDirectorySizeWithCompletion:(void(^)(NSString *formattedSize))completion;
- (void)clearAppCachesWithCompletion:(void(^)())completion;

#pragma mark - App Badges

- (void)setAppBadgeCount:(NSInteger)badgeCount;
- (NSInteger)appBadgeCount;


@end
