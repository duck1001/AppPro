//
//  ADStorefront.h
//  App Pro
//
//  账号所在区 vs App 所在区的判定。
//  国区账号降级 Telegram 这类「不在国区上架」的 App 时，
//  版本源必然空，此时要告诉用户「换个区」，而不是报「没有下载源」。
//

#import <Foundation/Foundation.h>

@interface ADStorefront : NSObject

/// 当前 App Store 账号所在区（cn / us / hk …）；拿不到账号信息时退回设备区域
+ (NSString *)accountCountryCode;

/// 国家代码 → 中文名，未知则原样返回大写
+ (NSString *)displayNameForCountryCode:(NSString *)code;

/// 单区探测：这个 App 在该区 App Store 上是否有货（下载前置条件）
+ (void)isTrackID:(NSString *)trackID availableInCountry:(NSString *)country
       completion:(void (^)(BOOL available))completion;

/// 用 iTunes lookup 逐区探测，返回上架该 App 的地区列表（首个即账号应切换的目标区）
+ (void)findCountryCodesForTrackID:(NSString *)trackID
                        completion:(void (^)(NSArray<NSString *> *countryCodes))completion;

@end
