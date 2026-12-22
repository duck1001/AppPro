//
//  ADHelper.h
//  AppData
//
//  Created by Fouad Raheb on 6/29/20.
//

#import <Foundation/Foundation.h>

#define kSBApplicationShortcutItemType  @"com.milkway.apppro"
#define kSBApplicationShortcutClearCachesType @"com.milkway.apppro.clearcaches"
#define kSBApplicationShortcutBlacklistAddType @"com.milkway.apppro.blacklist.add"
#define kSBApplicationShortcutBlacklistRemoveType @"com.milkway.apppro.blacklist.remove"

@interface ADHelper : NSObject

+ (instancetype)sharedInstance;

/// 最顶层的可 present 控制器（面板关掉之后也要能弹提示）
+ (UIViewController *)topViewController;

/// RootHide jbroot 实际路径（含 .jbroot-XXXXXXXX 随机段，重启会变）。
/// 先用 dladdr 从插件自身镜像反推，再兜底扫目录 / /var/jb。
+ (NSString *)primaryJBRoot;
+ (NSArray<NSString *> *)jbrootPaths;

+ (UIImage *)imageNamed:(NSString *)imageName;
+ (UIImage *)sfSymbol:(NSString *)symbolName pointSize:(CGFloat)pointSize;
+ (UIImage *)actionImage:(NSString *)symbolName fallback:(NSString *)fallbackName;

/// 清理所有正在运行的 App 的 Library/Caches 与 tmp（带逐项进度）
+ (void)clearCachesOfRunningApplicationsWithProgress:(void (^)(NSInteger done, NSInteger total, unsigned long long bytes, NSString *appName))progress
                                          completion:(void (^)(NSInteger count, unsigned long long bytes))completion;
+ (void)clearCachesOfRunningApplicationsWithCompletion:(void (^)(NSInteger count, NSString *formattedSize))completion;

/// 解包 .ipa 并原地覆盖安装（同一 bundle id，保留数据容器）
/// bundleID / version 会与解包出的 Info.plist 比对，不一致直接失败，不送进 installd
+ (void)installIPAAtPath:(NSString *)path
                bundleID:(NSString *)bundleID
                 version:(NSString *)version
              completion:(void (^)(BOOL success, NSString *errorMessage))completion;

/// 直接安装一个已解包的 .app
+ (BOOL)installAppBundleAtPath:(NSString *)appPath error:(NSString **)errorMessage;

+ (NSString *)formattedBytes:(unsigned long long)bytes;
+ (unsigned long long)sizeOfDirectory:(NSURL *)url;

+ (void)openDirectoryAtURL:(NSURL *)url fromController:(UIViewController *)controller;

/// 重启桌面（结束 SpringBoard，由 launchd 拉起）
+ (void)respring;
/// 重建 LaunchServices 图标缓存并让 SpringBoard 刷新图标
+ (void)rebuildIconCacheWithCompletion:(void (^)(BOOL success))completion;

+ (SBSApplicationShortcutItem *)applicationShortcutItem;
+ (NSArray *)applicationShortcutItems;
+ (NSArray *)applicationShortcutItemsForBundleIdentifier:(NSString *)bundleIdentifier;
/// 深浅色切换后按当前外观重建所有 App 的快捷菜单图标
+ (void)refreshAllApplicationShortcutItems;
/// 快捷菜单构建时由图标视图喂入它所在窗口的真实界面风格（深色/浅色）
+ (void)setInterfaceStyleHint:(UIUserInterfaceStyle)style;
+ (NSString *)bundleIdentifierForIconView:(id)iconView;

@end
