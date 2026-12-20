//
//  ADStoreInstaller.m
//  App Pro
//
//  照 DBF 降级源码（DowngradeService）重写：
//  不是 ASDPurchaseManager，是 SKUIItemStateCenter。
//
//  buyParams = productType=C&price=0&salableAdamId={appId}
//            &pricingParameters=pricingParameter&appExtVrsId={versionId}
//            &clientBuyId=1&installed=0&trolled=1
//
//  SKUIItemOffer {buyParams}  →  SKUIItem {_itemOffer: appId}
//    item._itemOffer = offer
//    item._itemKindString = "iosSoftware"
//    item._versionIdentifier = versionId
//  SKUIItemStateCenter _newPurchasesWithItems:
//    → _performPurchases:hasBundlePurchase:withClientContext:completionBlock:
//
//  下载 / 验签 / 落盘全部是 Apple 自己的链路；这里只负责把请求怼给商店。
//  任何 URL 跳转一律不做。
//

#import "ADStoreInstaller.h"
#import <dlfcn.h>
#import <objc/runtime.h>
#import <Security/Security.h>
#include <CoreFoundation/CoreFoundation.h>

// SecTask 是私有头 <Security/SecTask.h> 里的东西，SDK 不导出，手工声明
typedef struct __SecTask *SecTaskRef;
extern SecTaskRef SecTaskCreateFromSelf(CFAllocatorRef allocator);
extern CFTypeRef SecTaskCopyValueForEntitlement(SecTaskRef task, CFStringRef entitlement, CFErrorRef *error);

static NSString *const kSKUIPath = @"/System/Library/PrivateFrameworks/StoreKitUI.framework/StoreKitUI";

/// 购买请求在途时不允许再提交：连续提交会被商店当成两笔购买，重复要求密码。
/// 用开始时间而不是纯 BOOL —— 某些失败路径不回回调，纯 BOOL 会永远锁死。
static const NSTimeInterval kPurchaseLockTimeout = 180.0;

@implementation ADStoreInstaller

static NSDate *gPurchaseStartedAt = nil;

#pragma mark - 能力

+ (void)loadStoreKitUI {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dlopen(kSKUIPath.UTF8String, RTLD_LAZY);
    });
}

+ (BOOL)isAvailable {
    [self loadStoreKitUI];
    return (NSClassFromString(@"SKUIItemStateCenter") != nil) &&
           (NSClassFromString(@"SKUIItem") != nil) &&
           (NSClassFromString(@"SKUIItemOffer") != nil) &&
           (NSClassFromString(@"SKUIClientContext") != nil);
}

/// support/downgrade-entitlements.plist 里与降级 / 安装直接相关的项。
/// 独立 app 靠这份文件签名生效；tweak 注入时继承宿主（SpringBoard）权限，
/// 所以这里逐项探测并打日志 —— 缺哪项，失败就是哪项造成的。
+ (NSArray<NSString *> *)downgradeEntitlementKeys {
    return @[
        @"platform-application",
        @"com.apple.private.security.no-sandbox",
        @"com.apple.private.security.container-manager",
        @"com.apple.private.MobileContainerManager.allowed",
        @"com.apple.security.exception.files.absolute-path.read-write",
        @"com.apple.private.security.storage.AppDataContainers",
        @"com.apple.private.security.storage.AppBundles",
        @"com.apple.private.mobileinstall.allowedSPI",
        @"com.apple.private.mobileinstall.installation-enabled",
        @"com.apple.private.mobileinstall.upgrade-enabled",
        @"com.apple.private.uninstall.deletion",
        @"com.apple.private.coreservices.canmaplsdatabase",
        @"com.apple.itunesstored.private",
    ];
}

+ (BOOL)hasStoreEntitlement {
    static BOOL logged = NO;
    BOOL granted = NO;
    NSMutableArray<NSString *> *missing = [NSMutableArray array];

    SecTaskRef task = SecTaskCreateFromSelf(NULL);
    if (task) {
        for (NSString *key in [self downgradeEntitlementKeys]) {
            CFTypeRef value = SecTaskCopyValueForEntitlement(task, (__bridge CFStringRef)key, NULL);
            BOOL present = (value != NULL);
            if (value) CFRelease(value);
            if (!present) [missing addObject:key];
            if ([key isEqualToString:@"com.apple.itunesstored.private"]) granted = present;
        }
        CFRelease(task);
    }

    if (!logged) {
        logged = YES;
        ADLog(@"[AppPro] 宿主权限 %lu/%lu，缺: %@",
              (unsigned long)([self downgradeEntitlementKeys].count - missing.count),
              (unsigned long)[self downgradeEntitlementKeys].count,
              missing.count ? [missing componentsJoinedByString:@", "] : @"无");
    }
    return granted;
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
    if (![self isAvailable]) {
        if (completion) completion(NO, @"StoreKitUI 私有类缺失，升级通道不可用");
        return;
    }

    long long appId = [trackID longLongValue];
    long long versionId = [externalID longLongValue];
    if (appId <= 0) {
        if (completion) completion(NO, @"App Store ID 无效");
        return;
    }
    [self hasStoreEntitlement];
    [self purchaseWithAppId:appId versionId:versionId completion:completion];
}

