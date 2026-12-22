//
//  ADStoreClient.m
//  App Pro
//

#import "ADStoreClient.h"
#import "ADSettings.h"

#import <stdlib.h>

#pragma mark - Safe value helpers

static NSString *ADStoreString(id value) {
    if ([value isKindOfClass:[NSString class]]) return value;
    if ([value isKindOfClass:[NSNumber class]]) return [value stringValue];
    return nil;
}

static long long ADStoreLongLong(id value) {
    if ([value isKindOfClass:[NSNumber class]]) return [value longLongValue];
    if ([value isKindOfClass:[NSString class]]) return strtoll([value UTF8String], NULL, 10);
    return 0;
}

@implementation ADStoreVersion
@end

@interface ADStoreClient ()
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, copy) NSString *usedSourceName;

- (void)lookupTrackIDWithURLStrings:(NSArray<NSString *> *)urlStrings
                            atIndex:(NSUInteger)index
                           bundleID:(NSString *)bundleID
                              cache:(NSMutableDictionary<NSString *, NSNumber *> *)cache
                         completion:(void (^)(unsigned long long))completion;
- (void)fetchVersionsForTrackID:(unsigned long long)trackID
                    startSource:(ADStoreSource)startSource
                     completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion;
- (void)trySources:(NSArray<NSNumber *> *)order
           atIndex:(NSUInteger)index
           trackID:(unsigned long long)trackID
         lastError:(NSString *)lastError
        completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion;
- (void)fetchVersionsFromSingleSource:(ADStoreSource)source
                              trackID:(unsigned long long)trackID
                           completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion;
- (void)lookupLatestVersionForTrackID:(unsigned long long)trackID
                           completion:(void (^)(NSString *latestVersion, unsigned long long trackID, NSString *errorMessage))completion;
- (void)lookupLatestVersionWithURLs:(NSArray<NSString *> *)urls
                            atIndex:(NSUInteger)index
                            trackID:(unsigned long long)trackID
                         completion:(void (^)(NSString *latestVersion, unsigned long long trackID, NSString *errorMessage))completion;
@end

static NSMutableDictionary<NSString *, NSNumber *> *ADStoreTrackIDCache(void) {
    static NSMutableDictionary<NSString *, NSNumber *> *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ cache = [NSMutableDictionary dictionary]; });
    return cache;
}

@implementation ADStoreClient

+ (instancetype)sharedInstance {
    static ADStoreClient *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[ADStoreClient alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.timeoutIntervalForRequest = 15;
        config.timeoutIntervalForResource = 25;
        config.HTTPAdditionalHeaders = @{@"User-Agent": @"AppPro/1.2"};
        _session = [NSURLSession sessionWithConfiguration:config];
    }
    return self;
}

- (ADStoreSource)source {
    return (ADStoreSource)[ADSettings storeSource];
}

- (void)setSource:(ADStoreSource)source {
    [ADSettings setStoreSource:(NSInteger)source];
}

- (NSString *)lastUsedSourceName {
    return self.usedSourceName.length ? self.usedSourceName : self.sourceDisplayName;
}

- (NSString *)sourceDisplayName {
    switch (self.source) {
        case ADStoreSourceIosDump: return @"iosdump";
        case ADStoreSourceAgzy:    return @"agzy";
        default:                   return @"bilin";
    }
}

#pragma mark - Endpoints

// bilin:   https://apis.bilin.eu.org/history/{trackId}
// iosdump: https://iosdump.apdoilaan.work/history/{trackId}
// 两者都只认 App Store 数字 trackId，不接受 bundle id；都不带查询参数
- (NSURL *)URLForSource:(ADStoreSource)source trackID:(unsigned long long)trackID {
    if (trackID == 0) return nil;
    if (source == ADStoreSourceAgzy) return nil;  // POST 接口单独走
    NSString *host = source == ADStoreSourceIosDump ? @"https://iosdump.apdoilaan.work" : @"https://apis.bilin.eu.org";
    NSString *string = [NSString stringWithFormat:@"%@/history/%llu", host, trackID];
    return [NSURL URLWithString:string];
}

- (void)resetSessionState {
    self.usedSourceName = nil;
}

- (void)fetchVersionsForBundleID:(NSString *)bundleID
                          itemID:(NSString *)itemID
                      completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    unsigned long long trackID = itemID.length ? strtoull(itemID.UTF8String, NULL, 10) : 0;
    if ([self isValidTrackID:trackID]) {
        [self fetchVersionsForTrackID:trackID startSource:self.source completion:completion];
        return;
    }

    // 本机取不到 trackId（侧载/巨魔/系统代理异常）时，用 iTunes 查询兜底
    [self resolveTrackIDForBundleID:bundleID completion:^(unsigned long long resolved) {
        if (![self isValidTrackID:resolved]) {
            if (completion) completion(@[], @"取不到 App Store ID，查询不到版本");
            return;
        }
        [self fetchVersionsForTrackID:resolved startSource:self.source completion:completion];
    }];
}

