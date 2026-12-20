//
//  TCC.h
//  AppData
//
//  Created by udevs on 21/11/2020.
//

#ifndef ADTCC_h
#define ADTCC_h

FOUNDATION_EXTERN NSString *const kTCCServiceAll;

FOUNDATION_EXTERN int TCCAccessResetForBundle(NSString *service, CFBundleRef bundle);

FOUNDATION_EXTERN NSArray<NSDictionary *> *TCCAccessCopyInformationForBundle(CFBundleRef bundle);

/// TCC 符号是否加载成功；缺失时重置接口一律报失败，不再静默返回成功
FOUNDATION_EXTERN BOOL ADTCCIsAvailable(void);

#endif /* TCC_h */
