//
//  ADStoreSettingsViewController.m
//  App Pro
//
//  版本列表接口：一个页面集中显示、点行切换
//

#import <UIKit/UIKit.h>
#import "ADSettings.h"

@interface ADStoreSettingsViewController : UITableViewController
@end

@implementation ADStoreSettingsViewController

- (instancetype)init {
    if (self = [super initWithStyle:UITableViewStyleInsetGrouped]) {
        self.title = @"降级接口";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = 52;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @"降级接口（拉取历史版本，失败自动换下一个）";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"点版本时，接口带了 download_url 就直接下载安装；没带就走 App Store 自带的覆盖安装。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"OptionCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"OptionCell"];
        cell.textLabel.font = [UIFont systemFontOfSize:15];
    }
    cell.accessoryView = nil;
    cell.textLabel.text = @[@"bilin", @"iosdump", @"agzy"][indexPath.row];
    cell.accessoryType = ([ADSettings storeSource] == indexPath.row)
        ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [ADSettings setStoreSource:(NSInteger)indexPath.row];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"com.milkway.apppro.sourcechanged" object:nil];
    [self.tableView reloadData];
}

@end
