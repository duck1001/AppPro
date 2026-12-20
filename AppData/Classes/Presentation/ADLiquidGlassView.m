//
//  ADLiquidGlassView.m
//  App Pro
//

#import "ADLiquidGlassView.h"

@interface ADLiquidGlassView ()
@property (nonatomic, strong) CAGradientLayer *topSheenLayer;
@property (nonatomic, strong) CAGradientLayer *bottomShadeLayer;
@property (nonatomic, strong) CAGradientLayer *rimGradientLayer;
@property (nonatomic, strong) CAShapeLayer *rimShapeLayer;
@property (nonatomic, strong) CAGradientLayer *specularLayer;
@property (nonatomic, strong) CAGradientLayer *flowLayer;
@property (nonatomic, strong) CAGradientLayer *innerShadowLayer;
@property (nonatomic, assign) BOOL flowAnimating;
@end

@implementation ADLiquidGlassView

- (instancetype)initWithCornerRadius:(CGFloat)cornerRadius {
    if (self = [super initWithFrame:CGRectZero]) {
        _cornerRadius = cornerRadius;
        _darkStyle = NO;
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.clipsToBounds = YES;
        self.layer.cornerRadius = cornerRadius;
        if (@available(iOS 13.0, *)) self.layer.cornerCurve = kCALayerCornerCurveContinuous;

        [self buildLayers];
    }
    return self;
}

- (void)buildLayers {
    // 1) 顶部高光：模拟光从上方打入玻璃上沿
    self.topSheenLayer = [CAGradientLayer layer];
    self.topSheenLayer.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:0.34].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.10].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
    ];
    self.topSheenLayer.locations = @[@0.0, @0.35, @1.0];
    self.topSheenLayer.startPoint = CGPointMake(0.5, 0.0);
    self.topSheenLayer.endPoint = CGPointMake(0.5, 1.0);
    [self.layer addSublayer:self.topSheenLayer];

    // 2) 底部内阴影：玻璃下沿折光压暗
    self.bottomShadeLayer = [CAGradientLayer layer];
    self.bottomShadeLayer.colors = @[
        (id)[UIColor colorWithWhite:0.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.06].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.20].CGColor,
    ];
    self.bottomShadeLayer.locations = @[@0.0, @0.72, @1.0];
    self.bottomShadeLayer.startPoint = CGPointMake(0.5, 0.0);
    self.bottomShadeLayer.endPoint = CGPointMake(0.5, 1.0);
    [self.layer addSublayer:self.bottomShadeLayer];

    // 3) 斜向镜面反光：左上到右下的淡淡折射线
    self.specularLayer = [CAGradientLayer layer];
    self.specularLayer.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:0.20].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.04].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
    ];
    self.specularLayer.locations = @[@0.0, @0.28, @0.62];
    self.specularLayer.startPoint = CGPointMake(0.0, 0.0);
    self.specularLayer.endPoint = CGPointMake(1.0, 1.0);
    self.specularLayer.opacity = 0.8f;
    [self.layer addSublayer:self.specularLayer];

    // 4) 边缘内阴影：让四周有一圈玻璃厚度感
    self.innerShadowLayer = [CAGradientLayer layer];
    self.innerShadowLayer.type = kCAGradientLayerRadial;
    self.innerShadowLayer.colors = @[
        (id)[UIColor colorWithWhite:0.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.16].CGColor,
    ];
    self.innerShadowLayer.locations = @[@0.0, @0.82, @1.0];
    self.innerShadowLayer.startPoint = CGPointMake(0.5, 0.5);
    self.innerShadowLayer.endPoint = CGPointMake(1.0, 1.0);
    [self.layer addSublayer:self.innerShadowLayer];

    // 5) 流动光泽：一条斜向窄光带缓慢横扫，类似液态金属表面
    self.flowLayer = [CAGradientLayer layer];
    self.flowLayer.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.10].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.22].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.10].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
    ];
    self.flowLayer.locations = @[@0.0, @0.32, @0.5, @0.68, @1.0];
    self.flowLayer.startPoint = CGPointMake(0.0, 0.0);
    self.flowLayer.endPoint = CGPointMake(1.0, 1.0);
    [self.layer addSublayer:self.flowLayer];

    // 6) 高光描边：用渐变给边框做一圈上亮下暗的折射边
    self.rimGradientLayer = [CAGradientLayer layer];
    self.rimGradientLayer.type = kCAGradientLayerConic;
    self.rimGradientLayer.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:0.82].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.16].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.42].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.06].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.82].CGColor,
    ];
    self.rimGradientLayer.locations = @[@0.0, @0.25, @0.5, @0.78, @1.0];
    self.rimGradientLayer.startPoint = CGPointMake(0.5, 0.5);
    self.rimGradientLayer.endPoint = CGPointMake(0.5, 0.0);

    self.rimShapeLayer = [CAShapeLayer layer];
    self.rimShapeLayer.fillColor = [UIColor clearColor].CGColor;
    self.rimShapeLayer.strokeColor = [UIColor whiteColor].CGColor;
    self.rimShapeLayer.lineWidth = 1.2;
    self.rimGradientLayer.mask = self.rimShapeLayer;
    [self.layer addSublayer:self.rimGradientLayer];
}