/// 从当前源起按序试满三个源，每个源只请求一次
- (void)fetchVersionsForTrackID:(unsigned long long)trackID
                    startSource:(ADStoreSource)startSource
                     completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    NSMutableArray<NSNumber *> *order = [NSMutableArray arrayWithCapacity:3];
    for (NSInteger i = 0; i < 3; i++) {
        [order addObject:@((startSource + i) % 3)];
    }
    [self trySources:order atIndex:0 trackID:trackID lastError:nil completion:completion];
}

- (void)trySources:(NSArray<NSNumber *> *)order
           atIndex:(NSUInteger)index
           trackID:(unsigned long long)trackID
         lastError:(NSString *)lastError
        completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    if (index >= order.count) {
        if (completion) completion(@[], lastError.length ? lastError : @"无历史版本");
        return;
    }
    ADStoreSource source = (ADStoreSource)order[index].integerValue;
    NSString *sourceName = source == ADStoreSourceIosDump ? @"iosdump" : (source == ADStoreSourceAgzy ? @"agzy" : @"bilin");

    void (^handle)(NSArray<ADStoreVersion *> *, NSString *) = ^(NSArray<ADStoreVersion *> *versions, NSString *error) {
        if (versions.count) {
            self.usedSourceName = sourceName;
            if (completion) completion(versions, nil);
            return;
        }
        NSString *nextError = lastError.length ? lastError : (error.length ? error : @"无历史版本");
        [self trySources:order atIndex:index + 1 trackID:trackID lastError:nextError completion:completion];
    };

    if (source == ADStoreSourceAgzy) {
        [self fetchVersionsFromAgzyForTrackID:trackID completion:handle];
    } else {
        [self fetchVersionsFromSingleSource:source trackID:trackID completion:handle];
    }
}

- (void)fetchVersionsFromAgzyForTrackID:(unsigned long long)trackID
                             completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    NSURL *url = [NSURL URLWithString:@"https://app.agzy.cn/searchVersion"];
    if (!url || trackID == 0) {
        if (completion) completion(@[], @"无效的应用 ID");
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [[NSString stringWithFormat:@"appid=%llu", trackID] dataUsingEncoding:NSUTF8StringEncoding];
    request.timeoutInterval = 15;

    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSArray *versions = nil;
        NSString *failure = nil;
        @try {
            NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
            if (error) {
                failure = error.localizedDescription.length ? error.localizedDescription : @"网络错误";
            } else if (status >= 400) {
                failure = [NSString stringWithFormat:@"HTTP %ld", (long)status];
            } else {
                id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
                if ([json isKindOfClass:[NSDictionary class]]) {
                    id rows = json[@"data"] ?: json[@"result"] ?: json[@"list"];
                    if ([rows isKindOfClass:[NSArray class]]) {
                        versions = [self parseRows:rows];
                    }
                }
                if (!versions.count) failure = @"无历史版本";
            }
        } @catch (NSException *exception) {
            ADLog(@"[AppPro] agzy parse failed: %@", exception);
            failure = @"数据解析失败";
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(versions, failure);
        });
    }];
    [task resume];
}

/// 单个 GET 源（bilin / iosdump），不做回退，回退由 trySources: 统一调度
- (void)fetchVersionsFromSingleSource:(ADStoreSource)source
                              trackID:(unsigned long long)trackID
                           completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    NSURL *url = [self URLForSource:source trackID:trackID];
    if (!url) {
        if (completion) completion(@[], @"无效的应用 ID");
        return;
    }

    NSURLSessionDataTask *task = [self.session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSArray *versions = nil;
        NSString *failure = nil;
        @try {
            NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
            if (error) {
                failure = error.localizedDescription.length ? error.localizedDescription : @"网络错误";
            } else if (status >= 400) {
                failure = [NSString stringWithFormat:@"HTTP %ld", (long)status];
            } else {
                id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
                if (![json isKindOfClass:[NSDictionary class]]) {
                    failure = @"接口返回异常";
                } else {
                    NSInteger code = (NSInteger)ADStoreLongLong(json[@"code"]);
                    NSArray *rows = json[@"data"];
                    if (code != 200) {
                        failure = [NSString stringWithFormat:@"接口错误 %ld", (long)code];
                    } else if ([rows isKindOfClass:[NSArray class]]) {
                        versions = [self parseRows:rows];
                    }
                }
            }
        } @catch (NSException *exception) {
            ADLog(@"[AppPro] history parse failed: %@", exception);
            versions = nil;
            failure = @"数据解析失败";
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(versions, versions.count ? nil : (failure.length ? failure : @"无历史版本"));
        });
    }];
    [task resume];
}

