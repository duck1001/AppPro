//
//  ADDataViewController.m
//  AppData
//
//  Created by Fouad Raheb on 6/29/20.
//

#import "ADDataViewController.h"
#import "ADDataPresentationManager.h"
#import "ADExpandableSectionHeaderView.h"
#import "ADTitleSectionHeaderView.h"
#import "ADMainDataSource.h"
#import "ADMoreDataSource.h"
#import "ADStoreClient.h"
#import <objc/runtime.h>

@interface ADDataViewController ()

@property (nonatomic, strong) ADDataPresentationManager *presentationManager;

/// 面板根视图：原生不透明底色，跟随系统深浅色
@property (nonatomic, strong) UIView *contentView;

@property (nonatomic, strong) UIImageView *iconImageView;
@property (nonatomic, strong) UIButton *nameLabel;
@property (nonatomic, strong) UIButton *nameEditButton;
@property (nonatomic, strong) UIButton *identifierLabel;
@property (nonatomic, strong) UIButton *identifierCopyButton;
@property (nonatomic, strong) UILabel *versionLabel;
/// iTunes 查到的新版本号（比本机新才有值）
@property (nonatomic, copy) NSString *availableUpdateVersion;
@property (nonatomic, strong) UIButton *appStoreButton;

@property (nonatomic, strong) ADMainDataSource *mainDataSource;
@property (nonatomic, strong) ADMoreDataSource *moreDataSource;

@property (nonatomic, assign) BOOL isCopyingIdentifier;
/// 防止切页动画期间再次触发，导致两张表状态错乱
@property (nonatomic, assign) BOOL isSwitchingTableViews;

@property (nonatomic, strong) UIScreenEdgePanGestureRecognizer *screenEdgeGesture;
/// 面板可见期间的通配通知观察者（用来感知上滑进多任务）
@property (nonatomic, strong) id switcherObserver;
/// 正在关闭，防止重复 dismiss
@property (nonatomic, assign) BOOL isDismissing;
/// 关闭动画进行中又进来的 completion，等真正收完一起回调
@property (nonatomic, strong) NSMutableArray *pendingDismissCompletions;

+ (void)presentControllerFromSBIconView:(SBIconView *)iconView
                       bundleIdentifier:(NSString *)expectedBundleID
                         fromContextMenu:(BOOL)contextMenu;
+ (SBIconImageView *)iconImageViewForIconView:(SBIconView *)iconView;
+ (UIViewController *)presentationHostForView:(UIView *)view;
+ (void)presentPanelForIconView:(SBIconView *)iconView
                      imageView:(SBIconImageView *)iconImageView
                       bundleID:(NSString *)bundleID
                    contextMenu:(BOOL)contextMenu
                          retry:(NSInteger)retry;

@end

/// 只在 App 切换器真正开始出现时关面板；旋转、收起、取消类通知一律不理会
static BOOL ADShouldDismissForSwitcherNotification(NSString *name) {
    if (![name isKindOfClass:[NSString class]]) return NO;
    if (![name containsString:@"Switcher"]) return NO;
    for (NSString *blocked in @[@"Rotate", @"Dismiss", @"WillEnd", @"Cancel", @"DidEnd", @"Failed"]) {
        if ([name containsString:blocked]) return NO;
    }
    for (NSString *token in @[@"WillBegin", @"BeginTransition", @"WillPresent", @"DidAppear", @"WillAppear"]) {
        if ([name containsString:token]) return YES;
    }
    return NO;
}

static NSComparisonResult ADCompareVersionStrings(NSString *a, NSString *b) {
    if (!a.length || !b.length) return NSOrderedSame;
    NSCharacterSet *separators = [NSCharacterSet characterSetWithCharactersInString:@".-_ "];
    NSArray<NSString *> *pa = [a componentsSeparatedByCharactersInSet:separators];
    NSArray<NSString *> *pb = [b componentsSeparatedByCharactersInSet:separators];
    NSUInteger count = MAX(pa.count, pb.count);
    for (NSUInteger i = 0; i < count; i++) {
        NSInteger va = i < pa.count ? [pa[i] integerValue] : 0;
        NSInteger vb = i < pb.count ? [pb[i] integerValue] : 0;
        if (va < vb) return NSOrderedAscending;
        if (va > vb) return NSOrderedDescending;
    }
    return NSOrderedSame;
}

@implementation ADDataViewController

- (instancetype)initWithAppData:(ADAppData *)data {
    if (self = [super init]) {
        ADDataPresentationConfiguration *config = [[ADDataPresentationConfiguration alloc] init];
        
        self.presentationManager = [[ADDataPresentationManager alloc] initWithConfiguration:config];
        
        self.transitioningDelegate = self.presentationManager;
        self.modalPresentationStyle = UIModalPresentationCustom;
        
        self.appData = data;

        self.mainDataSource = [[ADMainDataSource alloc] initWithAppData:self.appData dataViewController:self];
        self.moreDataSource = [[ADMoreDataSource alloc] initWithAppData:self.appData dataViewController:self];
        
        [self initializeViews];
        
        [self configureViewWithAppData];
    }
    return self;
}

#pragma mark - Used from Force Touch Menu

+ (void)presentControllerFromSBIconView:(SBIconView *)iconView fromContextMenu:(BOOL)contextMenu {
    [self presentControllerFromSBIconView:iconView bundleIdentifier:nil fromContextMenu:contextMenu];
}

#pragma mark - Used from Swipe Up

