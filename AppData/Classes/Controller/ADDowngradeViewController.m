//
//  ADDowngradeViewController.m
//  App Pro
//
//  降级面板（仿系统 ActionSheet）：
//  标题三行 = 应用 / 版本 / 标识；历史版本一项一行「版本 x (externalId)」；当前版本号红色。
//  选取后：接口带 download_url → 进度 HUD 下载安装；没带 → App Store 覆盖安装。
//

#import "ADDowngradeViewController.h"
#import "ADStoreClient.h"
#import "ADIPAInstaller.h"
#import "ADStoreInstaller.h"
#import "ADHelper.h"
#import "ADProgressHUD.h"

@interface ADDowngradeViewController ()
@property (nonatomic, strong) ADAppData *appData;
@property (nonatomic, strong) NSArray<ADStoreVersion *> *versions;
@property (nonatomic, copy) NSString *errorMessage;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL installing;
@property (nonatomic, strong) UIAlertController *sheet;
@property (nonatomic, strong) ADProgressHUD *hud;

- (NSString *)headerTitle;
- (UIAlertController *)makeSheetWithMessage:(NSString *)message;
- (void)replaceSheetWith:(UIAlertController *)sheet;
- (void)loadVersions;
- (void)showResultSheet;
- (void)closeOverlay;
- (void)dismissEntireStack;
- (void)handleVersionSelected:(ADStoreVersion *)version;
- (void)startInstallForVersion:(ADStoreVersion *)version url:(NSURL *)url;
- (void)beginIPAInstallForVersion:(ADStoreVersion *)version url:(NSURL *)url;
- (void)startStoreDowngradeForVersion:(ADStoreVersion *)version;
- (void)beginStoreDowngradeForVersion:(ADStoreVersion *)version trackID:(NSString *)trackID;
- (void)presentAlertWithTitle:(NSString *)title message:(NSString *)message closeOnOK:(BOOL)closeOnOK;
@end

@implementation ADDowngradeViewController

- (instancetype)initWithAppData:(ADAppData *)appData {
    if (self = [super initWithNibName:nil bundle:nil]) {
        self.appData = appData;
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

- (void)loadView {
    UIView *view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    view.backgroundColor = [UIColor clearColor];
    self.view = view;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.started) return;
    self.started = YES;
    [self loadVersions];
}

#pragma mark - ActionSheet

- (NSString *)headerTitle {
    NSString *name = self.appData.customIconName.length ? self.appData.customIconName : self.appData.name;
    if (!name.length) name = self.appData.bundleIdentifier;
    return [NSString stringWithFormat:@"应用:%@\n版本:%@\n标识:%@",
            name ?: @"—", self.appData.version ?: @"—", self.appData.bundleIdentifier ?: @"—"];
}

- (UIAlertController *)makeSheetWithMessage:(NSString *)message {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:[self headerTitle]
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.sourceView = self.view;
        sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds),
                                                                    CGRectGetMidY(self.view.bounds), 1, 1);
        sheet.popoverPresentationController.permittedArrowDirections = 0;
    }
    return sheet;
}

- (void)replaceSheetWith:(UIAlertController *)sheet {
    UIAlertController *old = self.sheet;
    self.sheet = nil;
    void (^present)(void) = ^{
        if (!self.view.window) return;
        self.sheet = sheet;
        [self presentViewController:sheet animated:YES completion:nil];
    };
    if (old && old.presentingViewController) {
        [old dismissViewControllerAnimated:NO completion:present];
    } else {
        present();
    }
}

- (void)closeOverlay {
    self.sheet = nil;
    // 等当前 ActionSheet / 弹窗自动收起一拍后再收掉整个覆盖层
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *presenter = self.presentingViewController;
        if (presenter) {
            [presenter dismissViewControllerAnimated:YES completion:nil];
        } else {
            [self dismissViewControllerAnimated:YES completion:nil];
        }
    });
}

