//
//  ADAppearance.h
//  AppData
//
//  Created by Fouad Raheb on 3/29/21.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, ADAppearanceStyle) {
    ADAppearanceStyleDark = 0,
    ADAppearanceStyleLight = 1,
    ADAppearanceStyleAutomatic = 2,
};

@interface ADAppearance : NSObject

+ (instancetype)sharedInstance;

/// 自动外观时用面板自己的 trait 判断深浅，不再依赖 currentTraitCollection
- (void)updateSystemInterfaceStyle:(UIUserInterfaceStyle)style;

- (BOOL)isDarkStyle;

/// 面板不透明静态底色（深色纯黑 / 浅色纯白）
- (UIColor *)panelBackgroundColor;

- (UIBlurEffectStyle)blurEffectStyle;

- (UIColor *)primaryTextColor;
- (UIColor *)secondaryTextColor;

- (UIColor *)actionsBarIconTintColor;

- (UIColor *)tableSeparatorColor;
- (UIColor *)tableHeaderTextColor;
- (UIView *)tableCellSelectedBackgroundView;
- (UIImageView *)tableCellChevronImageView;

- (UIActivityIndicatorView *)activityIndicatorView;

#pragma mark - Styles Helpers

+ (void)applyStylesToCell:(UITableViewCell *)cell;

@end
