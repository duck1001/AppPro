//
//  ADStoreSettingsViewController.m
//  App Pro
//
//  接口与卸载：一个页面集中显示、点行切换，不进二级列表
//

#import <UIKit/UIKit.h>
#import "ADSettings.h"

#ifndef kStoreSource
#define kStoreSource @"ADStoreSource"
#endif
#ifndef kUninstallKeepData
#define kUninstallKeepData @"ADUninstallKeepData"
#endif

@interface ADStoreSettingsViewController : UITableViewController
@end

@implementation ADStoreSettingsViewController

- (instancetype)init {
    if (self = [super initWithStyle:UITableViewStyleInsetGrouped]) {
        self.title = @"接口与卸载";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = 52;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                                           target:self
                                                                                           action:@selector(dismissSelf)];
}

- (void)dismissSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 3 : 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"降级接口（拉取历史版本，失败自动换下一个）" : @"卸载方式";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"OptionCell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"OptionCell"];
    cell.accessoryView = nil;
    cell.textLabel.font = [UIFont systemFontOfSize:15];

    if (indexPath.section == 0) {
        NSArray *names = @[@"bilin", @"iosdump", @"agzy"];
        cell.textLabel.text = names[indexPath.row];
        cell.accessoryType = ([ADSettings storeSource] == indexPath.row)
            ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else {
        BOOL keep = [ADSettings uninstallKeepData];
        NSArray *names = @[@"彻底删除（应用 + 数据）", @"保留数据（仅删除应用）"];
        cell.textLabel.text = names[indexPath.row];
        NSInteger selected = keep ? 1 : 0;
        cell.accessoryType = (selected == indexPath.row)
            ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        [ADSettings setStoreSource:(NSInteger)indexPath.row];
    } else {
        [ADSettings setUninstallKeepData:(indexPath.row == 1)];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:@"com.milkway.apppro.sourcechanged" object:nil];
    [self.tableView reloadData];
}

@end