- (BOOL)isValidTrackID:(unsigned long long)trackID {
    // iosdump 侧要求 ^[0-9]{5,12}$
    return trackID >= 10000ULL && trackID <= 999999999999ULL;
}

- (unsigned long long)cachedTrackIDForBundleID:(NSString *)bundleID {
    if (!bundleID.length) return 0;
    NSMutableDictionary<NSString *, NSNumber *> *cache = ADStoreTrackIDCache();
    NSNumber *cached = nil;
    @synchronized (cache) { cached = cache[bundleID]; }
    return cached ? cached.unsignedLongLongValue : 0;
}

- (void)resolveTrackIDForBundleID:(NSString *)bundleID completion:(void (^)(unsigned long long))completion {
    if (!bundleID.length) {
        if (completion) completion(0);
        return;
    }
    NSMutableDictionary<NSString *, NSNumber *> *cache = ADStoreTrackIDCache();
    NSNumber *cached = nil;
    @synchronized (cache) { cached = cache[bundleID]; }
    if (cached) {
        if (completion) completion(cached.unsignedLongLongValue);
        return;
    }

    NSString *encoded = [bundleID stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]] ?: bundleID;
    // 先不带 country（默认美国区），查不到再试中国区：写死一个区域会让另一区的 App 永远查不到
    NSArray<NSString *> *urlStrings = @[
        [NSString stringWithFormat:@"https://itunes.apple.com/lookup?bundleId=%@", encoded],
        [NSString stringWithFormat:@"https://itunes.apple.com/lookup?bundleId=%@&country=cn", encoded],
    ];
    [self lookupTrackIDWithURLStrings:urlStrings atIndex:0 bundleID:bundleID cache:cache completion:completion];
}

- (void)lookupTrackIDWithURLStrings:(NSArray<NSString *> *)urlStrings
                            atIndex:(NSUInteger)index
                           bundleID:(NSString *)bundleID
                              cache:(NSMutableDictionary<NSString *, NSNumber *> *)cache
                         completion:(void (^)(unsigned long long))completion {
    if (index >= urlStrings.count) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(0);
        });
        return;
    }

    NSURLSessionDataTask *task = [self.session dataTaskWithURL:[NSURL URLWithString:urlStrings[index]] completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        unsigned long long trackID = 0;
        @try {
            if (data.length) {
                id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
                if ([json isKindOfClass:[NSDictionary class]]) {
                    NSArray *results = json[@"results"];
                    if ([results isKindOfClass:[NSArray class]] && results.count) {
                        id row = results.firstObject;
                        if ([row isKindOfClass:[NSDictionary class]]) {
                            trackID = (unsigned long long)ADStoreLongLong(row[@"trackId"]);
                        }
                    }
                }
            }
        } @catch (NSException *exception) {
            ADLog(@"[AppPro] itunes lookup failed: %@", exception);
        }

        if (trackID) {
            @synchronized (cache) { cache[bundleID] = @(trackID); }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(trackID);
            });
            return;
        }
        [self lookupTrackIDWithURLStrings:urlStrings atIndex:index + 1 bundleID:bundleID cache:cache completion:completion];
    }];
    [task resume];
}

- (void)fetchLatestVersionForBundleID:(NSString *)bundleID
                               itemID:(NSString *)itemID
                           completion:(void (^)(NSString *, unsigned long long, NSString *))completion {
    unsigned long long trackID = itemID.length ? strtoull(itemID.UTF8String, NULL, 10) : 0;
    if (![self isValidTrackID:trackID]) {
        trackID = [self cachedTrackIDForBundleID:bundleID];
    }
    if ([self isValidTrackID:trackID]) {
        [self lookupLatestVersionForTrackID:trackID completion:completion];
        return;
    }
    if (!bundleID.length) {
        if (completion) completion(nil, 0, @"缺少标识符");
        return;
    }
    __weak typeof(self) weakSelf = self;
    [self resolveTrackIDForBundleID:bundleID completion:^(unsigned long long resolved) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (![self isValidTrackID:resolved]) {
            if (completion) completion(nil, 0, @"取不到 App Store ID");
            return;
        }
        [self lookupLatestVersionForTrackID:resolved completion:completion];
    }];
}

