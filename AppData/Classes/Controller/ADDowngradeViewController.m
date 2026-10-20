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
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.loading) return 1;
    if (self.errorMessage.length) return 1;
    return self.versions.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (self.versions.count) return [NSString stringWithFormat:@"%@ · 共 %lu 个版本", self.appData.name ?: @"", (unsigned long)self.versions.count];
    return self.appData.name ?: @"版本";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    NSString *source = [[ADStoreClient sharedInstance] sourceDisplayName];
    NSMutableArray *lines = [NSMutableArray array];
    if (self.noteMessage.length) [lines addObject:self.noteMessage];
    [lines addObject:[NSString stringWithFormat:@"接口：%@（长按面板的版本管理按钮可切换）", source]];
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
    if (v.externalID.length) [meta addObject:v.externalID];
    if (v.date.length) [meta addObject:v.date];
    cell.detailTextLabel.text = [meta componentsJoinedByString:@" · "];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.loading || self.errorMessage.length || indexPath.row >= (NSInteger)self.versions.count) return;

    ADStoreVersion *v = self.versions[indexPath.row];
    NSString *message = [NSString stringWithFormat:@"%@ · %@", v.date.length ? v.date : @"未知日期", v.externalID.length ? v.externalID : @"无 ID"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"版本信息" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"复制版本 ID" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        [[UIPasteboard generalPasteboard] setString:v.externalID.length ? v.externalID : (v.version ?: @"")];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"打开 App Store" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        [self.appData openInAppStore];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