+ (void)presentControllerFromSBIconImageView:(SBIconImageView *)iconImageView fromContextMenu:(BOOL)contextMenu {
    // iOS 16 的图标层级多了 Crossfade 这一层，往上一直找，别猜两层
    UIView *view = iconImageView;
    SBIconView *iconView = nil;
    while (view) {
        if ([view respondsToSelector:@selector(icon)] &&
            [self bundleIdentifierForIconView:view].length) {
            iconView = (SBIconView *)view;
            break;
        }
        view = view.superview;
    }
    if (!iconView) {
        [self showAlertWithTitle:@"App Pro"
                         message:@"无法获取应用数据。\n\n错误：找不到图标视图。"];
        return;
    }
    [self presentControllerFromSBIconView:iconView fromContextMenu:contextMenu];
}

#pragma mark - 图标解析

/// 图标对象上的 bundleID：新旧系统字段叫法不同，逐个试
+ (NSString *)bundleIdentifierForIconView:(UIView *)iconView {
    id icon = nil;
    @try { icon = [iconView valueForKey:@"icon"]; } @catch (NSException *e) { }
    if (!icon) return nil;

    for (NSString *key in @[@"applicationBundleID", @"bundleIdentifier"]) {
        id value = nil;
        @try { value = [icon valueForKey:key]; } @catch (NSException *e) { }
        if ([value isKindOfClass:[NSString class]] && [value length]) return value;
    }

    id application = nil;
    @try { application = [icon valueForKey:@"application"]; } @catch (NSException *e) { }
    if ([application respondsToSelector:@selector(bundleIdentifier)]) {
        NSString *value = [application bundleIdentifier];
        if (value.length) return value;
    }
    for (NSString *key in @[@"bundleIdentifier", @"applicationIdentifier"]) {
        id value = nil;
        @try { value = [application valueForKey:key]; } @catch (NSException *e) { }
        if ([value isKindOfClass:[NSString class]] && [value length]) return value;
    }
    return nil;
}

/// 直接按 bundle id 取系统图标，避开图标视图被复用后拿到旧图的问题
+ (UIImage *)iconImageForBundleIdentifier:(NSString *)bundleID {
    if (!bundleID.length) return nil;
    SEL selector = NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:");
    if (![[UIImage class] respondsToSelector:selector]) return nil;
    typedef UIImage *(*ADAppIconFn)(id, SEL, NSString *, NSInteger, CGFloat);
    ADAppIconFn function = (ADAppIconFn)[[UIImage class] methodForSelector:selector];
    if (!function) return nil;
    @try {
        UIImage *image = function([UIImage class], selector, bundleID, 0, [UIScreen mainScreen].scale);
        if ([image isKindOfClass:[UIImage class]]) return image;
    } @catch (NSException *exception) {
        ADLog(@"[AppPro] app icon lookup failed: %@", exception);
    }
    return nil;
}

/// 图标图：contentImage 拿不到就直接渲染图标视图
+ (UIImage *)iconImageForImageView:(UIView *)imageView fallbackView:(UIView *)fallbackView {
    UIImage *image = nil;
    if ([imageView respondsToSelector:@selector(contentsImage)]) {
        image = [(id)imageView contentsImage];
    }
    if (image) return image;

    if (fallbackView.bounds.size.width < 1) return nil;
    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:fallbackView.bounds.size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [fallbackView.layer renderInContext:context.CGContext];
    }];
}

#pragma mark - Internal

/// 统一入口：bundleIdentifier 优先（菜单激活时由系统给出，最准），否则从图标视图解析
+ (void)presentControllerFromSBIconView:(SBIconView *)iconView
                       bundleIdentifier:(NSString *)expectedBundleID
                         fromContextMenu:(BOOL)contextMenu {
    if (!iconView) {
        [self showAlertWithTitle:@"App Pro" message:@"无法获取应用数据。\n\n错误：图标视图为空。"];
        return;
    }

    NSString *bundleID = expectedBundleID.length ? expectedBundleID : [self bundleIdentifierForIconView:iconView];
    if (!bundleID.length) {
        [self showAlertWithTitle:@"App Pro" message:@"无法获取应用数据。\n\n错误：找不到应用的标识符。"];
        return;
    }

    SBIconImageView *imageView = [self iconImageViewForIconView:iconView];
    UIViewController *host = [self presentationHostForView:iconView];
    UIViewController *presented = host.presentedViewController;

    if ([presented isKindOfClass:[ADDataViewController class]]) {
        ADDataViewController *existing = (ADDataViewController *)presented;
        if (existing.appData.bundleIdentifier.length
            && [existing.appData.bundleIdentifier isEqualToString:bundleID]) {
            return;
        }
        // 旧面板收干净再弹新的：直接叠着 present 会被 UIKit 丢掉，留下上一个 App 的面板
        [existing dismissAppDataControllerAnimated:NO completion:^{
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentPanelForIconView:iconView
                                    imageView:imageView
                                     bundleID:bundleID
                                  contextMenu:contextMenu
                                        retry:0];
            });
        }];
        return;
    }

    [self presentPanelForIconView:iconView imageView:imageView bundleID:bundleID contextMenu:contextMenu retry:0];
}

+ (SBIconImageView *)iconImageViewForIconView:(SBIconView *)iconView {
    SBIconImageView *imageView = nil;
    if ([iconView respondsToSelector:@selector(_iconImageView)]) {
        imageView = [iconView _iconImageView];
    } else {
        // class_getInstanceVariable 找不到会返回 NULL，object_getIvar 不保证能吃 NULL
        Ivar iconIvar = class_getInstanceVariable(object_getClass(iconView), [@"_iconImageView" UTF8String]);
        if (iconIvar) imageView = object_getIvar(iconView, iconIvar);
    }
    if (!imageView) {
        for (UIView *subview in iconView.subviews) {
            if ([subview isKindOfClass:NSClassFromString(@"SBIconImageView")]) {
                imageView = (SBIconImageView *)subview;
                break;
            }
        }
    }
    return imageView;
}

