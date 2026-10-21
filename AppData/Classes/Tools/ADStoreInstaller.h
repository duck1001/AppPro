//
//  ADStoreInstaller.h
//  App Pro
//
//  走 App Store 自己的下载管线安装指定历史版本（appExtVrsId）
//  下载 / 验签 / 落盘全部由 Apple 完成，因此不需要自签、不需要 IPA 文件
//

#import <Foundation/Foundation.h>

@interface ADStoreInstaller : NSObject

/// trackID：App Store 数字 ID；externalID：历史版本的 appExtVrsId
+ (void)installTrackID:(NSString *)trackID
            externalID:(NSString *)externalID
            bundleID:(NSString *)bundleID
            completion:(void (^)(BOOL success, NSString *errorMessage))completion;

/// 下单被受理不等于装上了：轻量轮询 bundle 版本号，只写日志，不占宿主
+ (void)watchInstallOfBundleURL:(NSURL *)bundleURL targetVersion:(NSString *)targetVersion;

@end
