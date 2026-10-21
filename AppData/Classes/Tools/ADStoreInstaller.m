//
//  ADStoreInstaller.m
//  App Pro
//

#import "ADStoreInstaller.h"
#import <dlfcn.h>

@implementation ADStoreInstaller

static NSString *const kASDPath   = @"/System/Library/PrivateFrameworks/AppStoreDaemon.framework/AppStoreDaemon";
static NSString *const kSKUIPath  = @"/System/Library/PrivateFrameworks/StoreKitUI.framework/StoreKitUI";

+ (void)loadFrameworks {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dlopen(kASDPath.UTF8String, RTLD_LAZY);
        dlopen(kSKUIPath.UTF8String, RTLD_LAZY);
    });
}

/// App Store 购买参数，appExtVrsId 就是"降级钥匙"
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
        if (completion) completion(NO, @"缺少 App Store ID");
        return;
    }
    [self loadFrameworks];

    NSString *buyParams = [self buyParametersForTrackID:trackID externalID:externalID];
    NSDictionary *context = @{
        @"trackID": trackID,
        @"externalID": externalID,
        @"bundleID": bundleID ?: @"",
        @"buyParams": buyParams,
    };

    // 依次尝试三条私有路径，任一成功即返回
    NSString *error = nil;
    if ([self purchaseViaASDPurchaseManager:context error:&error]) {
        if (completion) completion(YES, nil);
        return;
    }
    if ([self purchaseViaSKUIItem:context error:&error]) {
        if (completion) completion(YES, nil);
        return;
    }
    if ([self purchaseViaRawBuyParameters:context error:&error]) {
        if (completion) completion(YES, nil);
        return;
    }
    if (completion) completion(NO, error.length ? error : @"商店拒绝下单");
}

#pragma mark - 路径 1：ASDPurchase + ASDPurchaseManager

