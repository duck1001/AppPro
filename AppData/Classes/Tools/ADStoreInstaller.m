//
//  ADStoreInstaller.m
//  App Pro
//
//  严格按「降级思路」实现：不实现降级，只实现入口。
//
//  buyParams = productType=C&price=0&salableAdamId={trackId}
//            &pricingParameters=pricingParameter&appExtVrsId={externalVersionId}
//            &clientBuyId=1&installed=0&trolled=1
//
//  主路径 = SKUIItem(lookup dict) + SKUIItemOffer(appExtVrsId) + SKUIClientContext
//           → ASDPurchaseManager newPurchasesWithItems:
//           → _performPurchases:hasBundlePurchase:withClientContext:completionBlock:
//  备用   = ASDPurchase(buyParameters) → ASDPurchaseManager 下单入口
//
//  下载 / 验签 / 落盘全部由 Apple 自己的链路完成，这里只负责把请求怼给 daemon。
//  任何 URL 跳转（itms-apps / itms-services）一律不做。
//

#import "ADStoreInstaller.h"
#import <dlfcn.h>
#import <objc/runtime.h>

static NSString *const kASDPath  = @"/System/Library/PrivateFrameworks/AppStoreDaemon.framework/AppStoreDaemon";
static NSString *const kSKUIPath = @"/System/Library/PrivateFrameworks/StoreKitUI.framework/StoreKitUI";
static NSString *const kSSPath   = @"/System/Library/PrivateFrameworks/StoreServices.framework/StoreServices";

@implementation ADStoreInstaller

#pragma mark - 框架

+ (void)loadFrameworks {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dlopen(kASDPath.UTF8String, RTLD_LAZY);
        dlopen(kSKUIPath.UTF8String, RTLD_LAZY);
        dlopen(kSSPath.UTF8String, RTLD_LAZY);
    });
}

/// 二进制原文的 buyParams 模板
+ (NSString *)buyParametersForTrackID:(NSString *)trackID externalID:(NSString *)externalID {
    return [NSString stringWithFormat:
            @"productType=C&price=0&salableAdamId=%@&pricingParameters=pricingParameter"
            @"&appExtVrsId=%@&clientBuyId=1&installed=0&trolled=1",
            trackID, externalID];
}

#pragma mark - 入口

+ (void)installTrackID:(NSString *)trackID
            externalID:(NSString *)externalID
              bundleID:(NSString *)bundleID
            completion:(void (^)(BOOL, NSString *))completion {
    if (!trackID.length || [trackID isEqualToString:@"0"] || !externalID.length) {
        if (completion) completion(NO, @"缺少 App Store ID 或版本标识");
        return;
    }

    [self loadFrameworks];
    [self dumpPrivateAPIOnce];

    NSString *buyParams = [self buyParametersForTrackID:trackID externalID:externalID];
    NSMutableDictionary *context = [@{
        @"trackID": trackID,
        @"externalID": externalID,
        @"bundleID": bundleID ?: @"",
        @"buyParams": buyParams,
    } mutableCopy];

    NSNumber *dsid = [self activeAccountDSID];
    if (dsid) context[@"dsid"] = dsid;

    // lookup 字典要给 SKUIItem 用，拿不到就用本地拼的最小集合
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *lookup = [self lookupDictionaryForBundleID:context[@"bundleID"] trackID:trackID];
        if (lookup) context[@"lookup"] = lookup;

        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *error = nil;

            // 主路径：SKUIItem 组装（原版 AppData 走的就是这条）
            if ([self purchaseWithSKUIItem:context error:&error]) {
                if (completion) completion(YES, nil);
                return;
            }
            NSLog(@"[AppPro] SKUI path rejected: %@", error);

            // 备用路径：裸 buyParams 怼 daemon
            error = nil;
            if ([self purchaseWithBuyParameters:context error:&error]) {
                if (completion) completion(YES, nil);
                return;
            }
            NSLog(@"[AppPro] raw path rejected: %@", error);

            if (completion) completion(NO, error.length ? error : @"商店拒绝下单");
        });
    });
}

#pragma mark - 账号