+ (BOOL)isAnyApplicationLaunching {
    Class controllerClass = NSClassFromString(@"SBApplicationController");
    id controller = [controllerClass respondsToSelector:@selector(sharedInstance)]
        ? [controllerClass performSelector:@selector(sharedInstance)] : nil;
    SEL allSel = NSSelectorFromString(@"allApplications");
    if (!controller || ![controller respondsToSelector:allSel]) return NO;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    id applications = [controller performSelector:allSel];
#pragma clang diagnostic pop
    if (![applications isKindOfClass:[NSArray class]]) return NO;

    for (id application in (NSArray *)applications) {
        if (![application respondsToSelector:NSSelectorFromString(@"isLaunching")]) continue;
        @try {
            if ([[application valueForKey:@"isLaunching"] boolValue]) return YES;
        } @catch (NSException *exception) {
        }
    }
    return NO;
}

+ (UIViewController *)presentationHostForView:(UIView *)view {
    UIWindow *window = view.window;
    if (!window) window = [UIApplication sharedApplication].keyWindow;
    UIViewController *host = window.rootViewController;
    // 跳过普通弹窗，但在已有面板前停下：面板自己不能当宿主，否则会叠出第二层面板
    while (host.presentedViewController) {
        UIViewController *next = host.presentedViewController;
        if ([next isKindOfClass:[ADDataViewController class]]) break;
        host = next;
    }
    return host;
}

+ (void)presentPanelForIconView:(SBIconView *)iconView
                      imageView:(SBIconImageView *)iconImageView
                       bundleID:(NSString *)bundleID
                    contextMenu:(BOOL)contextMenu
                          retry:(NSInteger)retry {
    UIViewController *rootController = [self presentationHostForView:iconView];
    if (!rootController) return;

    // App 正在启动/退回桌面的过渡里，SpringBoard 会把启动图标贴在所有窗口之上，
    // 这时候弹面板，那个图标就压在面板上、过 1~2 秒才消失。等它结束再弹。
    if (retry < 5 && [self isAnyApplicationLaunching]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self presentPanelForIconView:iconView imageView:iconImageView bundleID:bundleID contextMenu:contextMenu retry:retry + 1];
        });
        return;
    }

    // 还有别的弹层（设置弹窗、正在收起的旧面板）：等一拍再来，最多 3 次
    if (rootController.presentedViewController) {
        if ([rootController.presentedViewController isKindOfClass:[ADDataViewController class]] || retry >= 3) return;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self presentPanelForIconView:iconView imageView:iconImageView bundleID:bundleID contextMenu:contextMenu retry:retry + 1];
        });
        return;
    }

    UIImage *iconImage = [self iconImageForBundleIdentifier:bundleID];
    if (!iconImage) iconImage = [self iconImageForImageView:iconImageView fallbackView:iconView];
    ADAppData *appData = [ADAppData appDataForBundleIdentifier:bundleID iconImage:iconImage];
    if (!appData) return;
    appData.iconView = iconView;

    [[UISelectionFeedbackGenerator new] selectionChanged];

    ADDataViewController *dataViewController = [[ADDataViewController alloc] initWithAppData:appData];
    // 离屏先把 viewDidLoad 和首轮布局跑完，动画里就不会再重排/重建模糊
    [dataViewController.view setNeedsLayout];
    [dataViewController.view layoutIfNeeded];

    if (IS_IPAD) {
        dataViewController.contentView.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
        dataViewController.presentationManager.configuration.fadeAnimationAlpha = 0;
        dataViewController.presentationManager.configuration.fadeAnimation = YES;
        dataViewController.presentationManager.configuration.customFrameHandler = ^CGRect(UIView *containerView) {
            CGSize size = CGSizeMake(containerView.frame.size.width * 0.5, containerView.frame.size.height * 0.5);
            return CGRectMake(containerView.frame.size.width/2 - size.width/2,
                              containerView.frame.size.height/2 - size.height/2,
                              size.width, size.height);
        };
        if (contextMenu) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 0.4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                [rootController presentViewController:dataViewController animated:YES completion:nil];
            });
        } else {
            [rootController presentViewController:dataViewController animated:YES completion:nil];
        }
    } else {
        dataViewController.dockDismissed = [self.class dismissFloatingDockIfNeededWithCompletion:nil];
        [rootController presentViewController:dataViewController animated:YES completion:nil];
    }
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

    // 面板外点击 / 滑动关闭由 dimmingView 处理；面板内的手势全部留给表格与滑页
    self.screenEdgeGesture = [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(screenEdgeSwiped:)];
    if (self.view.semanticContentAttribute == UISemanticContentAttributeForceRightToLeft) {
        self.screenEdgeGesture.edges = UIRectEdgeRight;
    } else {
        self.screenEdgeGesture.edges = UIRectEdgeLeft;
    }
}

