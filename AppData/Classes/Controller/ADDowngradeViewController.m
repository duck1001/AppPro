//
//  ADDowngradeViewController.m
//  App Pro
//
//  历史版本 / 降级面板
//  只做三件事：显示标识符、显示当前版本、列出历史版本。
//  点版本 → 接口下发 .ipa → 下载 → 覆盖安装，不再扫描本地 IPA、不走 App Store 下单。
//

#import "ADDowngradeViewController.h"
#import "ADStoreClient.h"
#import "ADIPAInstaller.h"
#import "ADStoreInstaller.h"
#import "ADHelper.h"

@interface ADDowngradeViewController ()
@property (nonatomic, strong) ADAppData *appData;
@property (nonatomic, strong) NSArray<ADStoreVersion *> *versions;
@property (nonatomic, copy) NSString *errorMessage;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, assign) BOOL installing;
@property (nonatomic, strong) NSIndexPath *installingIndexPath;
@property (nonatomic, assign) double installProgress;
@property (nonatomic, assign) NSInteger copiedRow;
@property (nonatomic, assign) BOOL cancelRequested;

- (void)reloadVersions;
- (void)dismissSelf;
- (void)dismissEntireStack;
- (void)copyInfoAtRow:(NSInteger)row;
- (void)startInstallForVersion:(ADStoreVersion *)version atIndexPath:(NSIndexPath *)indexPath url:(NSURL *)url;
- (void)refreshInstallingRow;
- (UIView *)installingAccessoryView;
- (void)presentAlertWithTitle:(NSString *)title message:(NSString *)message;
- (void)startStoreDowngradeForVersion:(ADStoreVersion *)version;
- (void)beginStoreDowngradeForVersion:(ADStoreVersion *)version trackID:(NSString *)trackID;
- (void)updateBarButtonForInstalling;
- (void)cancelInstallation;
- (void)presentAlertControllerOnTop:(UIAlertController *)alert;
@end

@implementation ADDowngradeViewController

- (instancetype)initWithAppData:(ADAppData *)appData {
    if (self = [super initWithStyle:UITableViewStyleInsetGrouped]) {
        self.appData = appData;
        self.title = @"历史版本";
        self.copiedRow = -1;
    }
    return self;
}

#pragma mark - 生命周期

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = 54;

    [self updateBarButtonForInstalling];

    UIRefreshControl *refresh = [[UIRefreshControl alloc] init];
    [refresh addTarget:self action:@selector(reloadVersions) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = refresh;

    [self reloadVersions];
}

- (void)dismissSelf {
    if (self.installing) return;
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)updateBarButtonForInstalling {
    if (self.installing && self.installingIndexPath) {
        // 下载中：左上角换成取消下载，同时禁止下拉手势收起 sheet
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"取消下载"
                                                                                  style:UIBarButtonItemStylePlain
                                                                                 target:self
                                                                                 action:@selector(cancelInstallation)];
    } else {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                                                               target:self
                                                                                               action:@selector(dismissSelf)];
    }
}

- (void)cancelInstallation {
    if (!self.installing) return;
    self.cancelRequested = YES;
    [[ADIPAInstaller sharedInstance] cancel];
}

// 下载/安装中禁止下拉手势收起 sheet（isModalInPresentation 为只读属性，只能重写 getter）
- (BOOL)isModalInPresentation {
    return self.installing && self.installingIndexPath != nil;
}

/// 降级页 + 主面板一起收：装完回主屏，不停在任何菜单上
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
        [self.refreshControl endRefreshing];
        [self.tableView reloadData];
    }];
}