- (void)lookupLatestVersionForTrackID:(unsigned long long)trackID
                           completion:(void (^)(NSString *, unsigned long long, NSString *))completion {
    if (![self isValidTrackID:trackID]) {
        if (completion) completion(nil, 0, @"无效的 App Store ID");
        return;
    }
    NSArray<NSString *> *urls = @[
        [NSString stringWithFormat:@"https://itunes.apple.com/lookup?id=%llu", trackID],
        [NSString stringWithFormat:@"https://itunes.apple.com/lookup?id=%llu&country=cn", trackID],
    ];
    [self lookupLatestVersionWithURLs:urls atIndex:0 trackID:trackID completion:completion];
}

- (void)lookupLatestVersionWithURLs:(NSArray<NSString *> *)urls
                            atIndex:(NSUInteger)index
                            trackID:(unsigned long long)trackID
                         completion:(void (^)(NSString *, unsigned long long, NSString *))completion {
    if (index >= urls.count) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(nil, trackID, @"未查到 App Store 版本");
        });
        return;
    }
    NSURL *url = [NSURL URLWithString:urls[index]];
    NSURLSessionDataTask *task = [self.session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSString *version = nil;
        unsigned long long resultID = trackID;
        @try {
            NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
            if (!error && status < 400 && data.length) {
                id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
                if ([json isKindOfClass:[NSDictionary class]]) {
                    NSArray *results = json[@"results"];
                    if ([results isKindOfClass:[NSArray class]] && results.count) {
                        id row = results.firstObject;
                        if ([row isKindOfClass:[NSDictionary class]]) {
                            version = ADStoreString(row[@"version"]);
                            long long tid = ADStoreLongLong(row[@"trackId"]);
                            if (tid > 0) resultID = (unsigned long long)tid;
                        }
                    }
                }
            }
        } @catch (NSException *exception) {
            ADLog(@"[AppPro] latest version parse failed: %@", exception);
            version = nil;
        }
        if (version.length) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(version, resultID, nil);
            });
            return;
        }
        [self lookupLatestVersionWithURLs:urls atIndex:index + 1 trackID:trackID completion:completion];
    }];
    [task resume];
}

- (NSArray<ADStoreVersion *> *)parseRows:(NSArray *)rows {
    NSMutableArray *versions = [NSMutableArray array];
    for (NSDictionary *row in rows) {
        if (![row isKindOfClass:[NSDictionary class]]) continue;
        ADStoreVersion *version = [ADStoreVersion new];
        version.version = ADStoreString(row[@"bundle_version"]) ?: ADStoreString(row[@"version"]);
        version.externalID = ADStoreString(row[@"external_identifier"]) ?: ADStoreString(row[@"versionId"]);
        version.date = ADStoreString(row[@"created_at"]) ?: ADStoreString(row[@"createTime"]);
        version.size = ADStoreLongLong(row[@"size"]);
        if (!version.size && [ADStoreString(row[@"size"]) isKindOfClass:[NSString class]]) {
            // "922.3 MB" 之类的字符串粗解析
            NSString *text = ADStoreString(row[@"size"]);
            NSScanner *scanner = [NSScanner scannerWithString:text];
            double value = 0;
            if ([scanner scanDouble:&value]) {
                if ([text.lowercaseString containsString:@"mb"]) version.size = (long long)(value * 1024 * 1024);
                else if ([text.lowercaseString containsString:@"gb"]) version.size = (long long)(value * 1024 * 1024 * 1024);
                else if ([text.lowercaseString containsString:@"kb"]) version.size = (long long)(value * 1024);
                else version.size = (long long)value;
            }
        }
        // 接口可选下发安装包地址：有就用，没有就按设置里的模板拼
        for (NSString *key in @[@"download_url", @"downloadURL", @"downloadUrl", @"ipa_url", @"ipa", @"file", @"url"]) {
            NSString *candidate = ADStoreString(row[key]);
            if (!candidate.length) continue;
            NSString *lower = candidate.lowercaseString;
            if ([lower hasPrefix:@"https://"]) {
                version.downloadURL = candidate;
                break;
            }
        }
        if (version.version.length) [versions addObject:version];
    }
    return versions;
}


#pragma mark - 安装包地址

- (NSURL *)downloadURLForVersion:(ADStoreVersion *)version bundleID:(NSString *)bundleID trackID:(NSString *)trackID {
    if (![version isKindOfClass:[ADStoreVersion class]]) return nil;
    if (!version.downloadURL.length) return nil;

    NSURL *url = [NSURL URLWithString:version.downloadURL];
    if (!url || !url.scheme.length || !url.host.length) return nil;
    NSString *scheme = url.scheme.lowercaseString;
    if (![scheme isEqualToString:@"https"]) return nil;
    if (url.user.length || url.password.length) return nil;
    if (url.port && url.port.integerValue != 443) return nil;
    return url;
}

@end
