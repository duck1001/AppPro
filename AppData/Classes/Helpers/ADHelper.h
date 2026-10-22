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

/// RootHide jbroot 实际路径（含 .jbroot-XXXXXXXX 随机段，重启会变），每次调用现扫。
/// 找不到返回空数组（非 roothide 环境或目录结构变化）。
+ (NSArray<NSString *> *)jbrootPaths;

+ (UIImage *)imageNamed:(NSString *)imageName;
+ (UIImage *)sfSymbol:(NSString *)symbolName pointSize:(CGFloat)pointSize;
+ (UIImage *)actionImage:(NSString *)symbolName fallback:(NSString *)fallbackName;

/// 清理所有正在运行的 App 的 Library/Caches 与 tmp（带逐项进度）
+ (void)clearCachesOfRunningApplicationsWithProgress:(void (^)(NSInteger done, NSInteger total, unsigned long long bytes))progress
                                          completion:(void (^)(NSInteger count, unsigned long long bytes))completion;
+ (void)clearCachesOfRunningApplicationsWithCompletion:(void (^)(NSInteger count, NSString *formattedSize))completion;

/// 解包 .ipa 并原地覆盖安装（同一 bundle id，保留数据容器）
/// 读取 .ipa 里 Payload/*.app/Info.plist（只解出这一个文件，很快）
+ (NSDictionary *)infoPlistForIPAAtPath:(NSString *)path;

+ (void)installIPAAtPath:(NSString *)path completion:(void (^)(BOOL success, NSString *errorMessage))completion;

+ (NSString *)formattedBytes:(unsigned long long)bytes;
+ (unsigned long long)sizeOfDirectory:(NSURL *)url;

+ (void)openDirectoryAtURL:(NSURL *)url fromController:(UIViewController *)controller;

+ (SBSApplicationShortcutItem *)applicationShortcutItem;
+ (NSArray *)applicationShortcutItems;
+ (NSArray *)applicationShortcutItemsForBundleIdentifier:(NSString *)bundleIdentifier;
+ (NSString *)bundleIdentifierForIconView:(id)iconView;

@end
