//
//  ADDowngradeViewController.m
//  App Pro
//
//  版本历史 / 降级面板
//

#import "ADDowngradeViewController.h"
#import "ADStoreClient.h"
#import "ADHelper.h"
#import "ADAppearance.h"

@interface ADDowngradeViewController ()
@property (nonatomic, strong) ADAppData *appData;
@property (nonatomic, strong) NSArray<ADStoreVersion *> *versions;
@property (nonatomic, strong) NSString *errorMessage;
@property (nonatomic, strong) NSString *noteMessage;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, strong) NSArray<NSString *> *localIPAs;
/// 版本号 -> 本地 IPA 路径（bundleID 与本 App 一致才收录）
@property (nonatomic, strong) NSDictionary<NSString *, NSString *> *IPAForVersion;
@end

@implementation ADDowngradeViewController

- (instancetype)initWithAppData:(ADAppData *)appData {
    if (self = [super initWithStyle:UITableViewStyleInsetGrouped]) {
        self.appData = appData;
        self.title = @"版本降级";
    }
    return self;
}

#pragma mark - 本地 IPA

+ (NSArray<NSString *> *)localIPAPaths {
    NSMutableArray *result = [NSMutableArray array];
    NSArray *dirs = @[@"/var/mobile/Documents", @"/var/mobile/Downloads", @"/var/mobile/Media/Downloads"];
    NSFileManager *manager = [NSFileManager defaultManager];
    for (NSString *dir in dirs) {
        for (NSString *file in [manager contentsOfDirectoryAtPath:dir error:nil]) {
            if ([[file pathExtension].lowercaseString isEqualToString:@"ipa"]) {
                [result addObject:[dir stringByAppendingPathComponent:file]];
            }
        }
    }
    return result;
}

- (void)reloadLocalIPAs {
    NSArray<NSString *> *paths = [[self class] localIPAPaths];
    self.localIPAs = paths;

    NSString *targetBundle = self.appData.bundleIdentifier ?: @"";
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSMutableDictionary *map = [NSMutableDictionary dictionary];
        for (NSString *path in paths) {
            NSDictionary *info = [ADHelper infoPlistForIPAAtPath:path];
            NSString *bundle = info[@"CFBundleIdentifier"];
            NSString *version = info[@"CFBundleShortVersionString"] ?: info[@"CFBundleVersion"];
            if ([bundle isKindOfClass:[NSString class]] && [bundle isEqualToString:targetBundle]
                && [version isKindOfClass:[NSString class]]) {
                map[version] = path;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            self.IPAForVersion = map;
            [self.tableView reloadData];
        });
    });
}

- (void)installLocalIPAAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.localIPAs.count) return;
    NSString *path = self.localIPAs[index];

    [ADHelper installIPAAtPath:path completion:^(BOOL success, NSString *errorMessage) {
        if (success) {
            [self presentSimpleAlert:@"已开始安装" message:@"系统正在覆盖安装，数据保留。"];
            return;
        }
        NSString *fileURLString = [NSURL fileURLWithPath:path].absoluteString;
        NSString *encoded = [fileURLString stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
        NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"apple-magnifier://install?url=%@", encoded ?: fileURLString]];
        if (url && [[UIApplication sharedApplication] canOpenURL:url]) {
            [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
            return;
        }
        [self presentSimpleAlert:@"安装失败" message:errorMessage.length ? errorMessage : @"需要 AppSync Unified 或 TrollStore"];
    }];
}

#pragma mark - 原生商店授权

