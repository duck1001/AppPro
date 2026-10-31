//
//  ADActionsBarView.h
//  AppData
//
//  Created by Fouad Raheb on 12/3/20.
//  Copyright © 2020 Fouad Raheb. All rights reserved.
//

#import <UIKit/UIKit.h>

typedef void(^ADActionBarBlock)(void);

@interface ADActionsBarView : UIStackView

/// 单行按钮高度
+ (CGFloat)rowHeight;
/// 指定行数的整体高度（含行间距）
+ (CGFloat)heightForRows:(NSInteger)rows;

/// 当前已有几行
@property (nonatomic, assign, readonly) NSInteger rowsCount;

/// 往当前行追加一个按钮
- (void)addItemWithTitle:(NSString *)title detail:(NSString *)detail image:(UIImage *)image handler:(ADActionBarBlock)handler;

/// 开始新的一行（之后的 item 放到下一行）
- (void)addRow;

- (void)setTitle:(NSString *)title forItemAtIndex:(NSInteger)index;
- (void)setDetail:(NSString *)detail forItemAtIndex:(NSInteger)index;

- (void)hideLoadingIndicatorForItemAtIndex:(NSInteger)index;
- (void)showLoadingIndicatorForItemAtIndex:(NSInteger)index;

- (void)setItemEnabled:(BOOL)enabled atIndex:(NSInteger)index;

@end