/// 面板所在窗口的 trait 最准，VC 自己 trait 拿不到时再退回它
- (UIUserInterfaceStyle)effectiveInterfaceStyle {
    UIUserInterfaceStyle style = UIUserInterfaceStyleUnspecified;
    if (@available(iOS 13.0, *)) {
        style = self.view.window ? self.view.window.traitCollection.userInterfaceStyle : UIUserInterfaceStyleUnspecified;
        if (style == UIUserInterfaceStyleUnspecified) style = self.traitCollection.userInterfaceStyle;
    }
    return style;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [ADAppearance.sharedInstance updateSystemInterfaceStyle:[self effectiveInterfaceStyle]];
    self.contentView.backgroundColor = [ADAppearance.sharedInstance panelBackgroundColor];
}

/// 面板可见期间盯住所有通知：凡是 SpringBoard 的 Switcher 切换（上滑进多任务）就收起面板。
/// 不写死具体通知名，iOS 各版本叫法不同，但都带 Switcher 字样。
- (void)startSwitcherObservation {
    if (self.switcherObserver) return;
    __weak typeof(self) weakSelf = self;
    self.switcherObserver = [[NSNotificationCenter defaultCenter] addObserverForName:nil
                                                                             object:nil
                                                                              queue:[NSOperationQueue mainQueue]
                                                                          usingBlock:^(NSNotification *note) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        NSString *name = note.name;
        if (!ADShouldDismissForSwitcherNotification(name)) return;
        [self dismissAppDataControllerAnimated:YES completion:nil];
    }];
}

- (void)stopSwitcherObservation {
    if (!self.switcherObserver) return;
    [[NSNotificationCenter defaultCenter] removeObserver:self.switcherObserver];
    self.switcherObserver = nil;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self startSwitcherObservation];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self stopSwitcherObservation];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)screenEdgeSwiped:(UIScreenEdgePanGestureRecognizer *)screenGesture {
    [self switchTableViews];
}

- (void)dismiss {
    [self dismissAppDataControllerAnimated:YES completion:nil];
}

- (void)dismissAppDataControllerAnimated:(BOOL)animated completion:(void(^)())completion {
    // 通知和手势可能同时触发，重复 dismiss 会互相打断；
    // 但后进来的 completion 要留着，等这次收完一起回调，否则新面板不会弹
    if (self.isDismissing) {
        if (completion) {
            if (!self.pendingDismissCompletions) self.pendingDismissCompletions = [NSMutableArray array];
            [self.pendingDismissCompletions addObject:[completion copy]];
        }
        return;
    }
    self.isDismissing = YES;
    if (self.dockDismissed) {
        self.dockDismissed = NO;
        [self.class presentFloatingDockIfNeeded];
    }
    NSArray *pending = [self.pendingDismissCompletions copy];
    self.pendingDismissCompletions = nil;
    __weak typeof(self) weakSelf = self;
    [self dismissViewControllerAnimated:animated completion:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf) strongSelf.pendingDismissCompletions = nil;
        if (completion) completion();
        for (void (^block)(void) in pending) block();
    }];
}

/// 当前被隐藏的来源图标（面板开着时该图标保持不可见）
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}

/// 顶部右侧来源徽标：App Store 用模板图标跟随文字色，Sileo / TrollStore 用官方彩色图标
- (void)updateInstallSourceButton {
    ADAppInstallSource source = [self.appData installSource];
    NSString *iconName = [self.appData installSourceIconName];
    UIImage *image = iconName.length ? [ADHelper imageNamed:iconName] : nil;
    if (!image) {
        [self.appStoreButton setImage:nil forState:UIControlStateNormal];
        self.appStoreButton.hidden = YES;
        return;
    }
    if (source == ADAppInstallSourceAppStore) {
        image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        [self.appStoreButton setImage:image forState:UIControlStateNormal];
        [self.appStoreButton setTintColor:[ADAppearance.sharedInstance secondaryTextColor]];
        self.appStoreButton.userInteractionEnabled = YES;
    } else {
        image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
        [self.appStoreButton setImage:image forState:UIControlStateNormal];
        self.appStoreButton.userInteractionEnabled = NO;
    }
    self.appStoreButton.hidden = NO;
    self.appStoreButton.accessibilityLabel = [NSString stringWithFormat:@"安装来源：%@", [self.appData installSourceTitle]];
}

/// 版本行：版本号 — 占用大小，查到新版本时追加蓝色「可更新至 x.y.z」
- (void)updateVersionLabel {
    if (![self.appData isApplication]) {
        self.versionLabel.text = @"—";
        return;
    }
    NSString *base = self.appData.version ?: @"";
    if (self.appData.diskUsage > 0 && self.appData.diskUsageString.length) {
        base = [base stringByAppendingFormat:@"  —  %@", self.appData.diskUsageString];
    }
    NSDictionary *baseAttrs = @{
        NSFontAttributeName: self.versionLabel.font,
        NSForegroundColorAttributeName: [ADAppearance.sharedInstance secondaryTextColor],
    };
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:base attributes:baseAttrs];
    if (self.availableUpdateVersion.length) {
        NSString *suffix = [NSString stringWithFormat:@"  ·  可更新至 %@", self.availableUpdateVersion];
        [text appendAttributedString:[[NSAttributedString alloc] initWithString:suffix attributes:@{
            NSFontAttributeName: self.versionLabel.font,
            NSForegroundColorAttributeName: [UIColor systemBlueColor],
        }]];
    }
    self.versionLabel.attributedText = text;
}

