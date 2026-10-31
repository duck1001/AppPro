//
//  ADActionsBarView.m
//  AppData
//
//  Created by Fouad Raheb on 12/3/20.
//  Copyright © 2020 Fouad Raheb. All rights reserved.
//

#import "ADActionsBarView.h"
#import "ADAppearance.h"

@interface ADActionButton : UIButton
@property (nonatomic, strong) ADActionBarBlock actionBlock;
@property (nonatomic, assign) BOOL itemEnabled;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, strong) UIImageView *actionImageView;
@property (nonatomic, strong) UIActivityIndicatorView *activityIndicatorView;
@end

@interface ADActionsBarView ()
@property (nonatomic, assign) NSTimeInterval lastTapAt;
@property (nonatomic, strong) UIStackView *currentRow;
@property (nonatomic, strong) NSMutableArray<ADActionButton *> *buttons;
@property (nonatomic, assign) NSInteger rowsCount;
@end

static const CGFloat kADRowHeight = 100.0;
static const CGFloat kADRowSpacing = 12.0;





@implementation ADActionsBarView

+ (CGFloat)rowHeight {
    return kADRowHeight;
}

+ (CGFloat)heightForRows:(NSInteger)rows {
    if (rows <= 0) return kADRowHeight;
    return rows * kADRowHeight + (rows - 1) * kADRowSpacing;
}

- (instancetype)init {
    if (self = [super init]) {
        self.axis = UILayoutConstraintAxisVertical;
        self.alignment = UIStackViewAlignmentFill;
        self.distribution = UIStackViewDistributionFillEqually;
        self.spacing = kADRowSpacing;
        self.backgroundColor = [UIColor clearColor];
        self.buttons = [NSMutableArray array];
        [self addRow];
    }
    return self;
}

- (void)addRow {
    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentFill;
    row.distribution = UIStackViewDistributionFillEqually;
    row.spacing = 8;
    row.backgroundColor = [UIColor clearColor];
    [self addArrangedSubview:row];
    [row.heightAnchor constraintEqualToConstant:kADRowHeight].active = YES;
    self.currentRow = row;
    self.rowsCount += 1;
}

- (void)addItemWithTitle:(NSString *)title detail:(NSString *)detail image:(UIImage *)image handler:(ADActionBarBlock)handler {
    ADActionButton *view = [[ADActionButton alloc] initWithFrame:CGRectZero];
    view.itemEnabled = YES;
    [view setActionBlock:handler];
    [view addTarget:self action:@selector(buttonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [view addTarget:self action:@selector(buttonTouchUpInside:) forControlEvents:UIControlEventTouchUpInside];
    [view addTarget:self action:@selector(touchUpOutside:) forControlEvents:UIControlEventTouchUpOutside];
    [view addTarget:self action:@selector(buttonDragOutside:) forControlEvents:UIControlEventTouchDragOutside];
    [view addTarget:self action:@selector(buttonDragInside:) forControlEvents:UIControlEventTouchDragInside];
        
    // 图标 + 标题 + 副标题竖排成一个整体，垂直居中，别顶死在上边、底下空一大块
    UIStackView *contentStack = [[UIStackView alloc] init];
    contentStack.axis = UILayoutConstraintAxisVertical;
    contentStack.alignment = UIStackViewAlignmentCenter;
    contentStack.spacing = 5;
    // 必须关闭交互：否则命中测试落在 stack 上，UIButton 收不到 touchUpInside，点了没反应
    contentStack.userInteractionEnabled = NO;
    contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    [view addSubview:contentStack];
    [contentStack.centerYAnchor constraintEqualToAnchor:view.centerYAnchor].active = YES;
    [contentStack.centerXAnchor constraintEqualToAnchor:view.centerXAnchor].active = YES;
    [contentStack.leadingAnchor constraintGreaterThanOrEqualToAnchor:view.leadingAnchor constant:2].active = YES;
    [contentStack.trailingAnchor constraintLessThanOrEqualToAnchor:view.trailingAnchor constant:-2].active = YES;

    UIView *iconWrapper = [[UIView alloc] init];
    iconWrapper.userInteractionEnabled = NO;
    iconWrapper.translatesAutoresizingMaskIntoConstraints = NO;
    [iconWrapper.widthAnchor constraintEqualToConstant:30].active = YES;
    [iconWrapper.heightAnchor constraintEqualToConstant:30].active = YES;
    [contentStack addArrangedSubview:iconWrapper];

    view.actionImageView = [[UIImageView alloc] init];
    view.actionImageView.userInteractionEnabled = NO;
    [view.actionImageView setImage:[image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    view.actionImageView.contentMode = UIViewContentModeScaleAspectFit;
    view.actionImageView.translatesAutoresizingMaskIntoConstraints = NO;
    [iconWrapper addSubview:view.actionImageView];
    [view.actionImageView.topAnchor constraintEqualToAnchor:iconWrapper.topAnchor].active = YES;
    [view.actionImageView.bottomAnchor constraintEqualToAnchor:iconWrapper.bottomAnchor].active = YES;
    [view.actionImageView.leadingAnchor constraintEqualToAnchor:iconWrapper.leadingAnchor].active = YES;
    [view.actionImageView.trailingAnchor constraintEqualToAnchor:iconWrapper.trailingAnchor].active = YES;

    view.activityIndicatorView = [ADAppearance.sharedInstance activityIndicatorView];
    view.activityIndicatorView.userInteractionEnabled = NO;
    view.activityIndicatorView.translatesAutoresizingMaskIntoConstraints = NO;
    [view.activityIndicatorView hidesWhenStopped];
    [view.activityIndicatorView stopAnimating];
    // 加载圈居中显示在图标位置，加载时图标淡出但仍在，转完恢复
    [iconWrapper addSubview:view.activityIndicatorView];
    [view.activityIndicatorView.centerXAnchor constraintEqualToAnchor:iconWrapper.centerXAnchor].active = YES;
    [view.activityIndicatorView.centerYAnchor constraintEqualToAnchor:iconWrapper.centerYAnchor].active = YES;

    view.nameLabel = [[UILabel alloc] init];
    view.nameLabel.tag = 2;
    view.nameLabel.userInteractionEnabled = NO;
    view.nameLabel.textAlignment = NSTextAlignmentCenter;
    view.nameLabel.font = [UIFont systemFontOfSize:12.5];
    view.nameLabel.numberOfLines = 1;
    view.nameLabel.adjustsFontSizeToFitWidth = YES;
    view.nameLabel.minimumScaleFactor = 0.75;
    [view.nameLabel setText:title];
    view.nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [contentStack addArrangedSubview:view.nameLabel];

    if (detail && detail.length > 0) {

        view.detailLabel = [[UILabel alloc] init];
        view.detailLabel.tag = 3;
        view.detailLabel.userInteractionEnabled = NO;
        view.detailLabel.textAlignment = NSTextAlignmentCenter;
        view.detailLabel.font = [UIFont systemFontOfSize:10];
        view.detailLabel.adjustsFontSizeToFitWidth = YES;
        view.detailLabel.minimumScaleFactor = 0.8;
        [view.detailLabel setText:detail];
        view.detailLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [contentStack addArrangedSubview:view.detailLabel];
    }

    [self.currentRow addArrangedSubview:view];
    [self.buttons addObject:view];

}

- (void)setItemEnabled:(BOOL)enabled atIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.buttons.count) return;
    ADActionButton *button = self.buttons[index];
    button.itemEnabled = enabled;
    [button setEnabled:enabled];
    button.actionImageView.alpha = enabled ? 1.0 : 0.5;
    button.nameLabel.alpha = enabled ? 1.0 : 0.5;
    button.detailLabel.alpha = enabled ? 1.0 : 0.5;
}

- (void)setTitle:(NSString *)title forItemAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.buttons.count) return;
    ADActionButton *button = self.buttons[index];
    [button.nameLabel setText:title];
}

