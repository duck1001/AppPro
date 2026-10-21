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

- (NSArray<NSString *> *)sourceDisplayNames {
    return @[@"bilin", @"iosdump", @"agzy"];
}

- (void)selectSourceAtIndex:(NSInteger)index {
    if (index < 0 || index > 2) return;
    self.source = (ADStoreSource)index;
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

- (void)fetchVersionsForBundleID:(NSString *)bundleID
                          itemID:(NSString *)itemID
                      completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    unsigned long long trackID = itemID.length ? strtoull(itemID.UTF8String, NULL, 10) : 0;
    if ([self isValidTrackID:trackID]) {
        if (self.source == ADStoreSourceAgzy) {
            [self fetchVersionsFromAgzyForTrackID:trackID completion:^(NSArray<ADStoreVersion *> *versions, NSString *error) {
                if (versions.count) {
                    self.usedSourceName = @"agzy";
                    if (completion) completion(versions, nil);
                    return;
                }
                // agzy 挂了退 bilin / iosdump
                [self fetchVersionsFromSource:ADStoreSourceBilin trackID:trackID fallback:YES completion:completion];
            }];
            return;
        }
        [self fetchVersionsFromSource:self.source trackID:trackID fallback:YES completion:completion];
        return;
    }

    // 本机取不到 trackId（侧载/巨魔/系统代理异常）时，用 iTunes 查询兜底
    [self resolveTrackIDForBundleID:bundleID completion:^(unsigned long long resolved) {
        if (![self isValidTrackID:resolved]) {
            if (completion) completion(@[], @"取不到 App Store ID，无法查询版本");
            return;
        }
        [self fetchVersionsFromSource:self.source trackID:resolved fallback:YES completion:completion];
    }];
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
            NSLog(@"[AppPro] agzy parse failed: %@", exception);
            failure = @"数据解析失败";
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(versions, failure);
        });
    }];
    [task resume];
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
            NSLog(@"[AppPro] history parse failed: %@", exception);
            versions = nil;
            failure = @"数据解析失败";
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (versions.count) {
                // 只记录本次实际使用的接口，不改用户设置
                self.usedSourceName = (source == ADStoreSourceIosDump ? @"iosdump" : @"bilin");
                if (completion) completion(versions, nil);
                return;
            }

            // 当前接口没数据：依次换下一个（0→1→2→0）
            if (fallback) {
                ADStoreSource next = (source + 1) % 3;
                void (^finish)(NSArray *, NSString *) = ^(NSArray *fallbackVersions, NSString *fallbackError) {
                    if (completion) completion(fallbackVersions, failure.length ? failure : fallbackError);
                };
                if (next == ADStoreSourceAgzy) {
                    [self fetchVersionsFromAgzyForTrackID:trackID completion:^(NSArray<ADStoreVersion *> *versions, NSString *error) {
                        if (versions.count) {
                            self.usedSourceName = @"agzy";
                            finish(versions, nil);
                        } else {
                            finish(@[], error);
                        }
                    }];
                } else {
                    [self fetchVersionsFromSource:next trackID:trackID fallback:NO completion:finish];
                }
            } else if (completion) {
                completion(@[], failure.length ? failure : @"无历史版本");
            }
        });
    }];
    [task resume];
}

- (BOOL)isValidTrackID:(unsigned long long)trackID {
    // iosdump 侧要求 ^[0-9]{5,12}$
    return trackID >= 10000ULL && trackID <= 999999999999ULL;
}

- (void)resolveTrackIDForBundleID:(NSString *)bundleID completion:(void (^)(unsigned long long))completion {
    static NSMutableDictionary<NSString *, NSNumber *> *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ cache = [NSMutableDictionary dictionary]; });

    if (!bundleID.length) {
        if (completion) completion(0);
        return;
    }
    NSNumber *cached = nil;
    @synchronized (cache) { cached = cache[bundleID]; }
    if (cached) {
        if (completion) completion(cached.unsignedLongLongValue);
        return;
    }

    NSString *encoded = [bundleID stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *string = [NSString stringWithFormat:@"https://itunes.apple.com/lookup?bundleId=%@&country=cn", encoded ?: bundleID];
    NSURLSessionDataTask *task = [self.session dataTaskWithURL:[NSURL URLWithString:string] completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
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
            NSLog(@"[AppPro] itunes lookup failed: %@", exception);
        }
        if (trackID) {
            @synchronized (cache) { cache[bundleID] = @(trackID); }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(trackID);
        });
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
        if (version.version.length) [versions addObject:version];
    }
    return versions;
}

