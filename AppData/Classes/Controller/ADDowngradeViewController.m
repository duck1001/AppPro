//
//  ADDowngradeViewController.m
//  App Pro
//
//  版本历史 / 降级面板
//

#import "ADDowngradeViewController.h"
#import "ADStoreClient.h"
#import "ADIPADownloader.h"
#import "ADStoreInstaller.h"
#import "ADStorefront.h"
#import "ADHelper.h"
#import "ADAppearance.h"

@interface ADDowngradeViewController ()
@property (nonatomic, strong) ADAppData *appData;
@property (nonatomic, strong) NSArray<ADStoreVersion *> *versions;
@property (nonatomic, strong) NSString *errorMessage;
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
        if (success) return;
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
    [[ADHelper topViewController] presentViewController:alert animated:YES completion:nil];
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
    [[ADStoreClient sharedInstance] resetSessionState];
    [self reloadLocalIPAs];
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
        self.errorMessage = versions.count ? nil : errorMessage;
        [self.refreshControl endRefreshing];
        [self.tableView reloadData];
        if (!versions.count) [self checkRegionAvailability];
    }];
}

/// 拿不到版本时先分清是「源挂了」还是「这个区的 App Store 根本没有这个 App」
- (void)checkRegionAvailability {
    NSString *itemID = [self.appData storeItemID] ?: @"0";
    __weak typeof(self) weakSelf = self;
    [ADStorefront findCountryCodesForTrackID:itemID completion:^(NSArray<NSString *> *codes) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !codes.count) return;

        NSString *account = [ADStorefront accountCountryCode];
        if ([codes containsObject:account]) return;   // 账号区有货，问题不在地区

        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (NSString *code in codes) {
            [names addObject:[ADStorefront displayNameForCountryCode:code]];
            if (names.count == 4) break;
        }
        NSString *message = [NSString stringWithFormat:
            @"当前账号在%@区，该区 App Store 没有上架这个 App。\n\n"
             "已上架地区：%@。\n\n"
             "切到对应地区的账号后重新进入降级即可。",
            [ADStorefront displayNameForCountryCode:account],
            [names componentsJoinedByString:@"、"]];

        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:@"需要切换账号" message:message
                                             preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"切换账号" style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
            for (NSString *string in @[@"App-Prefs:APPLE_ACCOUNT&path=MEDIA_PURCHASES",
                                       @"App-prefs:AppleID&path=MEDIA_PURCHASES",
                                       @"App-Prefs:root=STORE"]) {
                NSURL *url = [NSURL URLWithString:string];
                if (url && [[UIApplication sharedApplication] canOpenURL:url]) {
                    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
                    return;
                }
            }
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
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

- (void)installIPAFileAtPath:(NSString *)path version:(NSString *)version {
    [ADHelper installIPAAtPath:path completion:^(BOOL success, NSString *errorMessage) {
        if (!success) {
            [self presentSimpleAlert:@"安装失败" message:errorMessage.length ? errorMessage : @"系统拒绝安装"];
        }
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

    // 就地降级：不跳 App Store、不弹密码
    NSString *ipaPath = self.IPAForVersion[v.version];
    if (ipaPath.length) {
        [self installIPAFileAtPath:ipaPath version:v.version];
        return;
    }

    // 2) 商店下单：SKUIItemStateCenter，系统自己下载覆盖安装
    NSLog(@"[AppPro] downgrade stage1 store track=%@ ext=%@", [self.appData storeItemID], v.externalID);
    // 提交后立刻收起面板：后面要么系统弹密码框，要么跳 App Store，都不该被面板挡着
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf dismissSelf];
    });
    [ADStoreInstaller watchInstallOfBundleURL:self.appData.bundleURL targetVersion:v.version];
    [ADStoreInstaller installTrackID:[self.appData storeItemID]
                          externalID:v.externalID
                            bundleID:self.appData.bundleIdentifier
                          completion:^(BOOL success, NSString *errorMessage) {
        if (success) {
            NSLog(@"[AppPro] 商店已受理 %@ (%@)", v.version, v.externalID);
            return;
        }
        NSLog(@"[AppPro] 商店拒绝: %@", errorMessage);
        [self presentStoreFailure:errorMessage ?: @"商店拒绝了该请求"];
    }];
}

/// 失败提示里直接给「免密设置」，这是唯一能永久消掉密码框的开关
- (void)presentStoreFailure:(NSString *)message {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:@"降级失败"
                                            message:message
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"免密设置"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        NSArray<NSString *> *urls = @[
            @"App-Prefs:APPLE_ACCOUNT&path=MEDIA_PURCHASES",
            @"App-prefs:AppleID&path=MEDIA_PURCHASES",
            @"App-Prefs:root=STORE",
        ];
        for (NSString *string in urls) {
            NSURL *url = [NSURL URLWithString:string];
            if (url && [[UIApplication sharedApplication] canOpenURL:url]) {
                [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
                return;
            }
        }
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [[ADHelper topViewController] presentViewController:alert animated:YES completion:nil];
}

- (void)downloadFromSourcesForVersion:(ADStoreVersion *)v {
    NSArray<NSString *> *urls = [ADIPADownloader candidateURLsForVersion:v trackID:[self.appData storeItemID]];
    if (!urls.count) {
        [self presentSimpleAlert:@"降级失败" message:@"商店拒绝下单，且没有可用的 IPA 来源。\n可把对应版本 .ipa 放进 Documents 后重试。"];
        return;
    }

    [ADIPADownloader downloadFirstValidIPAFromURLs:urls completion:^(NSString *validPath, NSString *errorMessage) {
        if (validPath.length) {
            [self installIPAFileAtPath:validPath version:v.version];
        } else {
            [self presentSimpleAlert:@"降级失败" message:@"商店拒绝下单，且各源都没有该版本的 IPA。\n可把对应版本 .ipa 放进 Documents 后重试。"];
        }
    }];
}

@end