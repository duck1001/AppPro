//
//  ADStoreClient.m
//  App Pro
//

#import "ADStoreClient.h"
#import "ADSettings.h"

@implementation ADStoreVersion
@end

@interface ADStoreClient ()
@property (nonatomic, strong) NSURLSession *session;
@end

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
        config.HTTPAdditionalHeaders = @{@"User-Agent": @"AppPro/1.0"};
        _session = [NSURLSession sessionWithConfiguration:config];
        _source = (ADStoreSource)[ADSettings storeSource];
    }
    return self;
}

- (void)setSource:(ADStoreSource)source {
    _source = source;
    [ADSettings setStoreSource:(NSInteger)source];
}

- (NSString *)sourceDisplayName {
    return self.source == ADStoreSourceIosDump ? @"iosdump" : @"bilin";
}

- (NSArray<NSString *> *)sourceDisplayNames {
    return @[@"bilin", @"iosdump"];
}

- (void)selectSourceAtIndex:(NSInteger)index {
    if (index < 0 || index > 1) return;
    self.source = (ADStoreSource)index;
}

#pragma mark - Endpoints

// bilin:   https://apis.bilin.eu.org/history/{trackId}
// iosdump: https://iosdump.apdoilaan.work/history/{trackId}
// 两者都只认 App Store 数字 trackId，不接受 bundle id；都不带查询参数
- (NSURL *)URLForSource:(ADStoreSource)source trackID:(unsigned long long)trackID {
    if (trackID == 0) return nil;
    NSString *host = source == ADStoreSourceIosDump ? @"https://iosdump.apdoilaan.work" : @"https://apis.bilin.eu.org";
    NSString *string = [NSString stringWithFormat:@"%@/history/%llu", host, trackID];
    return [NSURL URLWithString:string];
}

- (void)fetchVersionsForBundleID:(NSString *)bundleID
                          itemID:(NSString *)itemID
                      completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    unsigned long long trackID = 0;
    if (itemID.length) {
        trackID = strtoull(itemID.UTF8String, NULL, 10);
    }
    if (trackID == 0) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(@[], @"该应用不在 App Store，无版本记录");
            });
        }
        return;
    }
    [self fetchVersionsFromSource:self.source trackID:trackID fallback:YES completion:completion];
}

- (void)fetchVersionsFromSource:(ADStoreSource)source
                        trackID:(unsigned long long)trackID
                       fallback:(BOOL)fallback
                     completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    NSURL *url = [self URLForSource:source trackID:trackID];
    if (!url) {
        if (completion) completion(@[], @"无效的应用 ID");
        return;
    }

    NSURLSessionDataTask *task = [self.session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSArray *versions = nil;
        NSString *failure = nil;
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
                NSInteger code = [[json objectForKey:@"code"] integerValue];
                NSArray *rows = [json objectForKey:@"data"];
                if (code != 200) {
                    failure = [NSString stringWithFormat:@"接口错误 %ld", (long)code];
                } else if ([rows isKindOfClass:[NSArray class]]) {
                    versions = [self parseRows:rows];
                }
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (versions.count) {
                // 回退成功时记住可用接口
                if (source != self.source) self.source = source;
                if (completion) completion(versions, nil);
                return;
            }

            // 当前接口没数据：换另一个再试一次
            ADStoreSource other = source == ADStoreSourceIosDump ? ADStoreSourceBilin : ADStoreSourceIosDump;
            if (fallback) {
                [self fetchVersionsFromSource:other trackID:trackID fallback:NO completion:^(NSArray<ADStoreVersion *> *fallbackVersions, NSString *fallbackError) {
                    if (fallbackVersions.count) {
                        if (completion) completion(fallbackVersions, nil);
                    } else if (completion) {
                        completion(@[], failure.length ? failure : @"无历史版本");
                    }
                }];
            } else if (completion) {
                completion(@[], failure.length ? failure : @"无历史版本");
            }
        });
    }];
    [task resume];
}

- (NSArray<ADStoreVersion *> *)parseRows:(NSArray *)rows {
    NSMutableArray *versions = [NSMutableArray array];
    for (NSDictionary *row in rows) {
        if (![row isKindOfClass:[NSDictionary class]]) continue;
        ADStoreVersion *version = [ADStoreVersion new];
        version.version = [row[@"bundle_version"] description];
        version.externalID = [[row[@"external_identifier"] description] copy];
        version.date = [row[@"created_at"] description];
        version.size = [[row objectForKey:@"size"] longLongValue];
        if (version.version.length) [versions addObject:version];
    }
    return versions;
}

@end
