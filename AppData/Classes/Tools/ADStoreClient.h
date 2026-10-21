//
//  ADStoreClient.h
//  App Pro
//
//  版本历史（降级）数据源
//

#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, ADStoreSource) {
    ADStoreSourceBilin = 0,   // 默认
    ADStoreSourceIosDump = 1,
    ADStoreSourceAgzy = 2,
};

@interface ADStoreVersion : NSObject
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *externalID;
@property (nonatomic, copy) NSString *date;
@property (nonatomic, assign) long long size;
@end

@interface ADStoreClient : NSObject

+ (instancetype)sharedInstance;

@property (nonatomic, assign) ADStoreSource source;

- (NSString *)sourceDisplayName;

/// 最近一次实际返回数据的接口名（自动回退后与设置里的值可能不同）
@property (nonatomic, copy, readonly) NSString *lastUsedSourceName;
- (NSArray <NSString *> *)sourceDisplayNames;
- (void)selectSourceAtIndex:(NSInteger)index;

/// bundleID: 用于 bilin 接口；itemID: 用于 iosdump 接口（App Store 数字 ID）
/// 第三源：app.agzy.cn（POST appid=%lld）
- (void)fetchVersionsFromAgzyForTrackID:(unsigned long long)trackID
                             completion:(void (^)(NSArray<ADStoreVersion *> *versions, NSString *errorMessage))completion;

/// 按当前源与备源生成候选下载 URL（/download/{trackId}/{versionId}）
+ (NSArray<NSString *> *)candidateDownloadURLsForVersion:(ADStoreVersion *)version trackID:(NSString *)trackID;

/// 依次下载，第一个通过 zip 头校验的保存为临时 IPA 并返回路径
+ (void)downloadFirstValidIPAFromURLs:(NSArray<NSString *> *)urls
                             progress:(void (^)(double progress))progress
                           completion:(void (^)(NSString *validPath, NSString *errorMessage))completion;

- (void)fetchVersionsForBundleID:(NSString *)bundleID
                          itemID:(NSString *)itemID
                      completion:(void (^)(NSArray<ADStoreVersion *> *versions, NSString *errorMessage))completion;

@end