+ (BOOL)purchaseViaASDPurchaseManager:(NSDictionary *)context error:(NSString **)errorMessage {
    Class purchaseClass = NSClassFromString(@"ASDPurchase");
    Class managerClass = NSClassFromString(@"ASDPurchaseManager");
    if (!purchaseClass || !managerClass) {
        if (errorMessage) *errorMessage = @"AppStoreDaemon 不可用";
        return NO;
    }

    @try {
        id purchase = [[purchaseClass alloc] init];
        if (!purchase) return NO;

        // 私有属性用 KVC 逐项设置，缺一个不影响其它
        NSDictionary *fields = @{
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
        };
        for (NSString *key in fields) {
            @try { [purchase setValue:fields[key] forKey:key]; } @catch (NSException *e) { }
        }

        id manager = nil;
        for (NSString *selectorName in @[@"sharedManager", @"purchaseManager", @"defaultManager", @"new"]) {
            SEL sel = NSSelectorFromString(selectorName);
            if ([managerClass respondsToSelector:sel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                manager = [managerClass performSelector:sel];
#pragma clang diagnostic pop
                if (manager) break;
            }
        }
        if (!manager) {
            if (errorMessage) *errorMessage = @"找不到 ASDPurchaseManager";
            return NO;
        }

        for (NSString *selectorName in @[@"purchase:", @"startPurchase:", @"processPurchase:", @"addPurchase:",
                                         @"purchaseWithRequest:", @"performPurchase:", @"beginPurchase:"]) {
            SEL sel = NSSelectorFromString(selectorName);
            if (![manager respondsToSelector:sel]) continue;
            @try {
                typedef void (*ADVoidObjFn)(id, SEL, id);
                ADVoidObjFn function = (ADVoidObjFn)[manager methodForSelector:sel];
                if (function) {
                    function(manager, sel, purchase);
                    return YES;
                }
            } @catch (NSException *e) {
                NSLog(@"[AppPro] ASD %@ threw: %@", selectorName, e);
            }
        }
        if (errorMessage) *errorMessage = @"ASDPurchaseManager 无可用下单方法";
        return NO;
    } @catch (NSException *exception) {
        NSLog(@"[AppPro] ASD path failed: %@", exception);
        if (errorMessage) *errorMessage = @"商店下单异常";
        return NO;
    }
}

#pragma mark - 路径 2：SKUIItem + 客户端上下文（原版 AppData 的做法）

+ (BOOL)purchaseViaSKUIItem:(NSDictionary *)context error:(NSString **)errorMessage {
    Class itemClass = NSClassFromString(@"SKUIItem");
    Class contextClass = NSClassFromString(@"SKUIClientContext");
    Class managerClass = NSClassFromString(@"ASDPurchaseManager");
    if (!itemClass || !contextClass || !managerClass) {
        if (errorMessage) *errorMessage = @"StoreKitUI 不可用";
        return NO;
    }

    @try {
        id clientContext = nil;
        SEL defaultSel = NSSelectorFromString(@"defaultContext");
        if ([contextClass respondsToSelector:defaultSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            clientContext = [contextClass performSelector:defaultSel];
#pragma clang diagnostic pop
        }

        id item = nil;
        SEL initSel = NSSelectorFromString(@"initWithLookupDictionary:");
        if ([itemClass instancesRespondToSelector:initSel]) {
            typedef id (*ADInitDictFn)(id, SEL, id);
            ADInitDictFn function = (ADInitDictFn)[itemClass instanceMethodForSelector:initSel];
            if (function) {
                NSDictionary *lookup = @{
                    @"adamId": context[@"trackID"],
                    @"bundleId": context[@"bundleID"],
                    @"externalVersionId": context[@"externalID"],
                    @"kind": @"software",
                };
                item = function([itemClass alloc], initSel, lookup);
            }
        }
        if (!item) {
            if (errorMessage) *errorMessage = @"SKUIItem 构造失败";
            return NO;
        }
        @try { [item setValue:@"iosSoftware" forKey:@"_itemKindString"]; } @catch (NSException *e) { }

        id manager = nil;
        SEL sharedSel = NSSelectorFromString(@"sharedManager");
        if ([managerClass respondsToSelector:sharedSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            manager = [managerClass performSelector:sharedSel];
#pragma clang diagnostic pop
        }
        if (!manager) {
            if (errorMessage) *errorMessage = @"找不到 ASDPurchaseManager";
            return NO;
        }

        // _performPurchases:hasBundlePurchase:withClientContext:completionBlock:
        SEL performSel = NSSelectorFromString(@"_performPurchases:hasBundlePurchase:withClientContext:completionBlock:");
        if ([manager respondsToSelector:performSel]) {
            typedef void (*ADPerformFn)(id, SEL, id, BOOL, id, id);
            ADPerformFn function = (ADPerformFn)[manager methodForSelector:performSel];
            if (function) {
                function(manager, performSel, @[item], NO, clientContext, ^(id result) {
                    NSLog(@"[AppPro] purchase result: %@", result);
                });
                return YES;
            }
        }
        if (errorMessage) *errorMessage = @"无 _performPurchases 入口";
        return NO;
    } @catch (NSException *exception) {
        NSLog(@"[AppPro] SKUI path failed: %@", exception);
        if (errorMessage) *errorMessage = @"StoreKitUI 下单异常";
        return NO;
    }
}

#pragma mark - 路径 3：裸 buyParams

+ (BOOL)purchaseViaRawBuyParameters:(NSDictionary *)context error:(NSString **)errorMessage {
    Class managerClass = NSClassFromString(@"ASDPurchaseManager");
    if (!managerClass) return NO;

    SEL rawSel = NSSelectorFromString(@"purchaseWithBuyParameters:");
    if (![managerClass instancesRespondToSelector:rawSel]) {
        rawSel = NSSelectorFromString(@"purchaseWithBuyParameters:completionBlock:");
    }
    // 类方法形式
    if ([managerClass respondsToSelector:@selector(purchaseWithBuyParameters:)]) {
        typedef void (*ADClassRawFn)(id, SEL, id);
        ADClassRawFn classFn = (ADClassRawFn)[managerClass methodForSelector:@selector(purchaseWithBuyParameters:)];
        if (classFn) {
            classFn(managerClass, @selector(purchaseWithBuyParameters:), context[@"buyParams"]);
            return YES;
        }
    }

    id manager = nil;
    SEL sharedSel = NSSelectorFromString(@"sharedManager");
    if ([managerClass respondsToSelector:sharedSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        manager = [managerClass performSelector:sharedSel];
#pragma clang diagnostic pop
    }
    if (!manager) return NO;

    @try {
        if ([manager respondsToSelector:rawSel]) {
            typedef void (*ADRawFn)(id, SEL, id);
            ADRawFn function = (ADRawFn)[manager methodForSelector:rawSel];
            if (function) {
                function(manager, rawSel, context[@"buyParams"]);
                return YES;
            }
        }
    } @catch (NSException *exception) {
        NSLog(@"[AppPro] raw purchase failed: %@", exception);
    }
    if (errorMessage) *errorMessage = @"无裸 buyParams 入口";
    return NO;
}

@end
