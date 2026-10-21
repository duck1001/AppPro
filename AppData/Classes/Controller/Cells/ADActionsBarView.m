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
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, strong) UIImageView *actionImageView;
@property (nonatomic, strong) UIActivityIndicatorView *activityIndicatorView;
@end

@interface ADActionsBarView ()
@property (nonatomic, strong) UIStackView *currentRow;
@property (nonatomic, strong) NSMutableArray<ADActionButton *> *buttons;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, ADActionBarBlock> *longPressHandlers;
@property (nonatomic, assign) NSInteger rowsCount;
@end

static const CGFloat kADRowHeight = 88.0;
static const CGFloat kADRowSpacing = 6.0;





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
        self.longPressHandlers = [NSMutableDictionary dictionary];
        [self addRow];
    }
    return self;
}

- (void)addRow {
    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentFill;
    row.distribution = UIStackViewDistributionFillEqually;
    row.spacing = 15;
    row.backgroundColor = [UIColor clearColor];
    [self addArrangedSubview:row];
    [row.heightAnchor constraintEqualToConstant:kADRowHeight].active = YES;
    self.currentRow = row;
    self.rowsCount += 1;
}

- (void)beginNewRow {
    if (self.currentRow.arrangedSubviews.count == 0) return;
    [self addRow];
}

- (void)addItemWithTitle:(NSString *)title detail:(NSString *)detail image:(UIImage *)image handler:(ADActionBarBlock)handler {
    ADActionButton *view = [[ADActionButton alloc] initWithFrame:CGRectZero];
    [view setActionBlock:handler];
    [view addTarget:self action:@selector(buttonTouchDown:) forControlEvents:UIControlEventTouchDown];
    [view addTarget:self action:@selector(buttonTouchUpInside:) forControlEvents:UIControlEventTouchUpInside];
    [view addTarget:self action:@selector(touchUpOutside:) forControlEvents:UIControlEventTouchUpOutside];
    [view addTarget:self action:@selector(buttonDragOutside:) forControlEvents:UIControlEventTouchDragOutside];
    [view addTarget:self action:@selector(buttonDragInside:) forControlEvents:UIControlEventTouchDragInside];
        
    view.actionImageView = [[UIImageView alloc] init];
    view.actionImageView.userInteractionEnabled = NO;
    [view.actionImageView setImage:[image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    view.actionImageView.contentMode = UIViewContentModeScaleAspectFit;
    view.actionImageView.translatesAutoresizingMaskIntoConstraints = NO;
    [view addSubview:view.actionImageView];
    [view.actionImageView.topAnchor constraintEqualToAnchor:view.topAnchor constant:5].active = YES;
    [view.actionImageView.centerXAnchor constraintEqualToAnchor:view.centerXAnchor].active = YES;
    [view.actionImageView.widthAnchor constraintEqualToAnchor:view.actionImageView.heightAnchor].active = YES;
    [view.actionImageView.heightAnchor constraintEqualToAnchor:view.heightAnchor multiplier:0.34].active = YES;
    
    UIView *activityContainerView = [[UIView alloc] init];
    activityContainerView.userInteractionEnabled = NO;
    activityContainerView.translatesAutoresizingMaskIntoConstraints = NO;
    [view addSubview:activityContainerView];
    [activityContainerView.topAnchor constraintEqualToAnchor:view.actionImageView.topAnchor].active = YES;
    [activityContainerView.leadingAnchor constraintEqualToAnchor:view.actionImageView.leadingAnchor].active = YES;
    [activityContainerView.widthAnchor constraintEqualToAnchor:view.actionImageView.widthAnchor].active = YES;
    [activityContainerView.heightAnchor constraintEqualToAnchor:view.actionImageView.heightAnchor].active = YES;
    
    view.activityIndicatorView = [ADAppearance.sharedInstance activityIndicatorView];
    view.activityIndicatorView.userInteractionEnabled = NO;
    view.activityIndicatorView.translatesAutoresizingMaskIntoConstraints = NO;
    [view.activityIndicatorView hidesWhenStopped];
    [view.activityIndicatorView stopAnimating];
    [activityContainerView addSubview:view.activityIndicatorView];
    [view.activityIndicatorView.centerXAnchor constraintEqualToAnchor:activityContainerView.centerXAnchor].active = YES;
    [view.activityIndicatorView.centerYAnchor constraintEqualToAnchor:activityContainerView.centerYAnchor].active = YES;
    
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
    [view addSubview:view.nameLabel];
    [view.nameLabel.topAnchor constraintEqualToAnchor:view.actionImageView.bottomAnchor constant:2].active = YES;
    [view.nameLabel.leadingAnchor constraintEqualToAnchor:view.leadingAnchor].active = YES;
    [view.nameLabel.trailingAnchor constraintEqualToAnchor:view.trailingAnchor].active = YES;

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
        [view addSubview:view.detailLabel];
        [view.detailLabel.topAnchor constraintEqualToAnchor:view.nameLabel.bottomAnchor constant:1].active = YES;
        [view.detailLabel.leadingAnchor constraintEqualToAnchor:view.leadingAnchor constant:2].active = YES;
        [view.detailLabel.trailingAnchor constraintEqualToAnchor:view.trailingAnchor constant:-2].active = YES;
        [view.detailLabel.bottomAnchor constraintLessThanOrEqualToAnchor:view.bottomAnchor constant:-5].active = YES;
    } else {
        [view.nameLabel.bottomAnchor constraintLessThanOrEqualToAnchor:view.bottomAnchor constant:-6].active = YES;
    }
    
    UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
    longPress.minimumPressDuration = 0.45;
    [view addGestureRecognizer:longPress];

    [self.currentRow addArrangedSubview:view];
    [self.buttons addObject:view];

}

- (void)setItemEnabled:(BOOL)enabled atIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.buttons.count) return;
    ADActionButton *button = self.buttons[index];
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
    [button.actionImageView setHidden:YES];
    [button.activityIndicatorView startAnimating];
}

- (void)hideLoadingIndicatorForItemAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.buttons.count) return;
    ADActionButton *button = self.buttons[index];
    [button.activityIndicatorView stopAnimating];
    [button.actionImageView setHidden:NO];
}

- (void)buttonTouchUpInside:(ADActionButton *)button {
    [self setSubviewsOfButton:button highlighted:NO];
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
    button.actionImageView.alpha = highlighted ? 0.5 : 1.0;
    button.nameLabel.alpha = highlighted ? 0.5 : 1.0;
    button.detailLabel.alpha = highlighted ? 0.5 : 1.0;
}

- (void)setLongPressHandler:(ADActionBarBlock)handler forItemAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.buttons.count) return;
    if (handler) self.longPressHandlers[@(index)] = [handler copy];
    else [self.longPressHandlers removeObjectForKey:@(index)];
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    UIView *view = gesture.view;
    NSInteger index = [(NSArray *)self.buttons indexOfObject:view];
    if (index == NSNotFound) return;
    ADActionBarBlock handler = self.longPressHandlers[@(index)];
    if (!handler) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    handler();
}

@end


@implementation ADActionButton

- (void)layoutSubviews {
    [super layoutSubviews];
   
    self.nameLabel.textColor = [ADAppearance.sharedInstance primaryTextColor];
    self.detailLabel.textColor = [ADAppearance.sharedInstance secondaryTextColor];
    self.actionImageView.tintColor = [ADAppearance.sharedInstance actionsBarIconTintColor];
}


@end
