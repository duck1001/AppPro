//
//  ADProgressHUD.m
//  App Pro
//

#import "ADProgressHUD.h"

@interface ADProgressHUD ()
@property (nonatomic, strong) NSString *hudTitle;
@property (nonatomic, strong) CAShapeLayer *trackLayer;
@property (nonatomic, strong) CAShapeLayer *progressLayer;
@property (nonatomic, strong) UILabel *percentLabel;
@property (nonatomic, strong) UILabel *titleLabel;
@end

@implementation ADProgressHUD

- (instancetype)initWithTitle:(NSString *)title {
    if (self = [super initWithNibName:nil bundle:nil]) {
        _hudTitle = [title copy];
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
        self.view.backgroundColor = [UIColor clearColor];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    CGFloat cardSide = 104.0;
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(0, 0, cardSide, cardSide)];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.78];
    card.layer.cornerRadius = 20.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    [self.view addSubview:card];

    CGFloat ringSide = 48.0;
    UIBezierPath *ring = [UIBezierPath bezierPathWithArcCenter:CGPointMake(ringSide / 2, ringSide / 2)
                                                        radius:ringSide / 2 - 3
                                                    startAngle:-M_PI_2
                                                      endAngle:M_PI * 1.5
                                                     clockwise:YES];

    UIView *ringContainer = [[UIView alloc] initWithFrame:CGRectMake((cardSide - ringSide) / 2, 26, ringSide, ringSide)];
    ringContainer.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:ringContainer];

    self.trackLayer = [CAShapeLayer layer];
    self.trackLayer.path = ring.CGPath;
    self.trackLayer.fillColor = [UIColor clearColor].CGColor;
    self.trackLayer.strokeColor = [[UIColor whiteColor] colorWithAlphaComponent:0.22].CGColor;
    self.trackLayer.lineWidth = 3.5;
    self.trackLayer.lineCap = kCALineCapRound;
    [ringContainer.layer addSublayer:self.trackLayer];

    self.progressLayer = [CAShapeLayer layer];
    self.progressLayer.path = ring.CGPath;
    self.progressLayer.fillColor = [UIColor clearColor].CGColor;
    self.progressLayer.strokeColor = [UIColor whiteColor].CGColor;
    self.progressLayer.lineWidth = 3.5;
    self.progressLayer.lineCap = kCALineCapRound;
    self.progressLayer.strokeEnd = 0.0;
    [ringContainer.layer addSublayer:self.progressLayer];

    self.percentLabel = [[UILabel alloc] init];
    self.percentLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.percentLabel.text = @"0%";
    self.percentLabel.font = [UIFont monospacedDigitSystemFontOfSize:10.5 weight:UIFontWeightSemibold];
    self.percentLabel.textColor = [UIColor whiteColor];
    self.percentLabel.textAlignment = NSTextAlignmentCenter;
    [ringContainer addSubview:self.percentLabel];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.titleLabel.text = self.hudTitle ?: @"正在清理";
    self.titleLabel.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
    self.titleLabel.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.9];
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.numberOfLines = 1;
    self.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.titleLabel.minimumScaleFactor = 0.8;
    [card addSubview:self.titleLabel];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [card.widthAnchor constraintEqualToConstant:cardSide],
        [card.heightAnchor constraintEqualToConstant:cardSide],

        [ringContainer.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [ringContainer.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [ringContainer.widthAnchor constraintEqualToConstant:ringSide],
        [ringContainer.heightAnchor constraintEqualToConstant:ringSide],

        [self.percentLabel.centerXAnchor constraintEqualToAnchor:ringContainer.centerXAnchor],
        [self.percentLabel.centerYAnchor constraintEqualToAnchor:ringContainer.centerYAnchor],

        [self.titleLabel.topAnchor constraintEqualToAnchor:ringContainer.bottomAnchor constant:7],
        [self.titleLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:6],
        [self.titleLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-6],
    ]];
}

- (void)updateProgress:(CGFloat)progress {
    CGFloat clamped = MAX(0.0, MIN(1.0, progress));
    self.progressLayer.strokeEnd = clamped;
    self.percentLabel.text = [NSString stringWithFormat:@"%d%%", (int)round(clamped * 100)];
}

- (void)updateText:(NSString *)text {
    self.titleLabel.text = text;
}

@end
