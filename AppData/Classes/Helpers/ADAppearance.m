//
//  ADAppearance.m
//  AppData
//
//  Created by Fouad Raheb on 3/29/21.
//

#import "ADAppearance.h"

@interface ADAppearance ()
@property (nonatomic, assign) ADAppearanceStyle currentStyle;
@property (nonatomic, assign) UIUserInterfaceStyle systemStyle;
@end

@implementation ADAppearance

+ (instancetype)sharedInstance {
    static dispatch_once_t p = 0;
    __strong static ADAppearance *_sharedInstance = nil;
    dispatch_once(&p, ^{
        _sharedInstance = [[self alloc] init];
        [_sharedInstance initialize];
    });
    return _sharedInstance;
}

- (void)initialize {
    self.currentStyle = [ADSettings appearanceStyle];
    self.systemStyle = UIUserInterfaceStyleUnspecified;

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appDataAppearanceChanged:) name:kAppDataAppearancePreferencesChangedNotification object:nil];
}

- (void)updateSystemInterfaceStyle:(UIUserInterfaceStyle)style {
    self.systemStyle = style;
}

- (void)appDataAppearanceChanged:(NSNotification *)notification {
    self.currentStyle = [ADSettings appearanceStyle];
}

- (BOOL)isDarkStyle {
    if (self.currentStyle == ADAppearanceStyleAutomatic) {
        if (@available(iOS 13.0, *)) {
            if (self.systemStyle == UIUserInterfaceStyleDark) return YES;
            if (self.systemStyle == UIUserInterfaceStyleLight) return NO;
            // 还没喂过面板 trait 时退回当前 trait（面板会在 viewWillAppear/layout 里喂）
            return [UITraitCollection currentTraitCollection].userInterfaceStyle == UIUserInterfaceStyleDark;
        }
    }
    return self.currentStyle == ADAppearanceStyleDark;
}

#pragma mark - Colors

// 面板毛玻璃的透明度阶梯（越靠前越透）：
//   SystemUltraThinMaterial < SystemThinMaterial < SystemMaterial < SystemThickMaterial
// 深色原来用的是 UIBlurEffectStyleDark（≈ regular 的实度），
// 现在统一走 ThinMaterial，跟浅色一个厚度，透一点点但文字仍然压得住。
- (UIBlurEffectStyle)blurEffectStyle {
    if (@available(iOS 13.0, *)) {
        // 再透一档：UltraThin，桌面底图能透出来
        return self.isDarkStyle ? UIBlurEffectStyleSystemUltraThinMaterialDark
                                : UIBlurEffectStyleSystemUltraThinMaterialLight;
    }
    return self.isDarkStyle ? UIBlurEffectStyleDark : UIBlurEffectStyleLight;
}

- (UIColor *)primaryTextColor {
    // 自动外观下：浅色全黑、深色全白
    return self.isDarkStyle ? [UIColor whiteColor] : [UIColor blackColor];
}

- (UIColor *)secondaryTextColor {
    // 按用户要求：不再区分主/次，浅色一律黑、深色一律白
    return self.isDarkStyle ? [UIColor whiteColor] : [UIColor blackColor];
}

- (UIColor *)actionsBarIconTintColor {
    return self.isDarkStyle ? [UIColor whiteColor] : [UIColor blackColor];
}

- (UIColor *)tableSeparatorColor {
    return [UIColor separatorColor];
}

- (UIColor *)tableHeaderTextColor {
    return self.isDarkStyle ? [UIColor whiteColor] : [UIColor blackColor];
}

- (UIView *)tableCellSelectedBackgroundView {
    UIView *backgroundView = [[UIView alloc] init];
    backgroundView.backgroundColor = self.isDarkStyle ? [[UIColor grayColor] colorWithAlphaComponent:0.15] : [[UIColor grayColor] colorWithAlphaComponent:0.35];
    return backgroundView;
}

- (UIImageView *)tableCellChevronImageView {
    UIImage *image = nil;
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold];
        NSString *name = [UIApplication sharedApplication].userInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft ? @"chevron.left" : @"chevron.right";
        image = [[UIImage systemImageNamed:name withConfiguration:config] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    if (!image) {
        if ([UIApplication sharedApplication].userInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft) {
            image = [[ADHelper imageNamed:@"ChevronLeft"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        } else {
            image = [[ADHelper imageNamed:@"ChevronRight"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
    }
    UIImageView *imageView = [[UIImageView alloc] initWithImage:image];
    imageView.frame = CGRectMake(0, 0, 12, 16);
    imageView.contentMode = UIViewContentModeScaleAspectFit;
    imageView.tintColor = self.isDarkStyle ? [UIColor colorWithRed:0.66 green:0.66 blue:0.66 alpha:0.7] : [[UIColor grayColor] colorWithAlphaComponent:0.7];
    return imageView;
}

- (UIActivityIndicatorView *)activityIndicatorView {
    UIActivityIndicatorView *activityIndicatorView = nil;
    if (@available(iOS 13.0, *)) {
        activityIndicatorView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    } else {
        activityIndicatorView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
    }
    activityIndicatorView.color = [self secondaryTextColor];
    return activityIndicatorView;
}

#pragma mark - Styles Helpers

+ (void)applyStylesToCell:(UITableViewCell *)cell {
    cell.textLabel.textColor = [ADAppearance.sharedInstance primaryTextColor];
    cell.detailTextLabel.textColor = [ADAppearance.sharedInstance secondaryTextColor];
    
    if (cell.selectionStyle != UITableViewCellSelectionStyleNone) {
        cell.selectedBackgroundView = [ADAppearance.sharedInstance tableCellSelectedBackgroundView];
    }
}

@end