/// App Store 安装的第三方 App 异步查最新版本，查到更新时把版本行染蓝提示
- (void)checkForUpdates {
    if (![self.appData isApplication] || ![self.appData isDowngradeable]) return;
    __weak typeof(self) weakSelf = self;
    NSString *itemID = [self.appData storeItemID] ?: @"0";
    [[ADStoreClient sharedInstance] fetchLatestVersionForBundleID:self.appData.bundleIdentifier
                                                           itemID:itemID
                                                       completion:^(NSString *latestVersion, unsigned long long trackID, NSString *errorMessage) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !latestVersion.length) return;
        if (ADCompareVersionStrings(self.appData.version, latestVersion) == NSOrderedAscending) {
            self.availableUpdateVersion = latestVersion;
            [self updateVersionLabel];
        }
    }];
}

- (void)configureViewWithAppData {
    self.iconImageView.image = self.appData.iconImage;
    [self updateInstallSourceButton];
    
    if ([self.appData isApplication]) {
        NSString *customIconName = self.appData.customIconName;
        [self.nameLabel setTitle:customIconName?:self.appData.name forState:UIControlStateNormal];
        [self.identifierLabel setTitle:self.appData.bundleIdentifier forState:UIControlStateNormal];
        self.availableUpdateVersion = nil;
        [self updateVersionLabel];
        // TrollStore / Sileo 装的 App：staticDiskUsage 是 0，后台扫 bundle 目录补上占用大小
        __weak typeof(self) weakSelf = self;
        [self.appData resolveDiskUsageIfNeededWithCompletion:^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self updateVersionLabel];
        }];
        [self checkForUpdates];
    } else {
        [self.nameLabel setTitle:@"非应用程序" forState:UIControlStateNormal];
        [self.nameLabel setEnabled:NO];
        
        [self.identifierLabel setTitle:@"无标识符" forState:UIControlStateNormal];
        [self.identifierLabel setEnabled:NO];
        
        [self.versionLabel setText:@"—"];
        
        self.identifierCopyButton.hidden = YES;
        self.nameEditButton.hidden = YES;
    }
}

- (void)initializeViews {
    // 原生面板：不透明 systemBackground，深浅色由系统语义色自动切换
    self.contentView = [[UIView alloc] init];
    self.contentView.backgroundColor = [ADAppearance.sharedInstance panelBackgroundColor];
    self.contentView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.contentView.translatesAutoresizingMaskIntoConstraints = NO;
    self.contentView.clipsToBounds = YES;
    // 顶部左右两个角再圆一点
    self.contentView.layer.cornerRadius = 30;
    if (@available(iOS 13.0, *)) self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    self.contentView.layer.maskedCorners = kCALayerMaxXMinYCorner | kCALayerMinXMinYCorner;
    [self.view addSubview:self.contentView];
    [self.contentView.topAnchor constraintEqualToAnchor:self.view.topAnchor].active = YES;
    [self.contentView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor].active = YES;
    [self.contentView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor].active = YES;
    [self.contentView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor].active = YES;

    UIView *containerView = [UIView new];
    containerView.backgroundColor = [UIColor clearColor];
    containerView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:containerView];
    [containerView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor].active = YES;
    [containerView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor].active = YES;
    [containerView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor].active = YES;
    [containerView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor].active = YES;

    [self addSubviewsToContainer:containerView];
}