- (void)requestStoreVersion:(ADStoreVersion *)version {
    NSString *itemID = [self.appData storeItemID];
    if (![itemID isKindOfClass:[NSString class]] || !itemID.length || [itemID isEqualToString:@"0"]) {
        [self presentSimpleAlert:@"无法降级" message:@"取不到 App Store ID"];
        return;
    }

    NSString *externalID = version.externalID.length ? version.externalID : @"";
    NSString *bundleID = self.appData.bundleIdentifier ?: @"";

    NSArray<NSString *> *candidates = @[
        // 带 externalVersionId 的购买请求：系统弹原生密码 / 面容，下完后直接装指定版本
        [NSString stringWithFormat:@"itms-apps://buy.itunes.apple.com/WebObjects/MZBuy.woa/wa/buyProduct?id=%@&mt=8&externalVersionId=%@", itemID, externalID],
        [NSString stringWithFormat:@"itms-services://?action=purchaseIntent&bundleId=%@&appAdamId=%@&externalVersionId=%@", bundleID, itemID, externalID],
        [NSString stringWithFormat:@"itms-apps://apps.apple.com/app/id%@?externalVersionId=%@", itemID, externalID],
        [NSString stringWithFormat:@"itms-apps://apps.apple.com/app/id%@", itemID]
    ];

    for (NSString *string in candidates) {
        NSURL *url = [NSURL URLWithString:string];
        if (!url) continue;
        if ([[UIApplication sharedApplication] canOpenURL:url]) {
            [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
            return;
        }
    }
    [self presentSimpleAlert:@"无法降级" message:@"系统不接受 App Store 请求"];
}

#pragma mark - 提示

- (void)presentSimpleAlert:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)promptIPAURLForVersion:(ADStoreVersion *)version {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"安装 %@", version.version]
                                                                   message:@"粘贴该版本的 .ipa 直链，下载后原地覆盖安装，数据保留。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull field) {
        field.placeholder = @"https://…/xxx.ipa";
        NSString *paste = [UIPasteboard generalPasteboard].string;
        if ([paste hasPrefix:@"http"]) field.text = paste;
        field.keyboardType = UIKeyboardTypeURL;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"下载并安装" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSURL *url = [NSURL URLWithString:text];
        if (!url.scheme.length) {
            [self presentSimpleAlert:@"链接无效" message:@"需要一个 http/https 的 .ipa 直链"];
            return;
        }
        [ADHelper downloadAndInstallIPAFromURL:url progress:nil completion:^(BOOL success, NSString *errorMessage) {
            if (!success) {
                [self presentSimpleAlert:@"安装失败" message:errorMessage.length ? errorMessage : @"系统拒绝安装"];
            }
        }];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - 账号提示

- (void)updateAccountBanner {
    NSString *purchase = [self.appData purchaseAccount];
    NSString *current = [ADAppData currentStoreAccount];
    if (!purchase.length || !current.length || [purchase isEqualToString:current]) {
        self.tableView.tableHeaderView = nil;
        return;
    }

    UIView *banner = [[UIView alloc] initWithFrame:CGRectMake(0, 0, UIScreen.mainScreen.bounds.size.width, 64)];
    banner.backgroundColor = [UIColor tertiarySystemGroupedBackgroundColor];

    UILabel *label = [[UILabel alloc] init];
    label.numberOfLines = 2;
    label.font = [UIFont systemFontOfSize:12.5];
    label.textColor = [UIColor secondaryLabelColor];
    label.text = [NSString stringWithFormat:@"该 App 由 %@ 购买，当前账号 %@。切换账号后才能安装旧版，点此打开 App Store。", purchase, current];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [banner addSubview:label];
    [label.leadingAnchor constraintEqualToAnchor:banner.leadingAnchor constant:20].active = YES;
    [label.trailingAnchor constraintEqualToAnchor:banner.trailingAnchor constant:-20].active = YES;
    [label.centerYAnchor constraintEqualToAnchor:banner.centerYAnchor].active = YES;

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openStoreAccount)];
    [banner addGestureRecognizer:tap];
    self.tableView.tableHeaderView = banner;
}

- (void)openStoreAccount {
    NSURL *url = [NSURL URLWithString:@"itms-apps://apps.apple.com/account"];
    if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

#pragma mark - 生命周期

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = 54;

    UIBarButtonItem *closeItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                                               target:self
                                                                               action:@selector(dismissSelf)];
    self.navigationItem.leftBarButtonItem = closeItem;

    UIRefreshControl *refresh = [[UIRefreshControl alloc] init];
    [refresh addTarget:self action:@selector(reload) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = refresh;

    [self reloadLocalIPAs];
    [self updateAccountBanner];
    [self reload];
}

- (void)dismissSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - 拉取版本

- (void)reload {
    [self reloadLocalIPAs];
    self.loading = YES;
    self.errorMessage = nil;
    self.noteMessage = nil;
    [self.tableView reloadData];

    NSString *bundleID = self.appData.bundleIdentifier ?: @"";
    NSString *itemID = [self.appData storeItemID] ?: @"0";
    __weak typeof(self) weakSelf = self;
    [[ADStoreClient sharedInstance] fetchVersionsForBundleID:bundleID itemID:itemID completion:^(NSArray<ADStoreVersion *> *versions, NSString *errorMessage) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.loading = NO;
        self.versions = versions;
        self.errorMessage = versions.count ? nil : errorMessage;
        [self.refreshControl endRefreshing];
        [self.tableView reloadData];
    }];
}

