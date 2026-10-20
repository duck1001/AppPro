//
//  ADProgressHUD.h
//  App Pro
//
//  仿 App Store 下载的环形进度浮层
//

#import <UIKit/UIKit.h>

@interface ADProgressHUD : UIViewController

- (instancetype)initWithTitle:(NSString *)title;

/// 0.0 ~ 1.0
- (void)updateProgress:(CGFloat)progress;
- (void)updateText:(NSString *)text;

@end