- (void)addSubviewsToContainer:(UIView *)containerView {
    self.appStoreButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.appStoreButton setImage:[[ADHelper imageNamed:@"AppStoreButton"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
    [self.appStoreButton addTarget:self action:@selector(didTapAppStoreButton:) forControlEvents:UIControlEventTouchUpInside];
    self.appStoreButton.translatesAutoresizingMaskIntoConstraints = NO;
    [containerView addSubview:self.appStoreButton];
    [self.appStoreButton.topAnchor constraintEqualToAnchor:containerView.topAnchor constant:9].active = YES;
    [self.appStoreButton.trailingAnchor constraintEqualToAnchor:containerView.trailingAnchor constant:-9].active = YES;
    [self.appStoreButton setContentEdgeInsets:UIEdgeInsetsMake(6, 6, 6, 6)];
    [self.appStoreButton.heightAnchor constraintEqualToConstant:30].active = YES;
    [self.appStoreButton.widthAnchor constraintEqualToConstant:30].active = YES;
    
    self.iconImageView = [[UIImageView alloc] init];
    [self.iconImageView setTranslatesAutoresizingMaskIntoConstraints:NO];
    [containerView addSubview:self.iconImageView];
    [self.iconImageView.leadingAnchor constraintEqualToAnchor:containerView.leadingAnchor constant:15].active = YES;
    [self.iconImageView.topAnchor constraintEqualToAnchor:containerView.topAnchor constant:15].active = YES;
    [self.iconImageView.widthAnchor constraintEqualToConstant:58].active = YES;
    [self.iconImageView.heightAnchor constraintEqualToConstant:58].active = YES;
    self.nameLabel = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.nameLabel addTarget:self action:@selector(didTapNameButton:) forControlEvents:UIControlEventTouchUpInside];
    self.nameLabel.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.nameLabel.titleLabel.font = [UIFont systemFontOfSize:17];
    
    [self.nameLabel setTitle:@"-" forState:UIControlStateNormal];
    self.nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [containerView addSubview:self.nameLabel];
    [self.nameLabel.topAnchor constraintEqualToAnchor:containerView.topAnchor constant:15].active = YES;
    [self.nameLabel.leadingAnchor constraintEqualToAnchor:self.iconImageView.trailingAnchor constant:11].active = YES;
    [self.nameLabel.heightAnchor constraintEqualToConstant:22].active = YES;
    [self.nameLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.appStoreButton.leadingAnchor constant:- (22 + 11)].active = YES;
    
    UIImage *nameEditImage = nil;
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithWeight:UIImageSymbolWeightBold];
        nameEditImage = [[UIImage systemImageNamed:@"square.and.pencil" withConfiguration:config] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    } else {
        nameEditImage = [[ADHelper imageNamed:@"EditIconButton"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    self.nameEditButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.nameEditButton setImage:nameEditImage forState:UIControlStateNormal];
    [self.nameEditButton addTarget:self action:@selector(didTapNameButton:) forControlEvents:UIControlEventTouchUpInside];
    [self.nameEditButton setTranslatesAutoresizingMaskIntoConstraints:NO];
    [containerView addSubview:self.nameEditButton];
    [self.nameEditButton setContentEdgeInsets:UIEdgeInsetsMake(4.75, 4.75, 4.75, 4.75)];
    [self.nameEditButton.heightAnchor constraintEqualToConstant:22].active = YES;
    [self.nameEditButton.widthAnchor constraintEqualToConstant:22].active = YES;
    [self.nameEditButton.centerYAnchor constraintEqualToAnchor:self.nameLabel.centerYAnchor].active = YES;
    [self.nameEditButton.leadingAnchor constraintEqualToAnchor:self.nameLabel.trailingAnchor constant:2].active = YES;
    
    self.identifierLabel = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.identifierLabel addTarget:self action:@selector(didTapIdentifierButton:) forControlEvents:UIControlEventTouchUpInside];
    self.identifierLabel.titleLabel.font = [UIFont systemFontOfSize:14];
    [self.identifierLabel setTitle:@"-" forState:UIControlStateNormal];
    self.identifierLabel.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.identifierLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [containerView addSubview:self.identifierLabel];
    [self.identifierLabel.topAnchor constraintEqualToAnchor:self.nameLabel.bottomAnchor constant:2].active = YES;
    [self.identifierLabel.leadingAnchor constraintEqualToAnchor:self.iconImageView.trailingAnchor constant:11].active = YES;
    [self.identifierLabel.heightAnchor constraintEqualToConstant:20.16].active = YES;
    [self.identifierLabel.trailingAnchor constraintLessThanOrEqualToAnchor:containerView.trailingAnchor constant:- (22 + 11)].active = YES;

    UIImage *clipboardImage = nil;
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithWeight:UIImageSymbolWeightBold];
        clipboardImage = [[UIImage systemImageNamed:@"doc.on.clipboard" withConfiguration:config] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    } else {
        clipboardImage = [[ADHelper imageNamed:@"ClipboardButton"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    self.identifierCopyButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.identifierCopyButton setImage:clipboardImage forState:UIControlStateNormal];
    [self.identifierCopyButton addTarget:self action:@selector(didTapIdentifierButton:) forControlEvents:UIControlEventTouchUpInside];
    [self.identifierCopyButton setTranslatesAutoresizingMaskIntoConstraints:NO];
    [containerView addSubview:self.identifierCopyButton];
    [self.identifierCopyButton setContentEdgeInsets:UIEdgeInsetsMake(5, 5, 5, 5)];
    [self.identifierCopyButton.heightAnchor constraintEqualToConstant:22].active = YES;
    [self.identifierCopyButton.widthAnchor constraintEqualToConstant:22].active = YES;
    [self.identifierCopyButton.centerYAnchor constraintEqualToAnchor:self.identifierLabel.centerYAnchor].active = YES;
    [self.identifierCopyButton.leadingAnchor constraintEqualToAnchor:self.identifierLabel.trailingAnchor constant:1].active = YES;
    
    self.versionLabel = [[UILabel alloc] init];
    self.versionLabel.font = [UIFont systemFontOfSize:13];
    self.versionLabel.text = @"-";
    self.versionLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [containerView addSubview:self.versionLabel];
    [self.versionLabel.topAnchor constraintEqualToAnchor:self.identifierLabel.bottomAnchor].active = YES;
    [self.versionLabel.leadingAnchor constraintEqualToAnchor:self.iconImageView.trailingAnchor constant:11].active = YES;
    [self.versionLabel.trailingAnchor constraintEqualToAnchor:containerView.trailingAnchor constant:-11].active = YES;
    [self.versionLabel.heightAnchor constraintEqualToConstant:20.16].active = YES;
    
    // Create Table View
    self.tableView = [self createTableViewWithDataSource:self.mainDataSource];
    [self.tableView registerClass:ADTitleSectionHeaderView.class forHeaderFooterViewReuseIdentifier:ADTitleSectionHeaderView.reuseIdentifier];
    [containerView addSubview:self.tableView];
    
    self.moreTableView = [self createTableViewWithDataSource:self.moreDataSource];
    [self.moreTableView registerClass:ADExpandableSectionHeaderView.class forHeaderFooterViewReuseIdentifier:ADExpandableSectionHeaderView.reuseIdentifier];
    [self.moreTableView registerClass:ADTitleSectionHeaderView.class forHeaderFooterViewReuseIdentifier:ADTitleSectionHeaderView.reuseIdentifier];
    self.moreTableView.hidden = YES;
    [containerView addSubview:self.moreTableView];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutTableViews];

    [ADAppearance.sharedInstance updateSystemInterfaceStyle:[self effectiveInterfaceStyle]];
    self.contentView.backgroundColor = [ADAppearance.sharedInstance panelBackgroundColor];

    // Apply text colors
    UIColor *primaryLabelColor = [ADAppearance.sharedInstance primaryTextColor];
    UIColor *secondaryLabelsColor = [ADAppearance.sharedInstance secondaryTextColor];
    // secondaryLabelsColor = [UIColor colorWithRed:0.922 green:0.922 blue:0.961 alpha:0.6];
    // secondaryLabelsColor = [UIColor colorWithRed:0.235294 green:0.235294 blue:0.262745 alpha:0.65]; Light

    [self.nameLabel setTitleColor:primaryLabelColor forState:UIControlStateNormal];
    [self.identifierLabel setTitleColor:secondaryLabelsColor forState:UIControlStateNormal];
    self.versionLabel.textColor = secondaryLabelsColor;
    [self updateVersionLabel];
    [self.identifierCopyButton setTintColor:secondaryLabelsColor];
    [self.nameEditButton setTintColor:secondaryLabelsColor];
    [self.appStoreButton setTintColor:secondaryLabelsColor];
    
    self.tableView.separatorColor = [ADAppearance.sharedInstance tableSeparatorColor];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.moreTableView.separatorColor = [ADAppearance.sharedInstance tableSeparatorColor];
    self.moreTableView.separatorStyle = UITableViewCellSeparatorStyleNone;
}

- (void)traitCollectionDidChange:(UITraitCollection *)collection {
    [super traitCollectionDidChange:collection];
    // 只有外观真的变了才重载，否则正在进行的"清除中…"状态会被重置
    if (!collection || collection.userInterfaceStyle != self.traitCollection.userInterfaceStyle) {
        [ADAppearance.sharedInstance updateSystemInterfaceStyle:[self effectiveInterfaceStyle]];
        self.contentView.backgroundColor = [ADAppearance.sharedInstance panelBackgroundColor];
        [self.view setNeedsLayout];
        [self.tableView reloadData];
        [self.moreTableView reloadData];
    }
}

- (UITableView *)createTableViewWithDataSource:(id)dataSource {
    UITableView *tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleGrouped];
    tableView.showsVerticalScrollIndicator = NO;
    tableView.backgroundColor = [UIColor clearColor];
    tableView.delegate = dataSource;
    tableView.dataSource = dataSource;
    return tableView;
}

