//
//  ADDowngradeViewController.m
//  App Pro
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
@property (nonatomic, assign) BOOL didShowFallbackNotice;
@end

@implementation ADDowngradeViewController

- (instancetype)initWithAppData:(ADAppData *)appData {
    if (self = [super initWithStyle:UITableViewStyleInsetGrouped]) {
        self.appData = appData;
        self.title = @"版本降级";
    }
    return self;
}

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

    [self reload];
}

- (void)dismissSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)reload {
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
        if (versions.count > 0) {
            // 有数据时 errorMessage 里可能是回退提示
            self.noteMessage = errorMessage;
            self.errorMessage = nil;
            if (errorMessage.length && !self.didShowFallbackNotice) {
                self.didShowFallbackNotice = YES;
                UIAlertController *notice = [UIAlertController alertControllerWithTitle:@"已切换接口"
                                                                               message:errorMessage
                                                                        preferredStyle:UIAlertControllerStyleAlert];
                [notice addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
                [self presentViewController:notice animated:YES completion:nil];
            }
        } else {
            self.errorMessage = errorMessage;
        }
        [self.refreshControl endRefreshing];
        [self.tableView reloadData];
    }];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 3;
    if (self.loading) return 1;
    if (self.errorMessage.length) return 1;
    return self.versions.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"应用信息";
    if (self.versions.count) return [NSString stringWithFormat:@"可用版本（%lu）", (unsigned long)self.versions.count];
    return @"可用版本";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section != 1) return nil;
    NSString *source = [[ADStoreClient sharedInstance] sourceDisplayName];
    NSMutableArray *lines = [NSMutableArray array];
    if (self.noteMessage.length) [lines addObject:self.noteMessage];
    [lines addObject:[NSString stringWithFormat:@"当前接口：%@，可在「设置 › App Pro」里切换", source]];
    return [lines componentsJoinedByString:@"\n"];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    cell.textLabel.font = [UIFont systemFontOfSize:15];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.detailTextLabel.numberOfLines = 1;

    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"应用";
            cell.detailTextLabel.text = self.appData.name ?: @"未知";
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"当前版本";
            cell.detailTextLabel.text = self.appData.version ?: @"未知";
        } else {
            cell.textLabel.text = @"标识";
            cell.detailTextLabel.text = self.appData.bundleIdentifier ?: @"未知";
        }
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
    cell.textLabel.text = [NSString stringWithFormat:@"版本 %@", v.version];
    NSMutableArray *meta = [NSMutableArray array];
    if (v.externalID.length) [meta addObject:v.externalID];
    if (v.date.length) [meta addObject:v.date];
    cell.detailTextLabel.text = [meta componentsJoinedByString:@" · "];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;
    if (self.loading || self.errorMessage.length || indexPath.row >= (NSInteger)self.versions.count) return;

    ADStoreVersion *v = self.versions[indexPath.row];
    NSString *message = [NSString stringWithFormat:@"版本：%@\n日期：%@\n外部版本 ID：%@\n\n安装旧版需要 Apple 签名清单，本工具只提供版本信息与复制。", v.version, v.date.length ? v.date : @"未知", v.externalID.length ? v.externalID : @"无"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"版本信息" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"复制外部版本 ID" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        [[UIPasteboard generalPasteboard] setString:v.externalID.length ? v.externalID : (v.version ?: @"")];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"打开 App Store" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        [self.appData openInAppStore];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