/// 降级面板 + 主面板一起收
- (void)dismissEntireStack {
    UIViewController *presenter = self.presentingViewController;
    while (presenter.presentingViewController) {
        presenter = presenter.presentingViewController;
    }
    if (presenter) {
        [presenter dismissViewControllerAnimated:YES completion:nil];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

#pragma mark - 拉取版本

- (void)loadVersions {
    self.errorMessage = nil;

    UIAlertController *loadingSheet = [self makeSheetWithMessage:nil];
    UIAlertAction *loadingAction = [UIAlertAction actionWithTitle:@"正在获取版本列表…" style:UIAlertActionStyleDefault handler:nil];
    loadingAction.enabled = NO;
    [loadingSheet addAction:loadingAction];
    [loadingSheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        [self closeOverlay];
    }]];
    [self replaceSheetWith:loadingSheet];

    NSString *bundleID = self.appData.bundleIdentifier ?: @"";
    NSString *itemID = [self.appData storeItemID] ?: @"0";
    __weak typeof(self) weakSelf = self;
    [[ADStoreClient sharedInstance] fetchVersionsForBundleID:bundleID itemID:itemID completion:^(NSArray<ADStoreVersion *> *versions, NSString *errorMessage) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.versions = versions;
        self.errorMessage = versions.count ? nil : (errorMessage.length ? errorMessage : @"没有拿到历史版本");
        [self showResultSheet];
    }];
}

- (void)showResultSheet {
    if (!self.view.window) return;

    BOOL failed = self.errorMessage.length > 0;
    UIAlertController *sheet = [self makeSheetWithMessage:(failed ? self.errorMessage : nil)];

    if (failed) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"重试" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            self.sheet = nil;
            // 等 ActionSheet 自身收起完再重新弹加载页
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (!self.view.window) return;
                [self loadVersions];
            });
        }]];
    } else {
        for (ADStoreVersion *version in self.versions) {
            NSString *versionText = version.version ?: @"";
            NSString *title = version.externalID.length
                ? [NSString stringWithFormat:@"版本 %@ (%@)", versionText, version.externalID]
                : [NSString stringWithFormat:@"版本 %@", versionText];
            BOOL isCurrent = self.appData.version.length && [versionText isEqualToString:self.appData.version];
            UIAlertAction *action = [UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                [self handleVersionSelected:version];
            }];
            if (isCurrent) {
                // 当前版本：版本号整行红色（UIAlertAction 私有 titleTextColor）
                @try {
                    [action setValue:[UIColor systemRedColor] forKey:@"titleTextColor"];
                } @catch (NSException *exception) {
                    ADLog(@"[AppPro] 当前版本红色标记失败: %@", exception);
                }
            }
            [sheet addAction:action];
        }
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        [self closeOverlay];
    }]];
    [self replaceSheetWith:sheet];
}

#pragma mark - 选择版本

- (void)handleVersionSelected:(ADStoreVersion *)version {
    if (self.installing) return;
    self.sheet = nil;
    NSString *trackID = [self.appData storeItemID] ?: @"0";
    NSURL *url = [[ADStoreClient sharedInstance] downloadURLForVersion:version
                                                              bundleID:self.appData.bundleIdentifier
                                                               trackID:trackID];
    if (url) {
        [self startInstallForVersion:version url:url];
        return;
    }
    [self startStoreDowngradeForVersion:version];
}

- (void)presentAlertWithTitle:(NSString *)title message:(NSString *)message closeOnOK:(BOOL)closeOnOK {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        if (closeOnOK) [self closeOverlay];
    }]];
    UIViewController *host = self.view.window ? self : [ADHelper topViewController];
    if (!host || host.presentedViewController) return;
    [host presentViewController:alert animated:YES completion:nil];
}

#pragma mark - 接口下发 IPA：下载 + 校验 + 安装

- (void)startInstallForVersion:(ADStoreVersion *)version url:(NSURL *)url {
    self.installing = YES;
    __weak typeof(self) weakSelf = self;
    // 等 ActionSheet 收起动画走完再弹进度
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !self.view.window) return;
        self.hud = [[ADProgressHUD alloc] initWithTitle:[NSString stringWithFormat:@"正在下载 %@", version.version ?: @""]];
        [self.hud updateDetail:@"准备中…"];
        [self presentViewController:self.hud animated:YES completion:^{
            [self beginIPAInstallForVersion:version url:url];
        }];
    });
}

