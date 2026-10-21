//
//  ADDataPresentationAnimator.m
//  AppData
//
//  Created by Fouad Raheb on 6/29/20.
//

#import "ADDataPresentationAnimator.h"

@interface ADDataPresentationAnimator ()
@property (nonatomic, assign) ADDataPresentationConfiguration *configuration;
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

    if (self.isPresentation) {
        view.frame = presentedFrame;
        [containerView addSubview:view];
        view.transform = offset;
        view.alpha = self.configuration.fadeAnimation ? self.configuration.fadeAnimationAlpha : 1.0;
    } else {
        view.transform = CGAffineTransformIdentity;
        view.alpha = 1.0;
    }

    // 面板本身是圆角 + 模糊的大图层，动画期间光栅化一次，避免逐帧重绘
    view.layer.shouldRasterize = YES;
    view.layer.rasterizationScale = UIScreen.mainScreen.scale;

    UIViewPropertyAnimator *animator =
        [[UIViewPropertyAnimator alloc] initWithDuration:[self transitionDuration:transitionContext]
                                            dampingRatio:0.88
                                              animations:^{
            view.transform = self.isPresentation ? CGAffineTransformIdentity : offset;
            if (self.configuration.fadeAnimation) {
                view.alpha = self.isPresentation ? 1.0 : self.configuration.fadeAnimationAlpha;
            }
        }];

    [animator addCompletion:^(UIViewAnimatingPosition finalPosition) {
        view.layer.shouldRasterize = NO;
        if (!self.isPresentation) {
            view.transform = CGAffineTransformIdentity;
            view.alpha = 1.0;
        }
        [transitionContext completeTransition:!transitionContext.transitionWasCancelled];
    }];

    [animator startAnimation];
}

@end
