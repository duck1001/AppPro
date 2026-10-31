//
//  ADDowngradeViewController.m
//  App Pro
//
//  历史版本 / 降级面板
//  布局按用户给的样式：三行应用信息 + 版本列表 + 底部取消。
//  点版本：接口带了 download_url 就下载安装，没带就走 App Store 自己的覆盖安装（appExtVrsId）。
//

#import "ADDowngradeViewController.h"
#import "ADStoreClient.h"
#import "ADStoreInstaller.h"
#import "ADIPAInstaller.h"
#import "ADHelper.h"

@interface ADDowngradeViewController ()
@property (nonatomic, strong) ADAppData *appData;
@property (nonatomic, strong) NSArray<ADStoreVersion *> *versions;
@property (nonatomic, copy) NSString *errorMessage;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, strong) NSIndexPath *busyIndexPath;
@property (nonatomic, assign) double progress;
@property (nonatomic, strong) UIButton *cancelButton;

- (void)reloadVersions;
- (void)dismissSelf;
- (void)dismissEntireStack;
- (void)startVersionAtIndexPath:(NSIndexPath *)indexPath;
- (void)downloadVersion:(ADStoreVersion *)version atIndexPath:(NSIndexPath *)indexPath url:(NSURL *)url;
- (void)purchaseVersion:(ADStoreVersion *)version;
- (void)refreshBusyRow;
- (void)presentAlertWithTitle:(NSString *)title message:(NSString *)message;
@end

@implementation ADDowngradeViewController

- (instancetype)initWithAppData:(ADAppData *)appData {
    if (self = [super initWithStyle:UITableViewStylePlain]) {
        self.appData = appData;
    }
    return self;
}

#pragma mark - 生命周期

- (void)viewDidLoad {
    [super viewDidLoad];

    // 面板必须是不透明的：半透明会让背后主面板的字透上来
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.backgroundColor = [UIColor systemBackgroundColor];
    self.tableView.rowHeight = 44;
    self.tableView.contentInset = UIEdgeInsetsMake(10, 0, 74, 0);
    self.tableView.scrollIndicatorInsets = UIEdgeInsetsMake(0, 0, 74, 0);

    self.cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.cancelButton setTitle:@"取消" forState:UIControlStateNormal];
    self.cancelButton.titleLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightMedium];
    [self.cancelButton addTarget:self action:@selector(dismissSelf) forControlEvents:UIControlEventTouchUpInside];
    self.cancelButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.cancelButton];
    [NSLayoutConstraint activateConstraints:@[
        [self.cancelButton.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.cancelButton.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-8],
        [self.cancelButton.heightAnchor constraintEqualToConstant:38],
        [self.cancelButton.widthAnchor constraintGreaterThanOrEqualToConstant:140],
    ]];

    [self reloadVersions];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.navigationController.navigationBarHidden = YES;
}

- (void)dismissSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}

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

- (void)reloadVersions {
    [[ADStoreClient sharedInstance] resetSessionState];
    self.loading = YES;
    self.errorMessage = nil;
    [self.tableView reloadData];

    NSString *bundleID = self.appData.bundleIdentifier ?: @"";
    NSString *itemID = [self.appData storeItemID] ?: @"0";
    __weak typeof(self) weakSelf = self;
    [[ADStoreClient sharedInstance] fetchVersionsForBundleID:bundleID itemID:itemID completion:^(NSArray<ADStoreVersion *> *versions, NSString *errorMessage) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.loading = NO;
        self.versions = versions;
        self.errorMessage = versions.count ? nil : (errorMessage.length ? errorMessage : @"没有拿到历史版本");
        [self.tableView reloadData];
    }];
}