+ (NSArray<NSString *> *)candidateDownloadURLsForVersion:(ADStoreVersion *)version trackID:(NSString *)trackID {
    if (!version.externalID.length || !trackID.length || [trackID isEqualToString:@"0"]) return @[];
    NSArray *hosts = @[
        @"https://apis.bilin.eu.org",
        @"https://iosdump.apdoilaan.work",
        @"https://app.agzy.cn",
    ];
    NSMutableArray *urls = [NSMutableArray array];
    for (NSString *host in hosts) {
        [urls addObject:[NSString stringWithFormat:@"%@/download/%@/%@", host, trackID, version.externalID]];
    }
    return urls;
}

+ (void)downloadFirstValidIPAFromURLs:(NSArray<NSString *> *)urls
                             progress:(void (^)(double))progress
                           completion:(void (^)(NSString *, NSString *))completion {
    if (!urls.count) {
        if (completion) completion(nil, @"无候选链接");
        return;
    }

    static NSURLSession *session = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.timeoutIntervalForRequest = 20;
        config.timeoutIntervalForResource = 600;
        session = [NSURLSession sessionWithConfiguration:config];
    });

    NSMutableArray<NSURLRequest *> *requests = [NSMutableArray array];
    for (NSString *string in urls) {
        NSURL *url = [NSURL URLWithString:string];
        if (!url) continue;
        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
        request.timeoutInterval = 20;
        [requests addObject:request];
    }

    __block NSInteger index = -1;
    __block NSString *lastError = nil;
    NSFileManager *manager = [NSFileManager defaultManager];

    // 用局部递归实现“依次尝试”
    __block void (^attempt)(NSInteger) = nil;
    attempt = ^(NSInteger i) {
        if (i >= (NSInteger)requests.count) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, lastError ?: @"全部源无有效 IPA");
            });
            return;
        }

        NSURLSessionDownloadTask *task = [session downloadTaskWithRequest:requests[i]
            completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
            NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
            NSString *mime = response.MIMEType ?: @"";

            if (error || status >= 400 || ![mime.lowercaseString containsString:@"zip"]) {
                // 明确失败，记录后试下一个
                if (error) lastError = error.localizedDescription;
                else if (status >= 400) lastError = [NSString stringWithFormat:@"HTTP %ld", (long)status];
                else lastError = [NSString stringWithFormat:@"返回类型异常（%@）", mime];
                dispatch_async(dispatch_get_main_queue(), ^{ attempt(i + 1); });
                return;
            }

            // 先落盘再验 PK 头 + zip 结构
            NSString *target = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"AppProCandidate%ld.ipa", (long)i]];
            [manager removeItemAtPath:target error:nil];
            NSError *moveError = nil;
            [manager moveItemAtURL:location toURL:[NSURL fileURLWithPath:target] error:&moveError];
            if (moveError) {
                lastError = @"保存失败";
                dispatch_async(dispatch_get_main_queue(), ^{ attempt(i + 1); });
                return;
            }

            // 内容校验：必须是有效 zip 且含 Payload/.app
            BOOL valid = [ADZipArchive extractArchiveAtPath:target
                                                toDirectory:[NSTemporaryDirectory() stringByAppendingPathComponent:@"AppProValidate"]
                                              matchingName:@"Info.plist"
                                                     error:nil];
            if (!valid) {
                [manager removeItemAtPath:target error:nil];
                lastError = @"内容不是有效 IPA";
                dispatch_async(dispatch_get_main_queue(), ^{ attempt(i + 1); });
                return;
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(target, nil);
            });
        }];
        [task resume];
    };

    dispatch_async(dispatch_get_main_queue(), ^{ attempt(0); });
}

@end