/// 当前 iTunes Store 账号 DSID，随购买请求一起给 daemon，能省掉一次登录弹窗的机会就省
+ (NSNumber *)activeAccountDSID {
    @try {
        Class storeClass = NSClassFromString(@"SSAccountStore");
        if (!storeClass) return nil;
        id store = nil;
        SEL defaultSel = NSSelectorFromString(@"defaultStore");
        if ([storeClass respondsToSelector:defaultSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            store = [storeClass performSelector:defaultSel];
#pragma clang diagnostic pop
        }
        if (!store) return nil;
        id account = [store valueForKey:@"activeAccount"];
        if (!account) return nil;
        for (NSString *key in @[@"uniqueIdentifier", @"accountIdentifier", @"dsid"]) {
            id value = nil;
            @try { value = [account valueForKey:key]; } @catch (NSException *e) { }
            if ([value isKindOfClass:[NSNumber class]] && [value longLongValue] > 0) return value;
        }
    } @catch (NSException *exception) {
        NSLog(@"[AppPro] DSID 读取失败: %@", exception);
    }
    return nil;
}

#pragma mark - lookup 字典

+ (NSDictionary *)lookupDictionaryForBundleID:(NSString *)bundleID trackID:(NSString *)trackID {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    if (trackID.length) result[@"adamId"] = trackID;
    if (bundleID.length) result[@"bundleId"] = bundleID;

    NSString *urlString = bundleID.length
        ? [NSString stringWithFormat:@"https://itunes.apple.com/lookup?bundleId=%@&limit=1&media=software&country=cn", bundleID]
        : [NSString stringWithFormat:@"https://itunes.apple.com/lookup?id=%@&limit=1&media=software&country=cn", trackID];
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) return result;

    __block NSDictionary *item = nil;
    dispatch_semaphore_t semaphore = dispatch_semaphore_create(0);
    NSURLSessionDataTask *task =
        [[NSURLSession sharedSession] dataTaskWithURL:url
                                    completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (data.length) {
            id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
            if ([json isKindOfClass:[NSDictionary class]]) {
                NSArray *results = json[@"results"];
                if ([results isKindOfClass:[NSArray class]] && results.count) {
                    item = results.firstObject;
                }
            }
        }
        dispatch_semaphore_signal(semaphore);
    }];
    [task resume];
    dispatch_semaphore_wait(semaphore, dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC));

    if ([item isKindOfClass:[NSDictionary class]]) {
        [result addEntriesFromDictionary:item];
    }
    return result;
}

#pragma mark - 主路径：SKUIItem / SKUIItemOffer / SKUIClientContext