- (void)layoutTableViews {
    // 表格顶部从图标下方开始；底部直接压到容器底边（不再按 superview 高度裁一截），
    // 这样"更多信息"内容多时，底部行也能通过表格自身滚动露出来
    CGFloat y = self.iconImageView.frame.origin.y + self.iconImageView.frame.size.height + 15;
    UIView *container = self.tableView.superview;
    CGFloat bottom = container.bounds.size.height;
    if (container.superview) {
        bottom = MIN(bottom, container.superview.bounds.size.height);
    }
    CGRect frame = CGRectMake(0, y, container.bounds.size.width, bottom - y);
    self.tableView.frame = frame;
    self.moreTableView.frame = frame;
    // 两张表自己负责滚动，别再让外层裁切内容
    self.tableView.scrollEnabled = YES;
    self.moreTableView.scrollEnabled = YES;
}

#pragma mark - Actions

- (void)didTapNameButton:(UIButton *)button {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self showCustomIconNameInterface];
}

- (void)didTapIdentifierButton:(UIButton *)button {
    if (!self.isCopyingIdentifier) {
        self.isCopyingIdentifier = YES;
        
        NSString *currentTitle = self.identifierLabel.titleLabel.text;
        [[UIPasteboard generalPasteboard] setString:currentTitle?:@""];
        
        [self.identifierLabel setTitle:@"已复制到剪贴板" forState:UIControlStateNormal];
        
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 0.7 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            [self.identifierLabel setTitle:currentTitle forState:UIControlStateNormal];
            self.isCopyingIdentifier = NO;
        });
    }
}

- (void)didTapAppStoreButton:(UIButton *)button {
    if ([self.appData installSource] != ADAppInstallSourceAppStore) return;
    if (![self.appData hasAppStoreApp]) return;
    if (IS_IPAD) {
        [self dismissAppDataControllerAnimated:YES completion:^{
            [self.appData openInAppStore];
        }];
    } else {
        [self.appData openInAppStore];
    }
}

- (void)showCustomIconNameInterface {
    UIAlertController *alertController = [UIAlertController alertControllerWithTitle:@"重命名" message:@"输入新的应用图标名称" preferredStyle:UIAlertControllerStyleAlert];
    [alertController addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(UIAlertAction * _Nonnull action) {
        if (self.dockDismissed && IS_IPAD) [self.class presentFloatingDockIfNeeded];
    }]];
    [alertController addAction:[UIAlertAction actionWithTitle:@"修改" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        [self.appData setCustomIconName:alertController.textFields.firstObject.text];
        [self.nameLabel setTitle:(self.appData.customIconName ?: self.appData.name) forState:UIControlStateNormal];
        if (self.dockDismissed && IS_IPAD) [self.class presentFloatingDockIfNeeded];
    }]];
    [alertController addAction:[UIAlertAction actionWithTitle:@"恢复默认" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        [self.appData setCustomIconName:nil];
        [self.nameLabel setTitle:self.appData.name forState:UIControlStateNormal];
        if (self.dockDismissed && IS_IPAD) [self.class presentFloatingDockIfNeeded];
    }]];
    [alertController addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.clearButtonMode = UITextFieldViewModeAlways;
        textField.placeholder = @"图标名称";
        textField.text = self.nameLabel.titleLabel.text;
    }];
    if (IS_IPAD) {
        self.dockDismissed = [self.class dismissFloatingDockIfNeededWithCompletion:^{
            [self presentViewController:alertController animated:YES completion:nil];
        }];
    } else {
        [self presentViewController:alertController animated:YES completion:nil];
    }
}

