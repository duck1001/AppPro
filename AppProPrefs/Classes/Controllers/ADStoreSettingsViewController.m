//
//  ADStoreSettingsViewController.m
//  App Pro
//
//  版本列表接口 + 安装包文件接口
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

#pragma mark - 表格

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 3 : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"版本列表接口（失败自动换下一个）" : @"安装包文件接口";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section != 1) return nil;
    return @"降级时按这里的地址下载 .ipa 再覆盖安装。支持占位符：{trackId} {externalId} {bundleId} {version}；留空则使用版本接口返回的 download_url 字段。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"OptionCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"OptionCell"];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.detailTextLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    }
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.textLabel.font = [UIFont systemFontOfSize:15];

    if (indexPath.section == 0) {
        NSArray *names = @[@"bilin", @"iosdump", @"agzy"];
        cell.textLabel.text = names[indexPath.row];
        cell.accessoryType = ([ADSettings storeSource] == indexPath.row)
            ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        cell.detailTextLabel.text = nil;
        return cell;
    }

    NSString *downloadTemplate = [ADSettings ipaDownloadTemplate];
    cell.textLabel.text = @"文件接口";
    cell.detailTextLabel.text = downloadTemplate.length ? downloadTemplate : @"未配置";
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    if (indexPath.section == 0) {
        [ADSettings setStoreSource:(NSInteger)indexPath.row];
        [[NSNotificationCenter defaultCenter] postNotificationName:@"com.milkway.apppro.sourcechanged" object:nil];
        [self.tableView reloadData];
        return;
    }

    [self editDownloadTemplate];
}

#pragma mark - 文件接口

- (void)editDownloadTemplate {
    NSString *current = [ADSettings ipaDownloadTemplate];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"安装包文件接口"
                                                                   message:@"例如 https://host/ipa/{trackId}/{externalId}.ipa"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.text = current;
        textField.placeholder = @"https://host/ipa/{trackId}/{externalId}.ipa";
        textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
        textField.keyboardType = UIKeyboardTypeURL;
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"清空" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [ADSettings setIPADownloadTemplate:@""];
        [self.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UITextField *field = alert.textFields.firstObject;
        [ADSettings setIPADownloadTemplate:field.text];
        [self.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
