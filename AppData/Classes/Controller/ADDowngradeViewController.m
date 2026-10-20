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
@property (nonatomic, assign) BOOL loading;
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
    self.tableView.rowHeight = 52;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;

    UIBarButtonItem *closeItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                                               target:self
                                                                               action:@selector(dismissSelf)];
    self.navigationItem.leftBarButtonItem = closeItem;

    UIBarButtonItem *sourceItem = [[UIBarButtonItem alloc] initWithTitle:[self sourceTitle]
                                                                   style:UIBarButtonItemStylePlain
                                                                  target:self
                                                                  action:@selector(switchSource)];
    self.navigationItem.rightBarButtonItem = sourceItem;

    UIRefreshControl *refresh = [[UIRefreshControl alloc] init];
    [refresh addTarget:self action:@selector(reload) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = refresh;

    [self reload];
}

- (NSString *)sourceTitle {
    return [NSString stringWithFormat:@"接口：%@", [[ADStoreClient sharedInstance] sourceDisplayName]];
}

- (void)dismissSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)switchSource {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"选择接口"
                                                                   message:@"不同接口的版本库覆盖范围不同"
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray<NSString *> *names = [[ADStoreClient sharedInstance] sourceDisplayNames];
    NSInteger current = [ADStoreClient sharedInstance].source;
    for (NSInteger i = 0; i < (NSInteger)names.count; i++) {
        NSString *title = i == current ? [names[i] stringByAppendingString:@" ✓"] : names[i];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            [[ADStoreClient sharedInstance] selectSourceAtIndex:i];
            self.navigationItem.rightBarButtonItem.title = [self sourceTitle];
            [self reload];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)reload {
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
        self.errorMessage = errorMessage;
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

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    cell.textLabel.font = [UIFont systemFontOfSize:15];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];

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
        cell.textLabel.numberOfLines = 1;
        cell.detailTextLabel.numberOfLines = 1;
        return cell;
    }

    if (self.loading) {
        cell.textLabel.text = @"正在查询版本…";
        UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        [spinner startAnimating];
        cell.accessoryView = spinner;
        return cell;
    }
    if (self.errorMessage.length) {
        cell.textLabel.text = self.errorMessage;
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        cell.textLabel.font = [UIFont systemFontOfSize:14];
        return cell;
    }

    ADStoreVersion *v = self.versions[indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"版本 %@ (%@)", v.version, v.externalID.length ? v.externalID : @"-"];
    cell.detailTextLabel.text = v.date.length ? [NSString stringWithFormat:@"发布于 %@", v.date] : nil;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;
    if (self.loading || self.errorMessage.length || indexPath.row >= (NSInteger)self.versions.count) return;

    ADStoreVersion *v = self.versions[indexPath.row];
    NSString *message = [NSString stringWithFormat:@"版本：%@\n日期：%@\n外部版本 ID：%@", v.version, v.date.length ? v.date : @"未知", v.externalID.length ? v.externalID : @"无"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"版本信息" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"复制外部版本 ID" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        [[UIPasteboard generalPasteboard] setString:v.externalID ?: v.version ?: @""];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"打开 App Store" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        [self.appData openInAppStore];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