#pragma mark - 表格

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 3;
    if (self.loading) return 1;
    if (self.errorMessage.length) return 1;
    return self.versions.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 0 ? 26 : 44;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Cell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"Cell"];
        cell.backgroundColor = [UIColor systemBackgroundColor];
        cell.contentView.backgroundColor = [UIColor systemBackgroundColor];
        cell.textLabel.numberOfLines = 1;
    }
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.accessoryView = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    if (indexPath.section == 0) {
        cell.textLabel.font = [UIFont systemFontOfSize:12.5];
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        cell.indentationLevel = 0;
        if (indexPath.row == 0) {
            cell.textLabel.text = [NSString stringWithFormat:@"应用:%@", self.appData.name ?: @"—"];
        } else if (indexPath.row == 1) {
            cell.textLabel.text = [NSString stringWithFormat:@"版本：%@", self.appData.version ?: @"—"];
        } else {
            cell.textLabel.text = [NSString stringWithFormat:@"标识:%@", self.appData.bundleIdentifier ?: @"—"];
        }
        return cell;
    }

    // 版本列表 / 状态
    if (self.loading) {
        cell.textLabel.text = @"正在获取版本列表…";
        cell.textLabel.font = [UIFont systemFontOfSize:14];
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        return cell;
    }

    if (self.errorMessage.length) {
        cell.textLabel.text = self.errorMessage;
        cell.textLabel.font = [UIFont systemFontOfSize:13];
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        return cell;
    }

    ADStoreVersion *version = self.versions[indexPath.row];
    cell.textLabel.font = [UIFont systemFontOfSize:15];
    cell.textLabel.textColor = [UIColor labelColor];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;

    NSString *external = version.externalID.length ? [NSString stringWithFormat:@"(%@)", version.externalID] : @"";
    cell.textLabel.text = [NSString stringWithFormat:@"版本 %@%@", version.version, external];

    BOOL isBusyRow = self.busy && self.busyIndexPath.row == indexPath.row;
    if (isBusyRow) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        if (self.progress >= 0) {
            cell.textLabel.text = [NSString stringWithFormat:@"%@  下载中 %d%%", cell.textLabel.text, (int)round(MIN(1.0, self.progress) * 100)];
        }
    }
    return cell;
}

#pragma mark - 点击版本

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) return;
    if (self.busy || self.loading || self.errorMessage.length) return;
    if (indexPath.row >= (NSInteger)self.versions.count) return;
    [self startVersionAtIndexPath:indexPath];
}

- (void)startVersionAtIndexPath:(NSIndexPath *)indexPath {
    ADStoreVersion *version = self.versions[indexPath.row];
    NSString *trackID = [self.appData storeItemID] ?: @"0";
    NSURL *url = [[ADStoreClient sharedInstance] downloadURLForVersion:version
                                                              bundleID:self.appData.bundleIdentifier
                                                               trackID:trackID];
    if (url) {
        [self downloadVersion:version atIndexPath:indexPath url:url];
        return;
    }
    [self purchaseVersion:version];
}

#pragma mark - 接口下发安装包

- (void)downloadVersion:(ADStoreVersion *)version atIndexPath:(NSIndexPath *)indexPath url:(NSURL *)url {
    self.busy = YES;
    self.busyIndexPath = indexPath;
    self.progress = -1;
    [self.tableView reloadData];

    __weak typeof(self) weakSelf = self;
    [[ADIPAInstaller sharedInstance] installIPAFromURL:url
                                              bundleID:self.appData.bundleIdentifier
                                               version:version.version
                                              progress:^(double progress) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.progress = progress;
        [self refreshBusyRow];
    } completion:^(BOOL success, NSString *message) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.busy = NO;
        self.busyIndexPath = nil;
        self.progress = 0;
        [self.tableView reloadData];
        if (success) {
            [self dismissEntireStack];
            return;
        }
        [self presentAlertWithTitle:@"安装失败" message:message.length ? message : @"系统拒绝安装"];
    }];
}

- (void)refreshBusyRow {
    if (!self.busyIndexPath) return;
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:self.busyIndexPath];
    if (!cell) return;
    ADStoreVersion *v = self.versions[self.busyIndexPath.row];
    NSString *external = v.externalID.length ? [NSString stringWithFormat:@"(%@)", v.externalID] : @"";
    NSString *text = [NSString stringWithFormat:@"版本 %@%@", v.version, external];
    if (self.progress >= 0) {
        text = [NSString stringWithFormat:@"%@  下载中 %d%%", text, (int)round(MIN(1.0, self.progress) * 100)];
    }
    cell.textLabel.text = text;
}

#pragma mark - App Store 覆盖安装（没有下发文件时）

- (void)purchaseVersion:(ADStoreVersion *)version {
    NSString *trackID = [self.appData storeItemID] ?: @"0";
    if ([trackID isEqualToString:@"0"] || !version.externalID.length) {
        [self presentAlertWithTitle:@"无法降级" message:@"缺少 App Store ID 或版本标识，这个版本装不了。"];
        return;
    }

    self.busy = YES;
    [self.tableView reloadData];

    // 提交后把面板收掉，别挡着系统密码框
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        [self dismissEntireStack];
    });

    [ADStoreInstaller watchInstallOfBundleURL:self.appData.bundleURL targetVersion:version.version];
    [ADStoreInstaller installTrackID:trackID
                          externalID:version.externalID
                            bundleID:self.appData.bundleIdentifier
                          completion:^(BOOL success, NSString *errorMessage) {
        if (success) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIViewController *host = [ADHelper topViewController];
            if (!host) return;
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"下载失败"
                                                                           message:(errorMessage.length ? errorMessage : @"商店拒绝了该请求")
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
            [host presentViewController:alert animated:YES completion:nil];
        });
    }];
}

#pragma mark - 提示

- (void)presentAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
