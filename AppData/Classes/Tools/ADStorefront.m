//
//  ADStorefront.m
//  App Pro
//

#import "ADStorefront.h"
#import <dlfcn.h>

/// storefrontID 前缀 → 国家代码。Apple 不公开这张表，收录常用区即可。
static NSDictionary<NSString *, NSString *> *ADStorefrontMap(void) {
    static NSDictionary *map;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            @"143441": @"us", @"143465": @"cn", @"143463": @"hk", @"143470": @"tw",
            @"143462": @"jp", @"143444": @"gb", @"143464": @"sg", @"143443": @"de",
            @"143455": @"ca", @"143460": @"au", @"143466": @"kr", @"143471": @"fr",
            @"143472": @"ru", @"143469": @"my", @"143474": @"th", @"143476": @"ph",
            @"143475": @"id", @"143467": @"vn", @"143452": @"fr-ca", @"143468": @"it",
        };
    });
    return map;
}

/// 大区探测顺序：先查账号所在区，再查最可能有货的区
static NSArray<NSString *> *ADStorefrontProbeList(NSString *preferred) {
    NSMutableArray *list = [NSMutableArray array];
    if (preferred.length) [list addObject:preferred];
    for (NSString *code in @[@"us", @"hk", @"tw", @"jp", @"sg", @"gb", @"ca", @"au", @"kr", @"de"]) {
        if (![list containsObject:code]) [list addObject:code];
    }
    return list;
}

@implementation ADStorefront

+ (NSString *)accountCountryCode {
    dlopen("/System/Library/PrivateFrameworks/StoreServices.framework/StoreServices", RTLD_LAZY);
    NSString *code = nil;

    @try {
        Class storeClass = NSClassFromString(@"SSAccountStore");
        id store = nil;
        SEL defaultSel = NSSelectorFromString(@"defaultStore");
        if (storeClass && [storeClass respondsToSelector:defaultSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            store = [storeClass performSelector:defaultSel];
#pragma clang diagnostic pop
        }
        id account = store ? [store valueForKey:@"activeAccount"] : nil;
        for (NSString *key in @[@"storefrontID", @"storefrontIdentifier", @"storefront"]) {
            id value = nil;
            @try { value = [account valueForKey:key]; } @catch (NSException *e) { }
            if (![value isKindOfClass:[NSString class]] || ![value length]) continue;
            // 形如 "143465-19,29" 或 "143441-1,29"
            NSString *prefix = [[value componentsSeparatedByString:@"-"] firstObject];
            NSString *mapped = ADStorefrontMap()[prefix];
            if (mapped.length) { code = mapped; break; }
            if (prefix.length == 2 && [prefix isEqualToString:[prefix lowercaseString]]) { code = prefix; break; }
        }
    } @catch (NSException *exception) {
        NSLog(@"[AppPro] 账号地区读取失败: %@", exception);
    }

    if (!code.length) {
        code = [[NSLocale currentLocale] objectForKey:NSLocaleCountryCode];
    }
    return [code lowercaseString];
}

+ (NSString *)displayNameForCountryCode:(NSString *)code {
    if (!code.length) return @"未知";
    static NSDictionary *names;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        names = @{
            @"cn": @"中国", @"us": @"美国", @"hk": @"香港", @"tw": @"台湾", @"jp": @"日本",
            @"sg": @"新加坡", @"gb": @"英国", @"ca": @"加拿大", @"au": @"澳大利亚",
            @"kr": @"韩国", @"de": @"德国", @"fr": @"法国", @"ru": @"俄罗斯",
            @"my": @"马来西亚", @"th": @"泰国", @"ph": @"菲律宾", @"id": @"印度尼西亚",
            @"vn": @"越南", @"it": @"意大利",
        };
    });
    return names[[code lowercaseString]] ?: [code uppercaseString];
}

+ (void)isTrackID:(NSString *)trackID availableInCountry:(NSString *)country
       completion:(void (^)(BOOL))completion {
    if (!trackID.length || [trackID isEqualToString:@"0"] || !country.length) {
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(NO); });
        return;
    }
    NSString *urlString = [NSString stringWithFormat:
        @"https://itunes.apple.com/lookup?id=%@&country=%@&limit=1&media=software", trackID, country];
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(NO); });
        return;
    }
    NSURLSessionDataTask *task =
        [[NSURLSession sharedSession] dataTaskWithURL:url
                                    completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        BOOL available = NO;
        if (data.length) {
            id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
            NSNumber *count = [json isKindOfClass:[NSDictionary class]] ? json[@"resultCount"] : nil;
            available = ([count isKindOfClass:[NSNumber class]] && count.integerValue > 0);
        }
        NSLog(@"[AppPro] lookup id=%@ country=%@ → %@", trackID, country, available ? @"有货" : @"无货");
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(available); });
    }];
    [task resume];
}

+ (void)findCountryCodesForTrackID:(NSString *)trackID
                        completion:(void (^)(NSArray<NSString *> *))completion {
    if (!trackID.length || [trackID isEqualToString:@"0"]) {
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(@[]); });
        return;
    }

    NSArray<NSString *> *probes = ADStorefrontProbeList([self accountCountryCode]);
    NSMutableArray<NSString *> *found = [NSMutableArray array];
    NSLock *lock = [[NSLock alloc] init];
    dispatch_group_t group = dispatch_group_create();

    for (NSString *code in probes) {
        dispatch_group_enter(group);
        NSString *urlString = [NSString stringWithFormat:
            @"https://itunes.apple.com/lookup?id=%@&country=%@&limit=1&media=software", trackID, code];
        NSURL *url = [NSURL URLWithString:urlString];
        NSURLSessionDataTask *task =
            [[NSURLSession sharedSession] dataTaskWithURL:url
                                        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            if (data.length) {
                id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
                NSNumber *count = [json isKindOfClass:[NSDictionary class]] ? json[@"resultCount"] : nil;
                if ([count isKindOfClass:[NSNumber class]] && count.integerValue > 0) {
                    [lock lock];
                    [found addObject:code];
                    [lock unlock];
                }
            }
            dispatch_group_leave(group);
        }];
        [task resume];
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        NSArray *result = [found sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            return [@( [probes indexOfObject:a] ) compare:@( [probes indexOfObject:b] )];
        }];
        NSLog(@"[AppPro] 该 App 上架区: %@（账号区 %@）", result, [self accountCountryCode]);
        if (completion) completion(result);
    });
}

@end