- (void)setCornerRadius:(CGFloat)cornerRadius {
    if (_cornerRadius == cornerRadius) return;
    _cornerRadius = cornerRadius;
    self.layer.cornerRadius = cornerRadius;
    [self setNeedsLayout];
}

- (void)setDarkStyle:(BOOL)darkStyle {
    if (_darkStyle == darkStyle) return;
    _darkStyle = darkStyle;
    [self applyStyleColors];
}

- (void)applyStyleColors {
    CGFloat rimAlpha = self.isDarkStyle ? 0.95 : 0.85;
    CGFloat topAlpha = self.isDarkStyle ? 0.30 : 0.34;
    self.topSheenLayer.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:topAlpha].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:topAlpha * 0.3].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
    ];
    self.rimGradientLayer.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:rimAlpha].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.16].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.42].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.06].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:rimAlpha].CGColor,
    ];
    self.bottomShadeLayer.colors = @[
        (id)[UIColor colorWithWhite:0.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:self.isDarkStyle ? 0.10 : 0.06].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:self.isDarkStyle ? 0.32 : 0.20].CGColor,
    ];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    if (bounds.size.width < 1 || bounds.size.height < 1) return;

    CGFloat radius = self.cornerRadius;
    self.layer.cornerRadius = radius;
    self.topSheenLayer.frame = bounds;
    self.bottomShadeLayer.frame = bounds;
    self.specularLayer.frame = bounds;
    self.innerShadowLayer.frame = bounds;

    // 光带比视图宽，靠 transform 平移实现扫光
    CGFloat flowWidth = bounds.size.width * 1.6;
    self.flowLayer.frame = CGRectMake(-flowWidth, -bounds.size.height * 0.25, flowWidth, bounds.size.height * 1.5);
    self.flowLayer.cornerRadius = radius;

    self.rimGradientLayer.frame = bounds;
    CGRect rimRect = CGRectInset(bounds, 0.6, 0.6);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:rimRect cornerRadius:MAX(0.0, radius - 0.6)];
    self.rimShapeLayer.frame = bounds;
    self.rimShapeLayer.path = path.CGPath;
    self.rimShapeLayer.lineWidth = 1.2;

    // 边缘高光/阴影统一裁成圆角
    self.layer.masksToBounds = YES;

    // 尺寸落定后再起扫光，否则动画行程会按 0 宽度算
    if (self.window && bounds.size.width > 1) {
        [self.flowLayer removeAnimationForKey:@"ad.liquid.flow"];
        self.flowAnimating = NO;
        [self startFlowAnimation];
    }
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        [self setNeedsLayout];
        [self applyStyleColors];
    } else {
        [self stopFlowAnimation];
    }
}

- (void)startFlowAnimation {
    if (self.flowAnimating) return;
    self.flowAnimating = YES;

    // 关闭「减弱动态效果」时不做扫光，保持静态玻璃质感
    if (UIAccessibilityIsReduceMotionEnabled()) {
        self.flowLayer.hidden = YES;
        return;
    }
    self.flowLayer.hidden = NO;

    CGFloat travel = self.bounds.size.width * 2.6 + self.flowLayer.bounds.size.width;
    CABasicAnimation *move = [CABasicAnimation animationWithKeyPath:@"transform.translation.x"];
    move.fromValue = @(-travel * 0.25);
    move.toValue = @(travel);
    move.duration = 7.5;
    move.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    move.repeatCount = HUGE_VALF;
    move.removedOnCompletion = NO;
    [self.flowLayer addAnimation:move forKey:@"ad.liquid.flow"];
}

- (void)stopFlowAnimation {
    self.flowAnimating = NO;
    [self.flowLayer removeAnimationForKey:@"ad.liquid.flow"];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyStyleColors];
}

@end
