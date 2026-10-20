//
//  ADStoreClient.m
//  App Pro
//

#import "ADStoreClient.h"

@implementation ADStoreVersion
@end

static NSString *const kADStoreSourceKey = @"ADStoreSource";

@interface ADStoreClient ()
@property (nonatomic, strong) NSURLSession *session;
@end

@implementation ADStoreClient

+ (instancetype)sharedInstance {
    static dispatch_once_t once;
    static ADStoreClient *instance;
    dispatch_once(&once, ^{ instance = [[self alloc] init]; });
    return instance;
}

- (instancetype)init {
    if (self = [super init]) {
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.timeoutIntervalForRequest = 15.0;
        config.timeoutIntervalForResource = 30.0;
        config.HTTPAdditionalHeaders = @{@"User-Agent": @"AppPro/0.0.2 (iPhone; iOS)"};
        _session = [NSURLSession sessionWithConfiguration:config];
        // 默认 bilin
        if ([[NSUserDefaults standardUserDefaults] objectForKey:kADStoreSourceKey] == nil) {
            _source = ADStoreSourceBilin;
        } else {
            _source = [[NSUserDefaults standardUserDefaults] integerForKey:kADStoreSourceKey];
        }
    }
    return self;
}

- (NSArray<NSString *> *)sourceDisplayNames {
    return @[@"bilin", @"iosdump"];
}

- (NSString *)sourceDisplayName {
    NSArray *names = [self sourceDisplayNames];
    if (self.source < 0 || self.source >= (NSInteger)names.count) return names.firstObject;
    return names[self.source];
}

- (void)selectSourceAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)[self sourceDisplayNames].count) return;
    self.source = (ADStoreSource)index;
    [[NSUserDefaults standardUserDefaults] setInteger:index forKey:kADStoreSourceKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

#pragma mark - Fetch（选中接口失败时自动回退另一个）

- (void)fetchVersionsForBundleID:(NSString *)bundleID
                          itemID:(NSString *)itemID
                      completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    ADStoreSource primary = self.source;
    [self fetchWithSource:primary bundleID:bundleID itemID:itemID completion:^(NSArray<ADStoreVersion *> *versions, NSString *error) {
        if (versions.count > 0) {
            completion(versions, nil);
            return;
        }
        ADStoreSource fallback = (primary == ADStoreSourceBilin) ? ADStoreSourceIosDump : ADStoreSourceBilin;
        [self fetchWithSource:fallback bundleID:bundleID itemID:itemID completion:^(NSArray<ADStoreVersion *> *v2, NSString *e2) {
            if (v2.count > 0) {
                NSString *note = [NSString stringWithFormat:@"%@ 接口无数据，已使用 %@", [self nameForSource:primary], [self nameForSource:fallback]];
                completion(v2, note);
            } else {
                completion(nil, e2.length ? e2 : (error.length ? error : @"没有查询到历史版本"));
            }
        }];
    }];
}

- (NSString *)nameForSource:(ADStoreSource)source {
    NSArray *names = [self sourceDisplayNames];
    if (source < 0 || source >= (NSInteger)names.count) return names.firstObject;
    return names[source];
}

- (void)fetchWithSource:(ADStoreSource)source
               bundleID:(NSString *)bundleID
                 itemID:(NSString *)itemID
             completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    if (source == ADStoreSourceBilin) {
        [self fetchBilinWithItemID:itemID completion:completion];
    } else {
        [self fetchIosDumpWithItemID:itemID completion:completion];
    }
}

// iosdump: https://iosdump.apdoilaan.work/history/{itemId}
- (void)fetchIosDumpWithItemID:(NSString *)itemID completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    if (itemID.length == 0 || [itemID isEqualToString:@"0"]) {
        completion(nil, @"该应用没有 App Store 数字 ID，iosdump 无法查询");
        return;
    }
    NSString *url = [NSString stringWithFormat:@"https://iosdump.apdoilaan.work/history/%@", itemID];
    [self GETJSON:url completion:^(id json, NSString *error) {
        if (error) { completion(nil, error); return; }
        NSArray *versions = [self parseVersionListResponse:json];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(versions, versions.count ? nil : @"iosdump 没有查询到历史版本");
        });
    }];
}

- (void)fetchBilinWithItemID:(NSString *)itemID completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    if (itemID.length == 0 || [itemID isEqualToString:@"0"]) {
        completion(nil, @"该应用没有 App Store 数字 ID，bilin 无法查询");
        return;
    }
    NSString *url = [NSString stringWithFormat:@"https://apis.bilin.eu.org/history/%@?page=1", itemID];
    [self GETJSON:url completion:^(id json, NSString *error) {
        if (error) { completion(nil, error); return; }
        NSArray *versions = [self parseVersionListResponse:json];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(versions, versions.count ? nil : @"bilin 没有查询到历史版本");
        });
    }];
}

// 两个接口返回结构一致：{code,total,data:[{bundle_version,external_identifier,size,created_at}]}
- (NSArray<ADStoreVersion *> *)parseVersionListResponse:(id)json {
    NSArray *data = nil;
    if ([json isKindOfClass:[NSDictionary class]]) {
        data = json[@"data"] ?: json[@"versions"] ?: json[@"result"];
    } else if ([json isKindOfClass:[NSArray class]]) {
        data = json;
    }
    if (![data isKindOfClass:[NSArray class]]) return nil;

    NSMutableArray *result = [NSMutableArray array];
    for (id item in data) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        ADStoreVersion *v = [ADStoreVersion new];
        v.version = [item[@"bundle_version"] ?: item[@"version"] description] ?: @"";
        v.externalID = [item[@"external_identifier"] ?: item[@"externalId"] description] ?: @"";
        v.date = [item[@"created_at"] ?: item[@"date"] description] ?: @"";
        v.size = [item[@"size"] longLongValue];
        if (v.version.length) [result addObject:v];
    }
    return result.count ? result : nil;
}

#pragma mark - Networking

- (void)GETJSON:(NSString *)urlString completion:(void (^)(id json, NSString *error))completion {
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) { dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, @"接口地址无效"); }); return; }

    NSURLSessionDataTask *task = [self.session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, error.localizedDescription ?: @"网络请求失败"); });
            return;
        }
        NSInteger code = [(NSHTTPURLResponse *)response statusCode];
        if (code < 200 || code >= 300) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, [NSString stringWithFormat:@"HTTP %ld", (long)code]); });
            return;
        }
        NSError *jsonError = nil;
        id obj = [NSJSONSerialization JSONObjectWithData:data ?: [NSData data] options:0 error:&jsonError];
        if (!obj) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, @"接口返回的不是 JSON"); });
            return;
        }
        completion(obj, nil);
    }];
    [task resume];
}

@end