/// 是否已有购买请求在途（超时视为失效）
+ (BOOL)purchaseInFlight {
    @synchronized ([ADStoreInstaller class]) {
        if (!gPurchaseStartedAt) return NO;
        if (-[gPurchaseStartedAt timeIntervalSinceNow] > kPurchaseLockTimeout) {
            ADLog(@"[AppPro] 上一笔购买请求超时未回调，释放锁");
            gPurchaseStartedAt = nil;
            return NO;
        }
        return YES;
    }
}

#pragma mark - 核心

+ (void)purchaseWithAppId:(long long)appId
                versionId:(long long)versionId
               completion:(void (^)(BOOL, NSString *))completion {

    @synchronized ([ADStoreInstaller class]) {
        if ([self purchaseInFlight]) {
            if (completion) {
                completion(NO, @"上一个下载请求还在处理中。\n\n"
                               @"连续提交会被商店当成两笔购买，从而重复要求输入密码，"
                               @"等它结束再操作。");
            }
            return;
        }
        gPurchaseStartedAt = [NSDate date];
    }

    // 所有出口都走 finish：锁一定会释放，且只认第一次回调
    __block BOOL finished = NO;
    void (^finish)(BOOL, NSString *) = ^(BOOL ok, NSString *message) {
        @synchronized (self) {
            if (finished) return;
            finished = YES;
        }
        gPurchaseStartedAt = nil;
        ADLog(@"[AppPro] purchase %@: %@", ok ? @"ok" : @"fail", message);
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(ok, message);
            });
        }
    };

    NSString *adamId = [NSString stringWithFormat:@"%lld", appId];
    NSString *offerString = nil;
    if (versionId > 0) {
        offerString = [NSString stringWithFormat:
            @"productType=C&price=0&salableAdamId=%@&pricingParameters=pricingParameter"
            @"&appExtVrsId=%lld&clientBuyId=1&installed=0&trolled=1", adamId, versionId];
    } else {
        offerString = [NSString stringWithFormat:
            @"productType=C&price=0&salableAdamId=%@&pricingParameters=pricingParameter"
            @"&clientBuyId=1&installed=0&trolled=1", adamId];
    }
    ADLog(@"[AppPro] 发起请求 adamId=%@ appExtVrsId=%lld", adamId, versionId);

    NSDictionary *offerDict = @{ @"buyParams": offerString };
    NSDictionary *itemDict  = @{ @"_itemOffer": adamId };

    @try {
        Class offerClass = NSClassFromString(@"SKUIItemOffer");
        Class itemClass = NSClassFromString(@"SKUIItem");
        Class centerClass = NSClassFromString(@"SKUIItemStateCenter");
        Class contextClass = NSClassFromString(@"SKUIClientContext");
        if (!offerClass || !itemClass || !centerClass) {
            finish(NO, @"StoreKitUI 私有类缺失");
            return;
        }

        typedef id (*ADInitDictFn)(id, SEL, id);
        SEL initSel = NSSelectorFromString(@"initWithLookupDictionary:");

        ADInitDictFn offerInit = (ADInitDictFn)[offerClass instanceMethodForSelector:initSel];
        ADInitDictFn itemInit  = (ADInitDictFn)[itemClass instanceMethodForSelector:initSel];
        if (!offerInit || !itemInit) {
            finish(NO, @"SKUIItem 初始化入口缺失");
            return;
        }

        id offer = offerInit([offerClass alloc], initSel, offerDict);
        id item  = itemInit([itemClass alloc], initSel, itemDict);

        // 关键三处赋值：offer / 类型 / 版本标识
        [item setValue:offer forKey:@"_itemOffer"];
        [item setValue:@"iosSoftware" forKey:@"_itemKindString"];
        if (versionId > 0) {
            [item setValue:@(versionId) forKey:@"_versionIdentifier"];
        }

        // 后续全部在主线程跑（StoreKitUI 的购买流程要求）
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                id center = nil;
                SEL centerSel = NSSelectorFromString(@"defaultCenter");
                if ([centerClass respondsToSelector:centerSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    center = [centerClass performSelector:centerSel];
#pragma clang diagnostic pop
                }
                if (!center) {
                    finish(NO, @"SKUIItemStateCenter 不可用");
                    return;
                }

                SEL newSel = NSSelectorFromString(@"_newPurchasesWithItems:");
                if (![center respondsToSelector:newSel]) {
                    finish(NO, @"_newPurchasesWithItems 入口缺失");
                    return;
                }
                typedef id (*ADItemsFn)(id, SEL, id);
                ADItemsFn newFn = (ADItemsFn)[center methodForSelector:newSel];
                id purchases = newFn(center, newSel, @[ item ]);
                if (!purchases) {
                    finish(NO, @"请求构造失败，可能是账号未登录");
                    return;
                }

                id clientContext = nil;
                SEL ctxSel = NSSelectorFromString(@"defaultContext");
                if (contextClass && [contextClass respondsToSelector:ctxSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    clientContext = [contextClass performSelector:ctxSel];
#pragma clang diagnostic pop
                }
                if (!clientContext) ADLog(@"[AppPro] SKUIClientContext.defaultContext 为空");

                SEL performSel = NSSelectorFromString(@"_performPurchases:hasBundlePurchase:withClientContext:completionBlock:");
                if (![center respondsToSelector:performSel]) {
                    finish(NO, @"_performPurchases 入口缺失");
                    return;
                }
                typedef void (*ADPerformFn)(id, SEL, id, BOOL, id, id);
                ADPerformFn performFn = (ADPerformFn)[center methodForSelector:performSel];
                // 私有接口可能把 block 存起来，显式 copy 到堆上再传
                void (^purchaseCompletion)(id) = [^(id result) {
                    ADLog(@"[AppPro] 购买回调: %@", result);
                    if ([result isKindOfClass:[NSError class]]) {
                        NSError *error = (NSError *)result;
                        finish(NO, [NSString stringWithFormat:
                                    @"%@\n\n请确认已登录 App Store 账号，且该账号购买过此应用。",
                                    error.localizedDescription ?: @"商店拒绝了该请求"]);
                        return;
                    }
                    finish(YES, @"已向 App Store 提交下载请求");
                } copy];
                performFn(center, performSel, purchases, NO, clientContext, purchaseCompletion);
            } @catch (NSException *exception) {
                ADLog(@"[AppPro] 购买流程异常: %@", exception);
                finish(NO, exception.reason ?: @"购买流程异常");
            }
        });
    } @catch (NSException *exception) {
        ADLog(@"[AppPro] 构造请求异常: %@", exception);
        finish(NO, exception.reason ?: @"构造请求异常");
    }
}


