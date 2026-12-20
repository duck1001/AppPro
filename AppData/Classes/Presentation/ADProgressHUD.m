//
//  ADProgressHUD.m
//  App Pro
//

#import "ADProgressHUD.h"
#import <QuartzCore/QuartzCore.h>

@interface ADProgressHUD ()
@property (nonatomic, copy) NSString *hudTitle;
@property (nonatomic, copy) NSString *hudDetail;
@property (nonatomic, strong) CAShapeLayer *trackLayer;
@property (nonatomic, strong) CAShapeLayer *progressLayer;
@property (nonatomic, strong) UILabel *percentLabel;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, assign) CGFloat lastProgress;
@end

@implementation ADProgressHUD

- (instancetype)initWithTitle:(NSString *)title {
    if (self = [super initWithNibName:nil bundle:nil]) {
        _hudTitle = [title copy] ?: @"正在清理缓存";
        _hudDetail = @"准备中…";
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
        self.view.backgroundColor = [UIColor clearColor];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self buildCard];
}

- (void)buildCard {
    const CGFloat cardSide = 136.0;
    const CGFloat ringSide = 60.0;

    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(0, 0, cardSide, cardSide)];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.82];
    card.layer.cornerRadius = 24.0;
    if (@available(iOS 13.0, *)) card.layer.cornerCurve = kCACornerCurveContinuous;
    // 轻微描边，浅色壁纸上也压得住
    card.layer.borderWidth = 0.5;
    card.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.12].CGColor;
    [self.view addSubview:card];

    UIBezierPath *ring = [UIBezierPath bezierPathWithArcCenter:CGPointMake(ringSide / 2, ringSide / 2)
                                                        radius:ringSide / 2 - 2.5
                                                    startAngle:-M_PI_2
                                                      endAngle:M_PI * 1.5
                                                     clockwise:YES];

    UIView *ringContainer = [[UIView alloc] initWithFrame:CGRectMake((cardSide - ringSide) / 2, 18, ringSide, ringSide)];
    ringContainer.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:ringContainer];

    self.trackLayer = [CAShapeLayer layer];
    self.trackLayer.path = ring.CGPath;
    self.trackLayer.fillColor = [UIColor clearColor].CGColor;
    self.trackLayer.strokeColor = [[UIColor whiteColor] colorWithAlphaComponent:0.20].CGColor;
    self.trackLayer.lineWidth = 4.5;
    self.trackLayer.lineCap = kCALineCapRound;
    [ringContainer.layer addSublayer:self.trackLayer];

    self.progressLayer = [CAShapeLayer layer];
    self.progressLayer.path = ring.CGPath;
    self.progressLayer.fillColor = [UIColor clearColor].CGColor;
    self.progressLayer.strokeColor = [UIColor whiteColor].CGColor;
    self.progressLayer.lineWidth = 4.5;
    self.progressLayer.lineCap = kCALineCapRound;
    self.progressLayer.strokeEnd = 0.0;
    [ringContainer.layer addSublayer:self.progressLayer];

    self.percentLabel = [[UILabel alloc] init];
    self.percentLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.percentLabel.text = @"0%";
    self.percentLabel.font = [UIFont monospacedDigitSystemFontOfSize:12.5 weight:UIFontWeightSemibold];
    self.percentLabel.textColor = [UIColor whiteColor];
    self.percentLabel.textAlignment = NSTextAlignmentCenter;
    [ringContainer addSubview:self.percentLabel];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.titleLabel.text = self.hudTitle ?: @"正在清理缓存";
    self.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    self.titleLabel.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.96];
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.numberOfLines = 1;
    self.titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    self.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.titleLabel.minimumScaleFactor = 0.75;
    [card addSubview:self.titleLabel];

    self.detailLabel = [[UILabel alloc] init];
    self.detailLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.detailLabel.text = self.hudDetail;
    self.detailLabel.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightRegular];
    self.detailLabel.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.72];
    self.detailLabel.textAlignment = NSTextAlignmentCenter;
    self.detailLabel.numberOfLines = 1;
    self.detailLabel.adjustsFontSizeToFitWidth = YES;
    self.detailLabel.minimumScaleFactor = 0.7;
    [card addSubview:self.detailLabel];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [card.widthAnchor constraintEqualToConstant:cardSide],
        [card.heightAnchor constraintEqualToConstant:cardSide],

        [ringContainer.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [ringContainer.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [ringContainer.widthAnchor constraintEqualToConstant:ringSide],
        [ringContainer.heightAnchor constraintEqualToConstant:ringSide],

        [self.percentLabel.centerXAnchor constraintEqualToAnchor:ringContainer.centerXAnchor],
        [self.percentLabel.centerYAnchor constraintEqualToAnchor:ringContainer.centerYAnchor],

        [self.titleLabel.topAnchor constraintEqualToAnchor:ringContainer.bottomAnchor constant:9],
        [self.titleLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:8],
        [self.titleLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-8],

        [self.detailLabel.topAnchor constraintEqualToAnchor:self.titleLabel.bottomAnchor constant:2],
        [self.detailLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:8],
        [self.detailLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-8],
    ]];
}

- (void)updateProgress:(CGFloat)progress {
    CGFloat clamped = MAX(0.0, MIN(1.0, progress));
    if (fabs(clamped - self.lastProgress) < 0.001 && self.lastProgress > 0.0 && clamped < 1.0) return;
    self.lastProgress = clamped;

    // 用事务动画平滑推进，避免每来一个回调硬跳一格
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.28];
    [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut]];
    [CATransaction setDisableActions:NO];
    self.progressLayer.strokeEnd = clamped;
    [CATransaction commit];

    self.percentLabel.text = [NSString stringWithFormat:@"%d%%", (int)round(clamped * 100)];
}

- (void)updateTitle:(NSString *)title {
    self.hudTitle = [title copy];
    if (self.isViewLoaded) self.titleLabel.text = self.hudTitle;
}

- (void)updateDetail:(NSString *)detail {
    self.hudDetail = [detail copy];
    if (self.isViewLoaded) self.detailLabel.text = self.hudDetail;
}

- (void)updateText:(NSString *)text {
    [self updateTitle:text];
}

@end