- (void)beginIPAInstallForVersion:(ADStoreVersion *)version url:(NSURL *)url {
    __weak typeof(self) weakSelf = self;
    [[ADIPAInstaller sharedInstance] installIPAFromURL:url
                                              bundleID:self.appData.bundleIdentifier
                                               version:version.version
                                              progress:^(double progress) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !self.hud) return;
        if (progress >= 0.95) {
            [self.hud updateProgress:0.97];
            [self.hud updateTitle:[NSString stringWithFormat:@"正在安装 %@", version.version ?: @""]];
            [self.hud updateDetail:@"解包校验中"];
        } else if (progress >= 0) {
            CGFloat fraction = MIN(1.0, progress / 0.9);
            [self.hud updateProgress:fraction];
            [self.hud updateDetail:[NSString stringWithFormat:@"已下载 %d%%", (int)round(fraction * 100.0)]];
        } else {
            [self.hud updateDetail:@"下载中…"];
        }
    } completion:^(BOOL success, NSString *message) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.installing = NO;
        ADProgressHUD *hud = self.hud;
        self.hud = nil;
        void (^afterHUD)(void) = ^{
            if (success) {
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"已开始安装"
                                                                               message:[NSString stringWithFormat:@"版本 %@ 已提交安装，完成后图标会自动刷新。", version.version ?: @""]
                                                                        preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                    [self dismissEntireStack];
                }]];
                UIViewController *host = self.view.window ? self : [ADHelper topViewController];
                if (host && !host.presentedViewController) [host presentViewController:alert animated:YES completion:nil];
            } else {
                [self presentAlertWithTitle:@"安装失败" message:(message.length ? message : @"系统未执行安装") closeOnOK:YES];
            }
        };
        if (hud && hud.presentingViewController) {
            [hud dismissViewControllerAnimated:YES completion:afterHUD];
        } else {
            afterHUD();
        }
    }];
}

#pragma mark - App Store 覆盖安装（接口没有下发文件时）

- (void)startStoreDowngradeForVersion:(ADStoreVersion *)version {
    if (!version.externalID.length) {
        // ActionSheet 正在自动收起，等它走完再弹错误框
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self presentAlertWithTitle:@"无法降级" message:@"缺少版本标识，这个版本装不了。" closeOnOK:YES];
        });
        return;
    }
    self.installing = YES;

    NSString *trackID = [self.appData storeItemID] ?: @"0";
    if ([trackID isEqualToString:@"0"]) {
        unsigned long long cached = [[ADStoreClient sharedInstance] cachedTrackIDForBundleID:self.appData.bundleIdentifier];
        if (cached) trackID = [NSString stringWithFormat:@"%llu", cached];
    }
    if (![trackID isEqualToString:@"0"]) {
        [self beginStoreDowngradeForVersion:version trackID:trackID];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [[ADStoreClient sharedInstance] resolveTrackIDForBundleID:self.appData.bundleIdentifier completion:^(unsigned long long resolved) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (!resolved) {
            self.installing = NO;
            [self presentAlertWithTitle:@"无法降级" message:@"取不到 App Store ID，这个版本装不了。" closeOnOK:YES];
            return;
        }
        [self beginStoreDowngradeForVersion:version trackID:[NSString stringWithFormat:@"%llu", resolved]];
    }];
}

- (void)beginStoreDowngradeForVersion:(ADStoreVersion *)version trackID:(NSString *)trackID {
    // 提交后把面板收掉，别挡着系统密码框
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self dismissEntireStack];
    });

    [ADStoreInstaller watchInstallOfBundleURL:self.appData.bundleURL targetVersion:version.version];
    [ADStoreInstaller installTrackID:trackID
                          externalID:version.externalID
                            bundleID:self.appData.bundleIdentifier
                          completion:^(BOOL success, NSString *errorMessage) {
        if (success) return;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.50 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *host = [ADHelper topViewController];
            if (!host || host.presentedViewController) return;
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"下载失败"
                                                                           message:(errorMessage.length ? errorMessage : @"商店没有受理该请求")
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
            [host presentViewController:alert animated:YES completion:nil];
        });
    }];
}

@end