+ (BOOL)purchaseWithSKUIItem:(NSDictionary *)context error:(NSString **)errorMessage {
    Class itemClass = NSClassFromString(@"SKUIItem");
    Class offerClass = NSClassFromString(@"SKUIItemOffer");
    Class contextClass = NSClassFromString(@"SKUIClientContext");
    Class managerClass = NSClassFromString(@"ASDPurchaseManager");
    if (!itemClass || !managerClass) {
        if (errorMessage) *errorMessage = @"AppStoreDaemon / StoreKitUI 不可用";
        return NO;
    }

    @try {
        NSMutableDictionary *lookup = [(context[@"lookup"] ?: @{}) mutableCopy];
        lookup[@"externalVersionId"] = context[@"externalID"];
        lookup[@"adamId"] = context[@"trackID"];
        if (!lookup[@"bundleId"]) lookup[@"bundleId"] = context[@"bundleID"];
        if (!lookup[@"kind"]) lookup[@"kind"] = @"software";

        // 1) SKUIItem
        id item = nil;
        SEL initSel = NSSelectorFromString(@"initWithLookupDictionary:");
        if ([itemClass instancesRespondToSelector:initSel]) {
            typedef id (*ADInitDictFn)(id, SEL, id);
            ADInitDictFn function = (ADInitDictFn)[itemClass instanceMethodForSelector:initSel];
            if (function) item = function([itemClass alloc], initSel, lookup);
        }
        if (!item) {
            if (errorMessage) *errorMessage = @"SKUIItem 构造失败";
            return NO;
        }
        @try { [item setValue:@"iosSoftware" forKey:@"_itemKindString"]; } @catch (NSException *e) { }

        // 2) SKUIItemOffer —— appExtVrsId 挂在这里（md 里注释的 _itemOffer）
        if (offerClass) {
            NSMutableDictionary *offerDict = [@{
                @"price": @0,
                @"priceString": @"免费",
                @"externalVersionIdentifier": context[@"externalID"],
                @"buyParameters": context[@"buyParams"],
                @"actionText": @"下载",
            } mutableCopy];
            if (lookup[@"bundleId"]) offerDict[@"bundleId"] = lookup[@"bundleId"];

            id offer = nil;
            for (NSString *selectorName in @[@"initWithLookupDictionary:", @"initWithOfferDictionary:"]) {
                SEL sel = NSSelectorFromString(selectorName);
                if (![offerClass instancesRespondToSelector:sel]) continue;
                typedef id (*ADInitDictFn)(id, SEL, id);
                ADInitDictFn function = (ADInitDictFn)[offerClass instanceMethodForSelector:sel];
                if (!function) continue;
                @try {
                    offer = function([offerClass alloc], sel, offerDict);
                } @catch (NSException *e) {
                    NSLog(@"[AppPro] SKUIItemOffer %@ threw: %@", selectorName, e);
                }
                if (offer) break;
            }
            if (offer) {
                @try { [item setValue:offer forKey:@"_itemOffer"]; } @catch (NSException *e) { }
                if ([item respondsToSelector:NSSelectorFromString(@"setItemOffer:")]) {
                    @try { [item setValue:offer forKey:@"itemOffer"]; } @catch (NSException *e) { }
                }
            } else {
                NSLog(@"[AppPro] SKUIItemOffer 未构造出来，item 裸送");
            }
        }

        // 3) SKUIClientContext —— 带上它，daemon 才知道用哪个账号会话
        id clientContext = nil;
        if (contextClass) {
            SEL defaultSel = NSSelectorFromString(@"defaultContext");
            if ([contextClass respondsToSelector:defaultSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                clientContext = [contextClass performSelector:defaultSel];
#pragma clang diagnostic pop
            }
            if (!clientContext) {
                @try { clientContext = [[contextClass alloc] init]; } @catch (NSException *e) { }
            }
        }
        if (!clientContext) {
            if (errorMessage) *errorMessage = @"SKUIClientContext 不可用（商店会话未建立）";
            return NO;
        }

        // 4) ASDPurchaseManager
        id manager = [self managerInstance:managerClass];
        if (!manager) {
            if (errorMessage) *errorMessage = @"找不到 ASDPurchaseManager";
            return NO;
        }

        NSArray *purchases = @[item];
        SEL bundleSel = NSSelectorFromString(@"newPurchasesWithItems:");
        if ([manager respondsToSelector:bundleSel]) {
            typedef id (*ADItemsFn)(id, SEL, id);
            ADItemsFn function = (ADItemsFn)[manager methodForSelector:bundleSel];
            if (function) {
                @try {
                    id built = function(manager, bundleSel, @[item]);
                    if ([built isKindOfClass:[NSArray class]] && [built count]) purchases = built;
                } @catch (NSException *e) {
                    NSLog(@"[AppPro] newPurchasesWithItems threw: %@", e);
                }
            }
        }

        // 5) _performPurchases:hasBundlePurchase:withClientContext:completionBlock:
        NSArray<NSString *> *performSelectors = @[
            @"_performPurchases:hasBundlePurchase:withClientContext:completionBlock:",
            @"performPurchases:hasBundlePurchase:withClientContext:completionBlock:",
            @"_performPurchases:hasBundlePurchase:withClientContext:",
        ];
        for (NSString *selectorName in performSelectors) {
            SEL sel = NSSelectorFromString(selectorName);
            if (![manager respondsToSelector:sel]) continue;

            if ([selectorName hasSuffix:@"completionBlock:"]) {
                typedef void (*ADPerformFn)(id, SEL, id, BOOL, id, id);
                ADPerformFn function = (ADPerformFn)[manager methodForSelector:sel];
                if (!function) continue;
                function(manager, sel, purchases, NO, clientContext, ^(id result) {
                    NSLog(@"[AppPro] purchase result: %@", result);
                });
            } else {
                typedef void (*ADPerformFn)(id, SEL, id, BOOL, id);
                ADPerformFn function = (ADPerformFn)[manager methodForSelector:sel];
                if (!function) continue;
                function(manager, sel, purchases, NO, clientContext);
            }
            NSLog(@"[AppPro] purchase submitted via %@ (%lu 笔)", selectorName, (unsigned long)purchases.count);
            return YES;
        }

        if (errorMessage) *errorMessage = @"ASDPurchaseManager 无 _performPurchases 入口";
        return NO;
    } @catch (NSException *exception) {
        NSLog(@"[AppPro] SKUI path failed: %@", exception);
        if (errorMessage) *errorMessage = @"StoreKitUI 下单异常";
        return NO;
    }
}

#pragma mark - 备用路径：ASDPurchase + buyParameters

+ (BOOL)purchaseWithBuyParameters:(NSDictionary *)context error:(NSString **)errorMessage {
    Class purchaseClass = NSClassFromString(@"ASDPurchase");
    Class managerClass = NSClassFromString(@"ASDPurchaseManager");
    if (!purchaseClass || !managerClass) {
        if (errorMessage) *errorMessage = @"AppStoreDaemon 不可用";
        return NO;
    }

    @try {
        id purchase = [[purchaseClass alloc] init];
        if (!purchase) {
            if (errorMessage) *errorMessage = @"ASDPurchase 构造失败";
            return NO;
        }

        NSMutableDictionary *fields = [@{
            @"buyParameters": context[@"buyParams"],
            @"externalVersionIdentifier": context[@"externalID"],
            @"itemIdentifier": @([context[@"trackID"] longLongValue]),
            @"bundleIdentifier": context[@"bundleID"],
            @"productType": @"C",
            @"isFreePurchase": @YES,
            @"isRedownload": @YES,
            @"isUserInitiated": @YES,
            @"installed": @NO,
            @"trolled": @YES,
            @"clientBuyId": @1,
        } mutableCopy];
        if (context[@"dsid"]) {
            fields[@"accountIdentifier"] = context[@"dsid"];
            fields[@"accountID"] = context[@"dsid"];
        }
        for (NSString *key in fields) {
            @try { [purchase setValue:fields[key] forKey:key]; } @catch (NSException *e) { }
        }

        id manager = [self managerInstance:managerClass];
        if (!manager) {
            if (errorMessage) *errorMessage = @"找不到 ASDPurchaseManager";
            return NO;
        }

        for (NSString *selectorName in @[@"purchase:", @"startPurchase:", @"processPurchase:",
                                         @"addPurchase:", @"purchaseWithRequest:", @"beginPurchase:"]) {
            SEL sel = NSSelectorFromString(selectorName);
            if (![manager respondsToSelector:sel]) continue;
            typedef void (*ADVoidObjFn)(id, SEL, id);
            ADVoidObjFn function = (ADVoidObjFn)[manager methodForSelector:sel];
            if (!function) continue;
            function(manager, sel, purchase);
            NSLog(@"[AppPro] raw purchase submitted via %@", selectorName);
            return YES;
        }

        // 只有 buyParams 的入口
        for (NSString *selectorName in @[@"purchaseWithBuyParameters:completionBlock:", @"purchaseWithBuyParameters:"]) {
            SEL sel = NSSelectorFromString(selectorName);
            if (![manager respondsToSelector:sel]) continue;
            if ([selectorName hasSuffix:@"completionBlock:"]) {
                typedef void (*ADParamsFn)(id, SEL, id, id);
                ADParamsFn function = (ADParamsFn)[manager methodForSelector:sel];
                if (!function) continue;
                function(manager, sel, context[@"buyParams"], ^(id result) {
                    NSLog(@"[AppPro] raw result: %@", result);
                });
            } else {
                typedef void (*ADParamsFn)(id, SEL, id);
                ADParamsFn function = (ADParamsFn)[manager methodForSelector:sel];
                if (!function) continue;
                function(manager, sel, context[@"buyParams"]);
            }
            NSLog(@"[AppPro] buyParams submitted via %@", selectorName);
            return YES;
        }

        if (errorMessage) *errorMessage = @"ASDPurchaseManager 无下单入口";
        return NO;
    } @catch (NSException *exception) {
        NSLog(@"[AppPro] raw path failed: %@", exception);
        if (errorMessage) *errorMessage = @"商店下单异常";
        return NO;
    }
}

#pragma mark - 工具

+ (id)managerInstance:(Class)managerClass {
    for (NSString *selectorName in @[@"sharedManager", @"purchaseManager", @"defaultManager", @"sharedInstance"]) {
        SEL sel = NSSelectorFromString(selectorName);
        if (![managerClass respondsToSelector:sel]) continue;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        id manager = [managerClass performSelector:sel];
#pragma clang diagnostic pop
        if (manager) return manager;
    }
    @try { return [[managerClass alloc] init]; } @catch (NSException *e) { }
    return nil;
}

/// 把关键类的实际方法名打出来，固件布局一变就能立刻看到该调什么
+ (void)dumpPrivateAPIOnce {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        for (NSString *name in @[@"ASDPurchaseManager", @"ASDPurchase", @"SKUIItem",
                                 @"SKUIItemOffer", @"SKUIClientContext"]) {
            Class cls = NSClassFromString(name);
            if (!cls) {
                NSLog(@"[AppPro] DUMP %@ 不存在", name);
                continue;
            }
            NSMutableArray *names = [NSMutableArray array];
            unsigned int count = 0;
            Method *methods = class_copyMethodList(cls, &count);
            for (unsigned int i = 0; i < count && i < 200; i++) {
                [names addObject:NSStringFromSelector(method_getName(methods[i]))];
            }
            free(methods);
            NSLog(@"[AppPro] DUMP %@: %@", name, [names componentsJoinedByString:@", "]);
        }
    });
}

@end
