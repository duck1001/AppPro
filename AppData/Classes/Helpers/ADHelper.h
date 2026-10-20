//
//  ADHelper.h
//  AppData
//
//  Created by Fouad Raheb on 6/29/20.
//

#import <Foundation/Foundation.h>

#define kSBApplicationShortcutItemType  @"com.duck.apppro"

@interface ADHelper : NSObject

+ (instancetype)sharedInstance;

+ (UIImage *)imageNamed:(NSString *)imageName;
+ (UIImage *)sfSymbol:(NSString *)symbolName pointSize:(CGFloat)pointSize;
+ (UIImage *)actionImage:(NSString *)symbolName fallback:(NSString *)fallbackName;

+ (void)openDirectoryAtURL:(NSURL *)url fromController:(UIViewController *)controller;

+ (SBSApplicationShortcutItem *)applicationShortcutItem;

@end