#pragma mark - 表格

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.localIPAs.count ? 2 : 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 1) return self.localIPAs.count;
    if (self.loading) return 1;
    if (self.errorMessage.length) return 1;
    return self.versions.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 1) return @"本地 IPA · 点按直接安装";
    if (self.versions.count) return [NSString stringWithFormat:@"%@ · 共 %lu 个版本", self.appData.name ?: @"", (unsigned long)self.versions.count];
    return self.appData.name ?: @"版本";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) return @"把旧版 .ipa 放进「文件 › 我的 iPhone › Documents」即可在这里直接装。";
    NSString *configured = [[ADStoreClient sharedInstance] sourceDisplayName];
    NSString *used = [[ADStoreClient sharedInstance] lastUsedSourceName];
    if (![used isEqualToString:configured]) {
        return [NSString stringWithFormat:@"接口：%@（%@ 无数据，已回退）", configured, used];
    }
    return [NSString stringWithFormat:@"接口：%@", configured];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    cell.textLabel.font = [UIFont systemFontOfSize:15];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.detailTextLabel.numberOfLines = 1;

    if (indexPath.section == 1) {
        NSString *path = self.localIPAs[indexPath.row];
        cell.textLabel.text = [path lastPathComponent];
        cell.detailTextLabel.text = @"点按覆盖安装";
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        return cell;
    }

    if (self.loading) {
        cell.textLabel.text = @"正在获取版本列表…";
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        [spinner startAnimating];
        cell.accessoryView = spinner;
        return cell;
    }

    if (self.errorMessage.length) {
        cell.textLabel.text = self.errorMessage;
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.font = [UIFont systemFontOfSize:14];
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        return cell;
    }

    ADStoreVersion *v = self.versions[indexPath.row];
    BOOL isCurrent = [v.version isEqualToString:self.appData.version];
    cell.textLabel.text = [NSString stringWithFormat:@"版本 %@%@", v.version, isCurrent ? @"（当前）" : @""];
    cell.textLabel.textColor = isCurrent ? [UIColor systemGreenColor] : [UIColor labelColor];
    NSMutableArray *meta = [NSMutableArray array];
    if (self.IPAForVersion[v.version]) [meta addObject:@"可安装"];
    if (v.externalID.length) [meta addObject:v.externalID];
    if (v.date.length) [meta addObject:v.date];
    cell.detailTextLabel.text = [meta componentsJoinedByString:@" · "];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)tableView contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath point:(CGPoint)point API_AVAILABLE(ios(13.0)) {
    if (indexPath.section != 0 || self.loading || self.errorMessage.length) return nil;
    if (indexPath.row >= (NSInteger)self.versions.count) return nil;
    ADStoreVersion *v = self.versions[indexPath.row];

    return [UIContextMenuConfiguration configurationWithIdentifier:indexPath previewProvider:nil actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> * _Nonnull suggestedActions) {
        UIAction *linkAction = [UIAction actionWithTitle:@"粘贴 IPA 链接安装"
                                                   image:[ADHelper sfSymbol:@"link" pointSize:18]
                                              identifier:nil
                                                 handler:^(__kindof UIAction * _Nonnull action) {
            [self promptIPAURLForVersion:v];
        }];
        UIAction *copyAction = [UIAction actionWithTitle:@"复制版本 ID"
                                                   image:[ADHelper sfSymbol:@"doc.on.doc" pointSize:18]
                                              identifier:nil
                                                 handler:^(__kindof UIAction * _Nonnull action) {
            [[UIPasteboard generalPasteboard] setString:v.externalID.length ? v.externalID : (v.version ?: @"")];
        }];
        return [UIMenu menuWithTitle:[NSString stringWithFormat:@"版本 %@", v.version] children:@[linkAction, copyAction]];
    }];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) {
        [self installLocalIPAAtIndex:indexPath.row];
        return;
    }
    if (self.loading || self.errorMessage.length || indexPath.row >= (NSInteger)self.versions.count) return;

    ADStoreVersion *v = self.versions[indexPath.row];
    NSString *ipaPath = self.IPAForVersion[v.version];
    if (ipaPath.length) {
        [ADHelper installIPAAtPath:ipaPath completion:^(BOOL success, NSString *errorMessage) {
            if (!success) [self presentSimpleAlert:@"安装失败" message:errorMessage.length ? errorMessage : @"系统拒绝安装"];
        }];
        return;
    }

    // 归属校验：账号不匹配提示先切换
    NSString *mismatch = [self.appData accountMismatchMessage];
    if (mismatch.length) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"账号不匹配"
                                                                       message:mismatch
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"打开 App Store 换号" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            NSURL *url = [NSURL URLWithString:@"itms-apps://apps.apple.com/account"];
            if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"仍然继续" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"从链接安装" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            [self promptIPAURLForVersion:v];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }

    // 没有本地 IPA：交给 App Store 用 externalVersionId 拉指定版本
    // 密码 / 面容由系统弹出，我们不碰凭证
    [self requestStoreVersion:v];
}

@end
