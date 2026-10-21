//
//  ADIPADownloader.h
//  App Pro
//
//  IPA 下载与校验（只在 tweak 内使用，不进设置 bundle）
//

#import <Foundation/Foundation.h>
#import "ADStoreClient.h"

@interface ADIPADownloader : NSObject

/// 按各源规则生成候选下载地址
+ (NSArray<NSString *> *)candidateURLsForVersion:(ADStoreVersion *)version trackID:(NSString *)trackID;

/// 依次尝试候选地址，第一个通过 zip 结构校验的保存为临时 IPA 并回传路径
+ (void)downloadFirstValidIPAFromURLs:(NSArray<NSString *> *)urls
                           completion:(void (^)(NSString *validPath, NSString *errorMessage))completion;

@end
