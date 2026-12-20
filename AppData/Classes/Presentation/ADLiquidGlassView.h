//
//  ADLiquidGlassView.h
//  App Pro
//
//  仿液态玻璃覆盖层：高光描边、顶部折射、边缘内阴影、缓慢流动的光泽。
//  只负责视觉，userInteractionEnabled = NO，盖在模糊层之上、内容之下。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface ADLiquidGlassView : UIView

@property (nonatomic, assign) CGFloat cornerRadius;
/// 深色外观下描边与高光更亮一点
@property (nonatomic, assign, getter=isDarkStyle) BOOL darkStyle;

- (instancetype)initWithCornerRadius:(CGFloat)cornerRadius;

@end

NS_ASSUME_NONNULL_END