#pragma mark - 安装盯梢

+ (NSString *)installedVersionAtBundleURL:(NSURL *)bundleURL {
    if (!bundleURL) return nil;
    NSData *data = [NSData dataWithContentsOfURL:[bundleURL URLByAppendingPathComponent:@"Info.plist"]];
    if (!data.length) return nil;
    id plist = [NSPropertyListSerialization propertyListWithData:data
                                                        options:NSPropertyListImmutable
                                                         format:NULL
                                                          error:NULL];
    if (![plist isKindOfClass:[NSDictionary class]]) return nil;
    NSDictionary *info = plist;
    return info[@"CFBundleShortVersionString"] ?: info[@"CFBundleVersion"];
}

+ (void)watchInstallOfBundleURL:(NSURL *)bundleURL targetVersion:(NSString *)targetVersion {
    if (!bundleURL || !targetVersion.length) return;

    __block NSInteger ticks = 6;
    [NSTimer scheduledTimerWithTimeInterval:10 repeats:YES block:^(NSTimer *timer) {
        NSString *installed = [self installedVersionAtBundleURL:bundleURL];
        if ([installed isEqualToString:targetVersion]) {
            ADLog(@"[AppPro] 已降到 %@", installed);
            [timer invalidate];
            return;
        }
        if (--ticks <= 0) {
            ADLog(@"[AppPro] 60 秒未见安装（当前 %@，目标 %@）", installed, targetVersion);
            [timer invalidate];
        }
    }];
}

@end