- (void)setDetail:(NSString *)detail forItemAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.buttons.count) return;
    ADActionButton *button = self.buttons[index];
    [button.detailLabel setText:detail];
}

- (void)showLoadingIndicatorForItemAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.buttons.count) return;
    ADActionButton *button = self.buttons[index];
    // 转圈居中，图标淡出到半透明，避免两者叠在一起看不清
    button.actionImageView.alpha = button.itemEnabled ? 0.25 : 0.15;
    [button.activityIndicatorView startAnimating];
}

- (void)hideLoadingIndicatorForItemAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.buttons.count) return;
    ADActionButton *button = self.buttons[index];
    [button.activityIndicatorView stopAnimating];
    // 恢复时要认按钮当前是否可用，否则置灰的按钮会被这里改回不透明
    button.actionImageView.alpha = button.itemEnabled ? 1.0 : 0.5;
}

- (void)buttonTouchUpInside:(ADActionButton *)button {
    [self setSubviewsOfButton:button highlighted:NO];
    // 连点保护：0.35 秒内的第二次点击直接丢掉
    NSTimeInterval now = [NSDate date].timeIntervalSince1970;
    if (self.lastTapAt > 0 && now - self.lastTapAt < 0.35) return;
    self.lastTapAt = now;
    if (button.actionBlock) {
        [[UISelectionFeedbackGenerator new] selectionChanged];
        button.actionBlock();
    }
}

- (void)buttonTouchDown:(ADActionButton *)button {
    [self setSubviewsOfButton:button highlighted:YES];
}

- (void)touchUpOutside:(ADActionButton *)button {
    [self setSubviewsOfButton:button highlighted:NO];
}

- (void)buttonDragOutside:(id)button {
    [self setSubviewsOfButton:button highlighted:NO];
}

- (void)buttonDragInside:(id)button {
    [self setSubviewsOfButton:button highlighted:YES];
}

- (void)setSubviewsOfButton:(ADActionButton *)button highlighted:(BOOL)highlighted {
    CGFloat normal = button.itemEnabled ? 1.0 : 0.5;
    button.actionImageView.alpha = highlighted ? 0.5 : normal;
    button.nameLabel.alpha = highlighted ? 0.5 : normal;
    button.detailLabel.alpha = highlighted ? 0.5 : normal;
}

@end


@implementation ADActionButton

// 图标和文字都只是展示，命中测试一律交回按钮本身，
// 免得哪天多包一层容器就把 touchUpInside 吞掉，点了没反应
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hitView = [super hitTest:point withEvent:event];
    return hitView ? self : nil;
}

- (void)layoutSubviews {
    [super layoutSubviews];
   
    self.nameLabel.textColor = [ADAppearance.sharedInstance primaryTextColor];
    self.detailLabel.textColor = [ADAppearance.sharedInstance secondaryTextColor];
    self.actionImageView.tintColor = [ADAppearance.sharedInstance actionsBarIconTintColor];
}


@end