- (void)switchTableViews {
    if (self.isSwitchingTableViews) return;
    self.isSwitchingTableViews = YES;

    __weak typeof(self) weakSelf = self;

    UITableView *activeTableView = self.tableView.hidden ? self.moreTableView : self.tableView;
    UITableView *inactiveTableView = (activeTableView == self.tableView) ? self.moreTableView : self.tableView;
    BOOL toMoreInfo = (activeTableView == self.tableView);

    if (toMoreInfo) {
        [self.view addGestureRecognizer:self.screenEdgeGesture];
    } else {
        [self.view removeGestureRecognizer:self.screenEdgeGesture];
    }

    CGRect base = activeTableView.frame;
    CGFloat offset = base.size.width;

    // 两张表都摆在同一位置，位移全部交给 transform
    activeTableView.frame = base;
    inactiveTableView.frame = base;
    activeTableView.hidden = NO;
    inactiveTableView.hidden = NO;

    activeTableView.transform = CGAffineTransformIdentity;
    activeTableView.alpha = 1.0;
    inactiveTableView.transform = CGAffineTransformMakeTranslation(toMoreInfo ? offset : -offset, 0);
    inactiveTableView.alpha = 0.86;

    // 大图层动画期间光栅化，避免逐帧重绘 + 混合
    CGFloat scale = UIScreen.mainScreen.scale;
    activeTableView.layer.shouldRasterize = YES;
    activeTableView.layer.rasterizationScale = scale;
    inactiveTableView.layer.shouldRasterize = YES;
    inactiveTableView.layer.rasterizationScale = scale;
    self.view.clipsToBounds = YES;

    UIViewPropertyAnimator *animator =
        [[UIViewPropertyAnimator alloc] initWithDuration:0.34
                                            dampingRatio:0.88
                                              animations:^{
            activeTableView.transform = CGAffineTransformMakeTranslation(toMoreInfo ? -offset : offset, 0);
            activeTableView.alpha = 0.86;
            inactiveTableView.transform = CGAffineTransformIdentity;
            inactiveTableView.alpha = 1.0;
        }];

    [animator addCompletion:^(UIViewAnimatingPosition finalPosition) {
        activeTableView.hidden = YES;
        activeTableView.transform = CGAffineTransformIdentity;
        activeTableView.alpha = 1.0;
        inactiveTableView.transform = CGAffineTransformIdentity;
        inactiveTableView.alpha = 1.0;
        activeTableView.layer.shouldRasterize = NO;
        inactiveTableView.layer.shouldRasterize = NO;
        weakSelf.isSwitchingTableViews = NO;
    }];

    [animator startAnimation];
}

#pragma mark - Dock Controller

+ (SBFloatingDockController *)floatingDockController {
    if (NSClassFromString(@"SBIconController") && [NSClassFromString(@"SBIconController") respondsToSelector:@selector(sharedInstance)]) {
        SBIconController *iconController = [NSClassFromString(@"SBIconController") sharedInstance];
        if ([iconController respondsToSelector:@selector(floatingDockController)]) {
            return [iconController floatingDockController];
        }
    }
    return nil;
}

+ (BOOL)dismissFloatingDockIfNeededWithCompletion:(void(^)())completion {
    SBFloatingDockController *dockController = [self floatingDockController];
    if ([dockController respondsToSelector:@selector(_dismissFloatingDockIfPresentedAnimated:completionHandler:)] && [dockController respondsToSelector:@selector(isFloatingDockPresented)]) {
        if ([dockController isFloatingDockPresented]) {
            [dockController _dismissFloatingDockIfPresentedAnimated:YES completionHandler:completion];
            return YES;
        }
    }
    return NO;
}

+ (void)presentFloatingDockIfNeeded {
    SBFloatingDockController *dockController = [self floatingDockController];
    if ([dockController respondsToSelector:@selector(_dismissFloatingDockIfPresentedAnimated:completionHandler:)]
        && [dockController respondsToSelector:@selector(isFloatingDockPresented)]) {
        if (![dockController isFloatingDockPresented]) {
            [dockController _presentFloatingDockIfDismissedAnimated:YES completionHandler:^{ }];
        }
    }
}

#pragma mark - Alert Helpers

+ (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    [self showAlertFromViewController:nil title:title message:message cancelTitle:@"好"];
}

+ (void)showAlertFromViewController:(UIViewController *)viewController title:(NSString *)title message:(NSString *)message cancelTitle:(NSString *)cancelTitle {
    UIAlertController *alertController = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alertController addAction:[UIAlertAction actionWithTitle:cancelTitle style:UIAlertActionStyleCancel handler:nil]];
    UIViewController *baseVC = viewController;
    if (!baseVC) {
        UIApplication *app = [UIApplication sharedApplication];
        if (@available(iOS 13.0, *)) {
            for (UIScene *scene in app.connectedScenes) {
                if (scene.activationState != UISceneActivationStateForegroundActive) continue;
                UIWindowScene *ws = (UIWindowScene *)scene;
                if (![ws isKindOfClass:[UIWindowScene class]]) continue;
                for (UIWindow *w in ws.windows) { if (w.isKeyWindow) { baseVC = w.rootViewController; break; } }
                if (baseVC) break;
            }
        }
        if (!baseVC) baseVC = app.keyWindow.rootViewController;
        // walk to topmost presented VC
        while (baseVC.presentedViewController) baseVC = baseVC.presentedViewController;
    }
    [baseVC presentViewController:alertController animated:YES completion:nil];
}

@end
