//
//  ADSettings.m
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
#define kShortcutClearCaches                                 @"ShortcutClearCaches"
#define kShortcutRootHide                                    @"ShortcutRootHide"
#define kIconTheme                                           @"ADIconTheme"
#define kStoreSource                                        @"ADStoreSource"
#define kUninstallKeepData                                  @"ADUninstallKeepData"

// Notification
#define kAppDataSwipeUpPreferencesChangedNotification       @"com.milkway.apppro.swipeup-preferences-changed"
#define kAppDataAppearancePreferencesChangedNotification    @"com.milkway.apppro.appearance-preferences-changed"

@interface ADSettings : NSObject

@property (nonatomic, strong) NSUserDefaults *userDefaults;

+ (instancetype)sharedInstance;

+ (id)objectForKey:(NSString *)key;
+ (BOOL)boolForKey:(NSString *)key;
+ (NSInteger)integerForKey:(NSString *)key;
+ (void)setObject:(id)object forKey:(NSString *)key;
+ (void)setInteger:(NSInteger)integer forKey:(NSString *)key;
+ (void)setBool:(BOOL)value forKey:(NSString *)key;

#pragma mark - 降级接口 / 卸载方式
+ (NSInteger)storeSource;
+ (void)setStoreSource:(NSInteger)source;
+ (NSInteger)iconTheme;
+ (void)setIconTheme:(NSInteger)theme;
+ (BOOL)shortcutClearCachesEnabled;
+ (BOOL)shortcutRootHideEnabled;
+ (BOOL)uninstallKeepData;
+ (void)setUninstallKeepData:(BOOL)keepData;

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
