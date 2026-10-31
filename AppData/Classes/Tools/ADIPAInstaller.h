//
//  ADIPAInstaller.h
//  App Pro
//
//  降级安装：接口下发 .ipa → 下载 → 解包 → 原地覆盖安装（保留数据容器）
//

#import <Foundation/Foundation.h>

@interface ADIPAInstaller : NSObject

+ (instancetype)sharedInstance;

/// 正在安装的 bundle id（nil 表示空闲）
@property (nonatomic, copy, readonly) NSString *installingBundleID;

- (BOOL)isInstalling;

/// progress: 0.0 ~ 1.0；-1 表示进度未知
- (void)installIPAFromURL:(NSURL *)url
                 bundleID:(NSString *)bundleID
                  version:(NSString *)version
                 progress:(void (^)(double progress))progress
               completion:(void (^)(BOOL success, NSString *message))completion;

- (void)cancel;

@end