#pragma mark - 表格

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 2;
    if (self.loading) return 1;
    if (self.errorMessage.length) return 1;
    return self.versions.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"应用" : @"历史版本";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) return @"点按版本直接覆盖安装：接口带安装包就下载安装，否则由 App Store 下载，应用数据保留。";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"InfoCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"InfoCell"];
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            cell.detailTextLabel.font = [UIFont systemFontOfSize:12.5];
            cell.detailTextLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        }
        cell.accessoryType = UITableViewCellAccessoryNone;
        cell.accessoryView = nil;
        cell.textLabel.font = [UIFont systemFontOfSize:15];
        if (indexPath.row == 0) {
            cell.textLabel.text = @"标识符";
            cell.detailTextLabel.text = self.appData.bundleIdentifier ?: @"—";
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        } else {
            cell.textLabel.text = @"当前版本";
            cell.detailTextLabel.text = self.appData.version ?: @"—";
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        }
        if (self.copiedRow == indexPath.row) {
            cell.detailTextLabel.text = @"已复制";
        }
        return cell;
    }

    // 历史版本
    if (self.loading) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"StatusCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"StatusCell"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
            spinner.tag = 9;
            cell.accessoryView = spinner;
        }
        cell.textLabel.text = @"正在获取版本列表…";
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        [(UIActivityIndicatorView *)cell.accessoryView startAnimating];
        return cell;
    }

    if (self.errorMessage.length) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ErrorCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"ErrorCell"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.textLabel.numberOfLines = 0;
            cell.textLabel.font = [UIFont systemFontOfSize:13];
            cell.detailTextLabel.numberOfLines = 0;
            cell.detailTextLabel.font = [UIFont systemFontOfSize:11];
        }
        cell.textLabel.text = self.errorMessage;
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        cell.detailTextLabel.text = @"下拉可重试；文件接口在 设置 › App Pro › 降级接口 里配置。";
        cell.detailTextLabel.textColor = [UIColor tertiaryLabelColor];
        return cell;
    }

    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"VersionCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"VersionCell"];
        cell.textLabel.font = [UIFont systemFontOfSize:15];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:11.5];
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.detailTextLabel.numberOfLines = 1;
    }

    ADStoreVersion *version = self.versions[indexPath.row];
    BOOL isCurrent = [version.version isEqualToString:self.appData.version];
    cell.textLabel.text = isCurrent
        ? [NSString stringWithFormat:@"版本 %@（当前）", version.version]
        : [NSString stringWithFormat:@"版本 %@", version.version];
    cell.textLabel.textColor = isCurrent ? [UIColor systemGreenColor] : [UIColor labelColor];

    NSMutableArray<NSString *> *meta = [NSMutableArray array];
    if (version.externalID.length) [meta addObject:version.externalID];
    if (version.size > 0) [meta addObject:[ADHelper formattedBytes:(unsigned long long)version.size]];
    if (version.date.length) [meta addObject:version.date];
    cell.detailTextLabel.text = meta.count ? [meta componentsJoinedByString:@" · "] : @"点按下载安装";

    BOOL isInstallingRow = self.installing && self.installingIndexPath.row == indexPath.row;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    if (isInstallingRow) {
        cell.accessoryView = [self installingAccessoryView];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        NSString *progressText = self.installProgress < 0
            ? @"下载中…"
            : [NSString stringWithFormat:@"下载中 %d%%", (int)round(MAX(0.0, MIN(1.0, self.installProgress)) * 100)];
        cell.detailTextLabel.text = progressText;
    } else {
        cell.accessoryView = nil;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (UIView *)installingAccessoryView {
    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    [spinner startAnimating];
    return spinner;
}

#pragma mark - 交互

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    if (indexPath.section == 0) {
        [self copyInfoAtRow:indexPath.row];
        return;
    }

    // 防重复点击：正在装的时候整张表都不接受新任务
    if (self.installing) return;
    if (self.loading || self.errorMessage.length) return;
    if (indexPath.row >= (NSInteger)self.versions.count) return;

    ADStoreVersion *version = self.versions[indexPath.row];
    NSString *trackID = [self.appData storeItemID] ?: @"0";
    NSURL *url = [[ADStoreClient sharedInstance] downloadURLForVersion:version
                                                              bundleID:self.appData.bundleIdentifier
                                                               trackID:trackID];
    if (!url) {
        // 接口没下发安装包：走 App Store 自己的覆盖安装（appExtVrsId）
        [self startStoreDowngradeForVersion:version];
        return;
    }

    [self startInstallForVersion:version atIndexPath:indexPath url:url];
}

- (void)copyInfoAtRow:(NSInteger)row {
    NSString *text = row == 0 ? self.appData.bundleIdentifier : self.appData.version;
    if (!text.length) return;
    [[UIPasteboard generalPasteboard] setString:text];
    self.copiedRow = row;
    [self.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:row inSection:0]]
                          withRowAnimation:UITableViewRowAnimationNone];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.copiedRow = -1;
        [self.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:row inSection:0]]
                              withRowAnimation:UITableViewRowAnimationNone];
    });
}

#pragma mark - 下载并安装

