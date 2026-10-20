//
//  ADStoreClient.m
//  App Pro
//

#import "ADStoreClient.h"

@implementation ADStoreVersion
@end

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
        config.timeoutIntervalForRequest = 20.0;
        config.timeoutIntervalForResource = 45.0;
        _session = [NSURLSession sessionWithConfiguration:config];
        _source = [[NSUserDefaults standardUserDefaults] integerForKey:@"ADStoreSource"];
    }
    return self;
}

- (NSArray <NSString *> *)sourceDisplayNames {
    return @[@"iosdump", @"bilin"];
}

- (NSString *)sourceDisplayName {
    NSArray *names = [self sourceDisplayNames];
    if (self.source < 0 || self.source >= (NSInteger)names.count) return names.firstObject;
    return names[self.source];
}

- (void)selectSourceAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)[self sourceDisplayNames].count) return;
    self.source = (ADStoreSource)index;
    [[NSUserDefaults standardUserDefaults] setInteger:index forKey:@"ADStoreSource"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

#pragma mark - Fetch

- (void)fetchVersionsForBundleID:(NSString *)bundleID
                          itemID:(NSString *)itemID
                      completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    if (self.source == ADStoreSourceIosDump) {
        [self fetchIosDumpWithItemID:itemID completion:completion];
    } else {
        [self fetchBilinWithBundleID:bundleID completion:completion];
    }
}

// https://iosdump.apdoilaan.work/history/{appId}
// -> {"code":200,"total":647,"data":[{"bundle_version":"584.0.0","external_identifier":893134184,"size":0,"created_at":"..."}]}
- (void)fetchIosDumpWithItemID:(NSString *)itemID completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    if (itemID.length == 0 || [itemID isEqualToString:@"0"]) {
        completion(nil, @"该应用没有 App Store 数字 ID，无法查询版本历史");
        return;
    }
    NSString *urlString = [NSString stringWithFormat:@"https://iosdump.apdoilaan.work/history/%@", itemID];
    [self GET:urlString completion:^(NSDictionary *json, NSString *error) {
        if (error) { completion(nil, error); return; }
        NSArray *data = json[@"data"];
        if (![data isKindOfClass:[NSArray class]]) {
            completion(nil, @"接口返回格式异常");
            return;
        }
        NSMutableArray *result = [NSMutableArray array];
        for (NSDictionary *item in data) {
            if (![item isKindOfClass:[NSDictionary class]]) continue;
            ADStoreVersion *v = [ADStoreVersion new];
            v.version = [item[@"bundle_version"] description] ?: @"";
            v.externalID = [item[@"external_identifier"] description] ?: @"";
            v.date = [item[@"created_at"] description] ?: @"";
            v.size = [item[@"size"] longLongValue];
            if (v.version.length) [result addObject:v];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (result.count == 0) completion(nil, @"没有查询到历史版本");
            else completion(result, nil);
        });
    }];
}

// https://i.bilin.eu.org/vers/{bundleId}  —— 返回结构未公开，做兼容解析：
// 支持 {"versions":[...]} / {"data":[...]} / 直接数组，元素可为字符串或字典
- (void)fetchBilinWithBundleID:(NSString *)bundleID completion:(void (^)(NSArray<ADStoreVersion *> *, NSString *))completion {
    if (bundleID.length == 0) {
        completion(nil, @"缺少 Bundle ID");
        return;
    }
    NSString *urlString = [NSString stringWithFormat:@"https://i.bilin.eu.org/vers/%@", bundleID];
    [self GET:urlString completion:^(NSDictionary *json, NSString *error) {
        if (error) { completion(nil, error); return; }
        id list = json[@"versions"] ?: json[@"data"] ?: json[@"result"];
        if (![list isKindOfClass:[NSArray class]]) {
            completion(nil, @"bilin 接口返回格式无法解析");
            return;
        }
        NSMutableArray *result = [NSMutableArray array];
        for (id item in (NSArray *)list) {
            ADStoreVersion *v = [ADStoreVersion new];
            if ([item isKindOfClass:[NSString class]]) {
                v.version = item;
            } else if ([item isKindOfClass:[NSDictionary class]]) {
                v.version = [item[@"version"] ?: item[@"bundle_version"] description] ?: @"";
                v.externalID = [item[@"external_identifier"] ?: item[@"externalId"] description] ?: @"";
                v.date = [item[@"created_at"] ?: item[@"date"] description] ?: @"";
            }
            if (v.version.length) [result addObject:v];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (result.count == 0) completion(nil, @"没有查询到历史版本");
            else completion(result, nil);
        });
    }];
}

#pragma mark - Networking

- (void)GET:(NSString *)urlString completion:(void (^)(NSDictionary *json, NSString *error))completion {
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) { completion(nil, @"接口地址无效"); return; }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    [request setValue:@"AppPro/0.0.1 (iPhone; iOS)" forHTTPHeaderField:@"User-Agent"];
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, error.localizedDescription ?: @"网络请求失败"); });
            return;
        }
        NSInteger code = [(NSHTTPURLResponse *)response statusCode];
        if (code < 200 || code >= 300) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, [NSString stringWithFormat:@"接口返回 HTTP %ld", (long)code]); });
            return;
        }
        NSError *jsonError = nil;
        id obj = [NSJSONSerialization JSONObjectWithData:data ?: [NSData data] options:0 error:&jsonError];
        if (![obj isKindOfClass:[NSDictionary class]]) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, @"接口返回非 JSON"); });
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(obj, nil); });
    }];
    [task resume];
}

@end
