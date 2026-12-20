//
//  ADDataPresentationAnimator.m
//  AppData
//
//  Created by Fouad Raheb on 6/29/20.
//

#import "ADDataPresentationAnimator.h"

@interface ADDataPresentationAnimator ()
@property (nonatomic, strong) ADDataPresentationConfiguration *configuration;
@property (nonatomic, assign) BOOL isPresentation;
@end

@implementation ADDataPresentationAnimator

- (instancetype)initWithConfiguration:(ADDataPresentationConfiguration *)configuration isPresentation:(BOOL)presentation {
    if (self = [super init]) {
        self.configuration = configuration;
        self.isPresentation = presentation;
    }
    return self;
}

- (NSTimeInterval)transitionDuration:(nullable id<UIViewControllerContextTransitioning>)transitionContext {
    return self.configuration.animationDuration;
}

- (void)animateTransition:(nonnull id<UIViewControllerContextTransitioning>)transitionContext {
    UITransitionContextViewControllerKey key = self.isPresentation ? UITransitionContextToViewControllerKey : UITransitionContextFromViewControllerKey;
    UIViewController *controller = [transitionContext viewControllerForKey:key];
    if (!controller) {
        [transitionContext completeTransition:NO];
        return;
    }

    UIView *view = controller.view;
    UIView *containerView = transitionContext.containerView;

    CGRect presentedFrame = [transitionContext finalFrameForViewController:controller];
    if (CGRectIsEmpty(presentedFrame)) presentedFrame = view.frame;

    CGRect dismissedFrame = presentedFrame;
    if (!CGRectEqualToRect(self.configuration.sourceRect, CGRectZero)) {
        dismissedFrame = self.configuration.sourceRect;
    } else {
        switch (self.configuration.direction) {
            case ADDataPresentationDirectionTop:
                dismissedFrame.origin.y = -presentedFrame.size.height;
                break;
            case ADDataPresentationDirectionBottom:
                dismissedFrame.origin.y = containerView.frame.size.height;
                break;
            case ADDataPresentationDirectionLeft:
                dismissedFrame.origin.x = -presentedFrame.size.width;
                break;
            case ADDataPresentationDirectionRight:
                dismissedFrame.origin.x = containerView.frame.size.width;
                break;
            default:
                break;
        }
    }

    // 只动 transform：frame 动画每帧都要重排整块表格，transform 交给合成器，稳得多
    CGAffineTransform offset = CGAffineTransformMakeTranslation(dismissedFrame.origin.x - presentedFrame.origin.x,
                                                               dismissedFrame.origin.y - presentedFrame.origin.y);
    // 液态玻璃入场：平移 + 轻微缩放下沉，像一片玻璃被托起来
    CGAffineTransform hiddenTransform = CGAffineTransformScale(offset, 0.97, 0.97);

    // 初始状态用无隐式动画的方式落位，避免核心动画给模糊层补一帧过渡
    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    if (self.isPresentation) {
        view.frame = presentedFrame;
        [containerView addSubview:view];
        view.transform = hiddenTransform;
        view.alpha = self.configuration.fadeAnimation ? self.configuration.fadeAnimationAlpha : 1.0;
    } else {
        view.transform = CGAffineTransformIdentity;
        view.alpha = 1.0;
    }

    // 注意：面板里是 UIVisualEffectView，不能光栅化 —— 一旦 rasterize，
    // backdrop 会被烘成一张不含模糊内容的位图，动画期间就会闪一下透明。

    [CATransaction commit];

    UIViewPropertyAnimator *animator =
        [[UIViewPropertyAnimator alloc] initWithDuration:[self transitionDuration:transitionContext]
                                            dampingRatio:0.88
                                              animations:^{
            view.transform = self.isPresentation ? CGAffineTransformIdentity : hiddenTransform;
            if (self.configuration.fadeAnimation) {
                view.alpha = self.isPresentation ? 1.0 : self.configuration.fadeAnimationAlpha;
            }
        }];

    [animator addCompletion:^(UIViewAnimatingPosition finalPosition) {
        if (!self.isPresentation) {
            view.transform = CGAffineTransformIdentity;
            view.alpha = 1.0;
        }
        [transitionContext completeTransition:!transitionContext.transitionWasCancelled];
    }];

    [animator startAnimation];
}

@end
