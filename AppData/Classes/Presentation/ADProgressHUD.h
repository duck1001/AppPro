//
//  ADProgressHUD.h
//  App Pro
//
//  清理动画浮层：环形进度 + 当前 App 名称 + 已释放大小
//

#import <UIKit/UIKit.h>

@interface ADProgressHUD : UIViewController

- (instancetype)initWithTitle:(NSString *)title;

/// 0.0 ~ 1.0，带平滑过渡
- (void)updateProgress:(CGFloat)progress;

/// 主标题（例如「正在清理 微信」）
- (void)updateTitle:(NSString *)title;

/// 副标题（例如「已释放 12.4 MB · 3/8」）
- (void)updateDetail:(NSString *)detail;

/// 兼容旧调用，等同 updateTitle:
- (void)updateText:(NSString *)text;

@end
