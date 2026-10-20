//
//  ADPreferencesController.m
//  AppDataPrefs
//
//  Created by Fouad Raheb on 3/29/21.
//

#import "ADPreferencesController.h"
#import "ADSettings.h"

#import "ADSwitchTableViewCell.h"
#import "ADHeaderTableViewCell.h"
#import "ADSelectListTableViewController.h"
#import "ADStoreClient.h"

@interface ADPreferencesInfoViewController : UITableViewController
@end

@interface ADPreferencesController () <UITableViewDelegate, UITableViewDataSource>
@property (nonatomic, strong) UITableView *tableView;
+ (NSString *)bundleVersionString;
- (void)applySymbol:(NSString *)name toCell:(UITableViewCell *)cell;
@end

@implementation ADPreferencesController

- (void)applySymbol:(NSString *)name toCell:(UITableViewCell *)cell {
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightMedium];
        cell.imageView.image = [[UIImage systemImageNamed:name withConfiguration:config] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        cell.imageView.tintColor = [UIColor systemBlueColor];
        cell.imageView.contentMode = UIViewContentModeScaleAspectFit;
    }
}

+ (NSString *)bundleVersionString {
    NSDictionary *info = [[NSBundle bundleForClass:[self class]] infoDictionary];
    NSString *shortVersion = info[@"CFBundleShortVersionString"] ?: @"0.0.1-2";
    NSString *build = info[@"CFBundleVersion"];
    if (build.length && ![build isEqualToString:shortVersion]) {
        return shortVersion;
    }
    return shortVersion;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.delegate = self;
    self.tableView.dataSource = self;
    [self.view addSubview:self.tableView];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.tableView.topAnchor constraintEqualToAnchor:self.view.topAnchor].active =  YES;
    [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor].active =  YES;
    [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor].active =  YES;
    [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor].active =  YES;
    
    [self.tableView registerClass:[ADHeaderTableViewCell class] forCellReuseIdentifier:ADHeaderTableViewCell.reuseIdentifier];
    [self.tableView registerClass:[ADSwitchTableViewCell class] forCellReuseIdentifier:ADSwitchTableViewCell.reuseIdentifier];
    
    self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"" style:UIBarButtonItemStylePlain target:nil action:nil];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 6;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 1;   // 头部
        case 1: return 2;   // 激活方式
        case 2: return 2;   // 行为：接口 / 卸载方式
        case 3: return 1;   // 外观
        case 4: return 1;   // 使用说明
        case 5: return 2;   // 关于
        default: return 0;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(nonnull NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        ADHeaderTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ADHeaderTableViewCell.reuseIdentifier];
        cell.titleLabel.text = @"App Pro";
        cell.detailLabel.text = @"在主屏幕上查看与管理应用数据";
        return cell;
    } else if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            ADSwitchTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ADSwitchTableViewCell.reuseIdentifier];
            [cell configureWithTitle:@"上滑手势" switchKey:kSwipeUpEnabled symbolName:@"hand.draw.fill"];
            return cell;
        } else if (indexPath.row == 1) {
            ADSwitchTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ADSwitchTableViewCell.reuseIdentifier];
            [cell configureWithTitle:@"长按 app 图标" switchKey:kForceTouchMenuEnabled symbolName:@"hand.tap.fill"];
            return cell;
        }
    } else if (indexPath.section == 2) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"BehaviorCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"BehaviorCellIdentifier"];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        if (indexPath.row == 0) {
            cell.textLabel.text = @"降级接口";
            [self applySymbol:@"network" toCell:cell];
            NSInteger idx = [[NSUserDefaults standardUserDefaults] integerForKey:@"ADStoreSource"];
            cell.detailTextLabel.text = [[ADStoreClient sharedInstance] sourceDisplayNames][idx == 0 ? 0 : 1];
        } else {
            cell.textLabel.text = @"卸载方式";
            [self applySymbol:@"trash.circle.fill" toCell:cell];
            BOOL keep = [[NSUserDefaults standardUserDefaults] boolForKey:@"ADUninstallKeepData"];
            cell.detailTextLabel.text = keep ? @"保留数据" : @"彻底删除";
        }
        return cell;
    } else if (indexPath.section == 3) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AppearanceCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"AppearanceCellIdentifier"];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.textLabel.text = @"外观";
            [self applySymbol:@"circle.lefthalf.filled" toCell:cell];
        }
        cell.detailTextLabel.text = [ADSettings titleForAppearanceStyle:[ADSettings integerForKey:kAppearance]];
        return cell;
    } else if (indexPath.section == 4) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"InfoCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"InfoCellIdentifier"];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.textLabel.text = @"使用说明";
            [self applySymbol:@"info.circle.fill" toCell:cell];
        }
        return cell;
    } else if (indexPath.section == 5) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AboutCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"AboutCellIdentifier"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        if (indexPath.row == 0) {
            cell.textLabel.text = @"作者";
            [self applySymbol:@"person.crop.circle.fill" toCell:cell];
            cell.detailTextLabel.text = @"Milkyway";
        } else {
            cell.textLabel.text = @"版本";
            [self applySymbol:@"number.circle.fill" toCell:cell];
            cell.detailTextLabel.text = [[self class] bundleVersionString];
        }
        return cell;
    }
    return nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 1: return @"激活方式";
        case 2: return @"接口与卸载";
        case 5: return @"关于";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case 1: return @"上滑手势：在应用图标上向上轻扫打开面板。\n\
长按图标：系统菜单里有「App Pro」「清理所有缓存」「加入/移出 RootHide 黑名单」三项，状态实时更新。\n\
角标：自定义或清除应用角标。\n\
清除缓存：只删该应用 Caches 与 tmp。\n\
清除数据：删 Library / Documents / tmp 并重置权限。\n\
清理所有缓存：一键清理全部运行中 App 的缓存，环形进度显示，不用确认。\n\
降级：读取版本历史（bilin / iosdump），可复制版本号与外部版本 ID；某个接口失败会自动切换并提示。\n\
卸载：按「卸载方式」执行，默认彻底删除（含数据），TrollStore 应用同样可卸载。\n\
RootHide 黑名单：写入 RootHideConfig.plist，jbroot 目录随机后缀会自动识别。\n\
打开目录需要安装 Filza。";
        default: return nil;
    }
}

