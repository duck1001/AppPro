//
//  ADHelper.h
//  AppData
//
//  Created by Fouad Raheb on 6/29/20.
//

#import <Foundation/Foundation.h>

#define kSBApplicationShortcutItemType  @"com.duck.apppro"
#define kSBApplicationShortcutClearCachesType @"com.duck.apppro.clearcaches"

@interface ADHelper : NSObject

+ (instancetype)sharedInstance;

+ (UIImage *)imageNamed:(NSString *)imageName;
+ (UIImage *)sfSymbol:(NSString *)symbolName pointSize:(CGFloat)pointSize;
+ (UIImage *)actionImage:(NSString *)symbolName fallback:(NSString *)fallbackName;

/// 清理所有正在运行的 App 的 Library/Caches 与 tmp
+ (void)clearCachesOfRunningApplicationsWithCompletion:(void (^)(NSInteger count, NSString *formattedSize))completion;

+ (void)openDirectoryAtURL:(NSURL *)url fromController:(UIViewController *)controller;

+ (SBSApplicationShortcutItem *)applicationShortcutItem;
+ (NSArray *)applicationShortcutItems;

@end
