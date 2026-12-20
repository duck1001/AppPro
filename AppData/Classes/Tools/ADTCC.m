//
//  TCC.m
//  AppData
//
//  Created by udevs on 21/11/2020.
//

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import "ADTCC.h"

NSString *const kTCCServiceAll = @"kTCCServiceAll";

static int (*TCCAccessResetForBundle_Ptr) (NSString *, CFBundleRef);
static CFArrayRef (*TCCAccessCopyInformationForBundle_Ptr)(CFBundleRef);


int TCCAccessResetForBundle(NSString *service, CFBundleRef bundle) {
    if (!TCCAccessResetForBundle_Ptr) return -1;
    return TCCAccessResetForBundle_Ptr(service, bundle);
}

BOOL ADTCCIsAvailable(void) {
    return TCCAccessResetForBundle_Ptr != NULL && TCCAccessCopyInformationForBundle_Ptr != NULL;
}

NSArray<NSDictionary *> *TCCAccessCopyInformationForBundle(CFBundleRef bundle) {
    if (TCCAccessCopyInformationForBundle_Ptr) {
        CFArrayRef array = TCCAccessCopyInformationForBundle_Ptr(bundle);
        NSArray *objcArray = (__bridge_transfer NSArray *)array;
        return [objcArray copy];
    }
    return NULL;
}


__attribute__((constructor))
static void initializeFunctions() {
    void *handle = dlopen("/System/Library/PrivateFrameworks/TCC.framework/TCC", RTLD_LAZY);
    if (handle) {
        TCCAccessResetForBundle_Ptr = dlsym(handle, "TCCAccessResetForBundle");
        TCCAccessCopyInformationForBundle_Ptr = dlsym(handle, "TCCAccessCopyInformationForBundle");
        // 不 dlclose：dlsym 拿到的指针属于这个 handle，关掉就变成悬空指针
    }
}