- (void)startInstallForVersion:(ADStoreVersion *)version atIndexPath:(NSIndexPath *)indexPath url:(NSURL *)url {
    self.installing = YES;
    self.cancelRequested = NO;
    self.installingIndexPath = indexPath;
    self.installProgress = -1;
    [self updateBarButtonForInstalling];
    [self.tableView reloadData];

    __weak typeof(self) weakSelf = self;
    [[ADIPAInstaller sharedInstance] installIPAFromURL:url
                                              bundleID:self.appData.bundleIdentifier
                                               version:version.version
                                              progress:^(double progress) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.installProgress = progress;
        [self refreshInstallingRow];
    } completion:^(BOOL success, NSString *message) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        BOOL wasCancelled = self.cancelRequested;
        self.installing = NO;
        self.cancelRequested = NO;
        self.installingIndexPath = nil;
        self.installProgress = 0;
        [self updateBarButtonForInstalling];
        [self.tableView reloadData];

        if (wasCancelled) return;

        if (success) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"已开始安装"
                                                                           message:[NSString stringWithFormat:@"版本 %@ 已提交安装，完成后图标会自动刷新。", version.version]
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                [self dismissEntireStack];
            }]];
            [self presentAlertControllerOnTop:alert];
        } else {
            [self presentAlertWithTitle:@"安装失败" message:message.length ? message : @"系统未执行安装"];
        }
    }];
}

- (void)refreshInstallingRow {
    if (!self.installingIndexPath) return;
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:self.installingIndexPath];
    if (!cell) return;
    NSString *progressText = self.installProgress < 0
        ? @"下载中…"
        : [NSString stringWithFormat:@"下载中 %d%%", (int)round(MAX(0.0, MIN(1.0, self.installProgress)) * 100)];
    cell.detailTextLabel.text = progressText;
}

#pragma mark - App Store 覆盖安装（接口没有下发文件时）

- (void)startStoreDowngradeForVersion:(ADStoreVersion *)version {
    if (!version.externalID.length) {
        [self presentAlertWithTitle:@"无法降级" message:@"缺少版本标识，这个版本装不了。"];
        return;
    }
    NSString *trackID = [self.appData storeItemID] ?: @"0";
    if (![trackID isEqualToString:@"0"]) {
        [self beginStoreDowngradeForVersion:version trackID:trackID];
        return;
    }
    unsigned long long cached = [[ADStoreClient sharedInstance] cachedTrackIDForBundleID:self.appData.bundleIdentifier];
    if (cached) {
        [self beginStoreDowngradeForVersion:version trackID:[NSString stringWithFormat:@"%llu", cached]];
        return;
    }

    // 本机没拿到 trackId：先用 iTunes lookup 解析，再走商店覆盖安装
    self.installing = YES;
    self.installingIndexPath = nil;
    [self updateBarButtonForInstalling];
    [self.tableView reloadData];
    __weak typeof(self) weakSelf = self;
    [[ADStoreClient sharedInstance] resolveTrackIDForBundleID:self.appData.bundleIdentifier completion:^(unsigned long long resolved) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.installing = NO;
        [self updateBarButtonForInstalling];
        [self.tableView reloadData];
        if (!resolved) {
            [self presentAlertWithTitle:@"无法降级" message:@"取不到 App Store ID，这个版本装不了。"];
            return;
        }
        [self beginStoreDowngradeForVersion:version trackID:[NSString stringWithFormat:@"%llu", resolved]];
    }];
}

- (void)beginStoreDowngradeForVersion:(ADStoreVersion *)version trackID:(NSString *)trackID {
    if (!version.externalID.length || !trackID.length || [trackID isEqualToString:@"0"]) {
        [self presentAlertWithTitle:@"无法降级" message:@"缺少 App Store ID 或版本标识，这个版本装不了。"];
        return;
    }

    self.installing = YES;
    [self.tableView reloadData];

    // 提交后把面板收掉，别挡着系统密码框
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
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
                                                                           message:(errorMessage.length ? errorMessage : @"商店没有受理该请求")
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
    [self presentAlertControllerOnTop:alert];
}

/// 自己还在窗口里就从自己弹，sheet 被收走就找顶层控制器
- (void)presentAlertControllerOnTop:(UIAlertController *)alert {
    UIViewController *host = (self.view.window && !self.presentedViewController) ? self : [ADHelper topViewController];
    if (!host) return;
    if (host.presentedViewController) return;
    [host presentViewController:alert animated:YES completion:nil];
}

@end