#pragma mark - UITableViewDelegate

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    switch (indexPath.section) {
        case 1: return ADSwitchTableViewCell.height;
        default: return UITableViewAutomaticDimension;
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 2) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        if (indexPath.row == 0) {
            NSInteger current = [[NSUserDefaults standardUserDefaults] integerForKey:@"ADStoreSource"];
            ADSelectListTableViewController *listController = [[ADSelectListTableViewController alloc] initWithStyle:UITableViewStyleGrouped
                                                                                                               title:@"降级接口"
                                                                                                               items:@[@"bilin", @"iosdump"]
                                                                                                              values:@[@"0", @"1"]
                                                                                                        currentValue:[NSString stringWithFormat:@"%ld", (long)current]
                                                                                                     popViewOnSelect:YES
                                                                                                         changeBlock:^(NSString *value) {
                [[ADStoreClient sharedInstance] selectSourceAtIndex:[value integerValue]];
                cell.detailTextLabel.text = ([value integerValue] == 0) ? @"bilin" : @"iosdump";
            }];
            [self.navigationController pushViewController:listController animated:YES];
        } else {
            BOOL keep = [[NSUserDefaults standardUserDefaults] boolForKey:@"ADUninstallKeepData"];
            ADSelectListTableViewController *listController = [[ADSelectListTableViewController alloc] initWithStyle:UITableViewStyleGrouped
                                                                                                               title:@"卸载方式"
                                                                                                               items:@[@"彻底删除（含数据）", @"保留数据"]
                                                                                                              values:@[@"0", @"1"]
                                                                                                        currentValue:(keep ? @"1" : @"0")
                                                                                                     popViewOnSelect:YES
                                                                                                         changeBlock:^(NSString *value) {
                [[NSUserDefaults standardUserDefaults] setBool:[value boolValue] forKey:@"ADUninstallKeepData"];
                [[NSUserDefaults standardUserDefaults] synchronize];
                cell.detailTextLabel.text = [value boolValue] ? @"保留数据" : @"彻底删除";
            }];
            [self.navigationController pushViewController:listController animated:YES];
        }
        return;
    }
    if (indexPath.section == 3) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        ADSelectListTableViewController *listController = [[ADSelectListTableViewController alloc] initWithStyle:UITableViewStyleGrouped
                                                                                                           title:@"外观"
                                                                                                           items:[ADSettings appearanceTitles]
                                                                                                          values:[ADSettings appearanceValues]
                                                                                                    currentValue:[NSString stringWithFormat:@"%td",[ADSettings appearanceStyle]]
                                                                                                 popViewOnSelect:YES
                                                                                                     changeBlock:^(NSString *value) {
            [ADSettings setInteger:[value integerValue] forKey:kAppearance];
            cell.detailTextLabel.text = [ADSettings titleForAppearanceStyle:[value integerValue]];
        }];
        [self.navigationController pushViewController:listController animated:YES];
    } else if (indexPath.section == 4) {
        [self.navigationController pushViewController:[ADPreferencesInfoViewController new] animated:YES];
    } else if (indexPath.section == 5) {
        // 作者 / 版本，仅展示
    }
}

@end

@implementation ADPreferencesInfoViewController

- (instancetype)initWithStyle:(UITableViewStyle)style {
    if (self = [super initWithStyle:UITableViewStyleGrouped]) {
        self.title = @"使用说明";
    }
    return self;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"上滑手势：在应用图标上向上轻扫，打开 App Pro 面板。\n\
长按图标：在系统长按菜单中显示 App Pro 入口。\n\
轻点标识符可复制 Bundle ID，轻点名称可修改显示名。\n\
角标：自定义或清除应用角标数字。\n\
清除缓存：删除应用 Caches 与 tmp 目录，不动文稿。\n\
清除数据：删除 Library / Documents / tmp 并重置权限。\n\
降级：读取版本历史（bilin / iosdump），可复制版本号与外部版本 ID；接口可在本页切换，失败会自动换另一个接口。\n\
卸载：按「卸载方式」执行，默认彻底删除（含数据），TrollStore 应用同样适用。\n\
长按面板管理区还可清理全部运行中 App 的缓存。\n\
打开目录需要安装 Filza。";
}

@end
