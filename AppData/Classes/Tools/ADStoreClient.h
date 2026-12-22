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
/// 接口直接下发的安装包地址（可选）
@property (nonatomic, copy) NSString *downloadURL;
@end

@interface ADStoreClient : NSObject

+ (instancetype)sharedInstance;

@property (nonatomic, assign) ADStoreSource source;

- (NSString *)sourceDisplayName;

/// 最近一次实际返回数据的接口名（自动回退后与设置里的值可能不同）
@property (nonatomic, copy, readonly) NSString *lastUsedSourceName;

/// 清掉上次实际使用的源（切换 App 时调用）
- (void)resetSessionState;

/// 已解析过的 App Store trackId（0 表示还没解析出来）
- (unsigned long long)cachedTrackIDForBundleID:(NSString *)bundleID;

/// 用 iTunes lookup 解析 trackId，结果会缓存（主线程回调）
- (void)resolveTrackIDForBundleID:(NSString *)bundleID completion:(void (^)(unsigned long long trackID))completion;

/// 查询 App Store 最新版本（iTunes lookup by id，先默认区再试中国区）
/// completion 在主线程回调：latestVersion / trackID / errorMessage
- (void)fetchLatestVersionForBundleID:(NSString *)bundleID
                               itemID:(NSString *)itemID
                           completion:(void (^)(NSString *latestVersion, unsigned long long trackID, NSString *errorMessage))completion;

/// bundleID: 用于 bilin 接口；itemID: 用于 iosdump 接口（App Store 数字 ID）
/// 第三源：app.agzy.cn（POST appid=%lld）
- (void)fetchVersionsFromAgzyForTrackID:(unsigned long long)trackID
                             completion:(void (^)(NSArray<ADStoreVersion *> *versions, NSString *errorMessage))completion;

- (void)fetchVersionsForBundleID:(NSString *)bundleID
                          itemID:(NSString *)itemID
                      completion:(void (^)(NSArray<ADStoreVersion *> *versions, NSString *errorMessage))completion;

/// 解析某个历史版本的安装包地址：
///   1) 设置里配置了文件接口模板 → 按模板拼（{trackId} {externalId} {bundleId} {version}）
///   2) 否则用接口行里自带的 download URL
/// 两者都没有返回 nil
- (NSURL *)downloadURLForVersion:(ADStoreVersion *)version
                        bundleID:(NSString *)bundleID
                         trackID:(NSString *)trackID;

@end
