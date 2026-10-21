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

    // 就地降级：不跳 App Store、不弹密码，全程在本面板完成
    NSString *ipaPath = self.IPAForVersion[v.version];
    if (ipaPath.length) {
        [self installIPAFileAtPath:ipaPath version:v.version];
        return;
    }

    NSString *directURL = [ADStoreClient downloadURLForVersion:v trackID:[self.appData storeItemID]];
    if (directURL.length) {
        [self installIPAFromURLString:directURL version:v.version];
        return;
    }

    [self presentSimpleAlert:@"暂无安装方式"
                     message:@"该版本没有可用 IPA，请把 .ipa 放进 Documents 或在长按菜单里粘贴直链。"];
}

- (void)installIPAFileAtPath:(NSString *)path version:(NSString *)version {
    UIAlertController *hud = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"正在安装 %@…", version ?: @""] message:nil preferredStyle:UIAlertControllerStyleAlert];
    UIAlertController *holder = hud; // 保持引用
    [self presentViewController:holder animated:YES completion:nil];

    [ADHelper installIPAAtPath:path completion:^(BOOL success, NSString *errorMessage) {
        [holder dismissViewControllerAnimated:YES completion:^{
            if (success) {
                [self presentSimpleAlert:@"降级完成" message:[NSString stringWithFormat:@"已覆盖安装 %@，数据保留。", version ?: @""]];
            } else {
                [self presentSimpleAlert:@"安装失败" message:errorMessage.length ? errorMessage : @"系统拒绝安装"];
            }
        }];
    }];
}

- (void)installIPAFromURLString:(NSString *)string version:(NSString *)version {
    NSURL *url = [NSURL URLWithString:string];
    if (!url || !url.scheme.length) {
        [self presentSimpleAlert:@"无法降级" message:@"下载链接无效"];
        return;
    }
    UIAlertController *hud = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"正在下载 %@…", version ?: @""] message:nil preferredStyle:UIAlertControllerStyleAlert];
    UIAlertController *holder = hud;
    [self presentViewController:holder animated:YES completion:nil];

    [ADHelper downloadAndInstallIPAFromURL:url progress:nil completion:^(BOOL success, NSString *errorMessage) {
        [holder dismissViewControllerAnimated:YES completion:^{
            if (success) {
                [self presentSimpleAlert:@"降级完成" message:[NSString stringWithFormat:@"已覆盖安装 %@，数据保留。", version ?: @""]];
            } else {
                [self presentSimpleAlert:@"安装失败" message:errorMessage.length ? errorMessage : @"下载或安装失败"];
            }
        }];
    }];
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

@end