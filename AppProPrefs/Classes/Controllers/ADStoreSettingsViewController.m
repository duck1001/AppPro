//
//  ADStoreSettingsViewController.m
//  App Pro
//
//  接口与文件：降级接口（bilin / iosdump / agzy）+ 文件管理器（Filza / Fila）合并在一页
//

#import <UIKit/UIKit.h>
#import "ADSettings.h"

@interface ADStoreSettingsViewController : UITableViewController
@end

@implementation ADStoreSettingsViewController

- (instancetype)init {
    if (self = [super initWithStyle:UITableViewStyleInsetGrouped]) {
        self.title = @"接口与文件";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = 52;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 3;                  // 降级接口
    return [ADSettings fileManagerTitles].count; // 文件管理器
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"降级接口（拉取历史版本，失败自动换下一个）";
    return @"文件管理器（打开程序包 / 数据目录 / App Group 使用）";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return @"点版本时，接口带了 download_url 就直接下载安装；没带就走 App Store 自带的覆盖安装。";
    }
    return @"没装所选文件管理器时会自动尝试另一个，再尝试 iFile。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"OptionCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"OptionCell"];
        cell.textLabel.font = [UIFont systemFontOfSize:15];
    }
    if (indexPath.section == 0) {
        cell.textLabel.text = @[@"bilin", @"iosdump", @"agzy"][indexPath.row];
        cell.accessoryType = ([ADSettings storeSource] == indexPath.row)
            ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else {
        NSArray<NSString *> *titles = [ADSettings fileManagerTitles];
        NSArray<NSString *> *values = [ADSettings fileManagerValues];
        NSString *current = [NSString stringWithFormat:@"%td", (NSInteger)[ADSettings fileManager]];
        NSString *value = indexPath.row < (NSInteger)values.count ? values[indexPath.row] : @"";
        cell.textLabel.text = indexPath.row < (NSInteger)titles.count ? titles[indexPath.row] : @"";
        cell.accessoryType = [value isEqualToString:current]
            ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        [ADSettings setStoreSource:(NSInteger)indexPath.row];
        [[NSNotificationCenter defaultCenter] postNotificationName:@"com.milkway.apppro.sourcechanged" object:nil];
    } else {
        NSArray<NSString *> *values = [ADSettings fileManagerValues];
        if (indexPath.row < (NSInteger)values.count) {
            [ADSettings setFileManager:(ADFileManagerKind)[values[indexPath.row] integerValue]];
        }
    }
    [self.tableView reloadData];
}

@end
