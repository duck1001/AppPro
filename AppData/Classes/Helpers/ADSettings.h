//
//  ADSettings.h
//  AppData
//
//  Created by Fouad Raheb on 3/29/21.
//

#import <Foundation/Foundation.h>
#import "ADAppearance.h"

// Keys
#define kSwipeUpEnabled                                     @"SwipeUpEnabled"
#define kForceTouchMenuEnabled                              @"ForceTouchMenuEnabled"
#define kAppearance                                         @"kAppearance"

#define kCustomAppNames                                     @"CustomAppNames"
#define kShortcutClearCaches                                @"ShortcutClearCaches"
#define kShortcutRootHide                                   @"ShortcutRootHide"
#define kStoreSource                                        @"ADStoreSource"

/// 打开目录用的文件管理器：0 = Filza（默认），1 = Fila
#define kFileManager                                        @"ADFileManager"
/// 降级文件下发接口模板，例如 https://host/ipa/{trackId}/{externalId}.ipa
/// 支持占位符 {trackId} {externalId} {bundleId} {version}
#define kIPADownloadTemplate                                @"ADIPADownloadTemplate"

// Notification
#define kAppDataSwipeUpPreferencesChangedNotification       @"com.milkway.apppro.swipeup-preferences-changed"
#define kAppDataAppearancePreferencesChangedNotification    @"com.milkway.apppro.appearance-preferences-changed"
// Darwin 跨进程通知：设置 App 写完就发，SpringBoard 收到后同步并转成本进程通知
#define kAppDataPreferencesChangedDarwinNotification        "com.milkway.apppro.preferences-changed"

typedef NS_ENUM(NSInteger, ADFileManagerKind) {
    ADFileManagerKindFilza = 0,
    ADFileManagerKindFila = 1,
};

@interface ADSettings : NSObject

@property (nonatomic, strong) NSUserDefaults *userDefaults;

+ (instancetype)sharedInstance;

+ (id)objectForKey:(NSString *)key;
+ (BOOL)boolForKey:(NSString *)key;
+ (NSInteger)integerForKey:(NSString *)key;
+ (void)setObject:(id)object forKey:(NSString *)key;
+ (void)setInteger:(NSInteger)integer forKey:(NSString *)key;
+ (void)setBool:(BOOL)value forKey:(NSString *)key;

#pragma mark - 降级接口
+ (NSInteger)storeSource;
+ (void)setStoreSource:(NSInteger)source;
+ (BOOL)shortcutClearCachesEnabled;
+ (BOOL)shortcutRootHideEnabled;

#pragma mark - 文件管理器
+ (ADFileManagerKind)fileManager;
+ (void)setFileManager:(ADFileManagerKind)kind;
+ (NSArray<NSString *> *)fileManagerTitles;
+ (NSArray<NSString *> *)fileManagerValues;
+ (NSString *)titleForFileManager:(ADFileManagerKind)kind;

#pragma mark - 降级文件接口
+ (NSString *)ipaDownloadTemplate;
+ (void)setIPADownloadTemplate:(NSString *)templateString;

#pragma mark - Activation
+ (BOOL)swipeUpEnabled;
+ (BOOL)forceTouchMenuEnabled;

#pragma mark - App Names
+ (NSString *)customAppNameForBundleIdentifier:(NSString *)identifier;
+ (void)setCustomAppName:(NSString *)name forBundleIdentifier:(NSString *)bundleIdentifier;

#pragma mark - Appearance
+ (ADAppearanceStyle)appearanceStyle;
+ (NSArray <NSString *> *)appearanceValues;
+ (NSArray <NSString *> *)appearanceTitles;
+ (NSString *)titleForAppearanceStyle:(ADAppearanceStyle)style;

@end
