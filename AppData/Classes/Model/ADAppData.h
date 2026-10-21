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

@interface ADAppData : NSObject

@property (nonatomic, strong) SBIconView *iconView;

@property (nonatomic, strong) UIImage *iconImage;

- (NSString *)name;
@property (nonatomic, strong) NSString *version;
@property (nonatomic, strong) NSString *bundleIdentifier;

@property (nonatomic, assign) BOOL appStoreVendable;

/// 安装来源：系统 / App Store / 巨魔
@property (nonatomic, assign, readonly) ADAppInstallType installType;
@property (nonatomic, strong, readonly) NSString *installTypeName;
/// 系统应用不允许删除
@property (nonatomic, assign, readonly) BOOL isRemovable;

@property (nonatomic, strong) NSURL *bundleURL;
@property (nonatomic, strong) NSURL *dataContainerURL;
@property (nonatomic, strong) NSArray <ADAppDataGroup *> *appGroups;

@property (nonatomic, assign) NSInteger diskUsage;
@property (nonatomic, strong) NSString *diskUsageString;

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

/// 购买该 App 的 Apple ID（来自 iTunesMetadata，可能为 nil）
- (NSString *)purchaseAccount;

/// 当前 App Store 登录账号（来自 com.apple.AppStore 偏好，可能为 nil）
+ (NSString *)currentStoreAccount;

/// 归属校验：购买者 vs 当前登录账号；返回 nil 表示一致或无法判定
- (NSString *)accountMismatchMessage;

#pragma mark - Uninstall

/// 卸载应用
/// keepData = YES：保留数据容器（App 本体删除/卸载，数据留下）
/// keepData = NO ：彻底删除，应用与数据容器一起清除
- (void)uninstallAppKeepingData:(BOOL)keepData completion:(void (^)(BOOL success))completion;

/// 彻底删除（等价于 keepData = NO）
- (void)deleteAppWithCompletion:(void (^)(BOOL success))completion;

#pragma mark - Permissions

- (NSArray <NSDictionary *> *)getPermissions;
- (void)resetAllAppPermissions;

#pragma mark - Reset App
- (void)getAppUsageDirectorySizeWithCompletion:(void(^)(NSString *formattedSize))completion;
- (void)resetDiskContentWithCompletion:(void(^)())completion;

#pragma mark - Caches

- (void)getCachesDirectorySizeWithCompletion:(void(^)(NSString *formattedSize))completion;
- (void)clearAppCachesWithCompletion:(void(^)())completion;

#pragma mark - App Badges

- (void)setAppBadgeCount:(NSInteger)badgeCount;
- (NSInteger)appBadgeCount;

#pragma mark Offload App

- (void)offloadAppWithCompletion:(void(^)())completion;

@end
