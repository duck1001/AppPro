//
//  ADPreferencesController.m
//  AppDataPrefs
//
//  Created by Fouad Raheb on 3/29/21.
//

#import "ADPreferencesController.h"
#import "ADSettings.h"

#import "ADSwitchTableViewCell.h"

#import "ADStoreSettingsViewController.h"
#import "ADHeaderTableViewCell.h"
#import "ADSelectListTableViewController.h"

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
    return info[@"CFBundleShortVersionString"] ?: @"0.0.1";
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
        case 1: return 5;   // 激活方式 / 长按菜单子项 / 调试日志
        case 2: return 2;   // 接口 / 文件管理器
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
        cell.detailLabel.text = @"仅支持 iOS 15-16 RootHide 越狱";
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
        } else if (indexPath.row == 2) {
            ADSwitchTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ADSwitchTableViewCell.reuseIdentifier];
            [cell configureWithTitle:@"清理所有 App 缓存" switchKey:kShortcutClearCaches symbolName:@"trash.slash.fill"];
            return cell;
        } else if (indexPath.row == 3) {
            ADSwitchTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ADSwitchTableViewCell.reuseIdentifier];
            [cell configureWithTitle:@"快捷菜单：RootHide 黑名单" switchKey:kShortcutRootHide symbolName:@"shield.lefthalf.filled"];
            return cell;
        } else {
            ADSwitchTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ADSwitchTableViewCell.reuseIdentifier];
            [cell configureWithTitle:@"调试日志（os_log）" switchKey:kDebugLogging symbolName:@"terminal.fill"];
            return cell;
        }
    } else if (indexPath.section == 2) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"BehaviorCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"BehaviorCellIdentifier"];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        }
        if (indexPath.row == 0) {
            cell.textLabel.text = @"降级接口";
            [self applySymbol:@"network" toCell:cell];
            cell.detailTextLabel.text = nil;
        } else {
            cell.textLabel.text = @"文件管理器";
            [self applySymbol:@"folder.fill" toCell:cell];
            cell.detailTextLabel.text = [ADSettings titleForFileManager:[ADSettings fileManager]];
        }
        return cell;
    } else if (indexPath.section == 3) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AppearanceCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"AppearanceCellIdentifier"];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        if (indexPath.row == 0) {
            cell.textLabel.text = @"外观";
            [self applySymbol:@"circle.lefthalf.filled" toCell:cell];
            cell.detailTextLabel.text = [ADSettings titleForAppearanceStyle:[ADSettings integerForKey:kAppearance]];
        }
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
            cell.detailTextLabel.text = @"Milkway";
            cell.detailTextLabel.textColor = [UIColor systemBlueColor];
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            cell.accessoryType = UITableViewCellAccessoryNone;
        } else {
            // 复用同一个 cell：作者行的蓝色和可点状态必须在这里还原
            cell.textLabel.text = @"版本";
            [self applySymbol:@"number.circle.fill" toCell:cell];
            cell.detailTextLabel.text = [[self class] bundleVersionString];
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.accessoryType = UITableViewCellAccessoryNone;
        }
        return cell;
    }
    return nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 1: return @"激活方式";
        case 2: return @"接口与文件";
        case 5: return @"关于";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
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
    if (indexPath.section == 5 && indexPath.row == 0) {
        NSURL *url = [NSURL URLWithString:@"https://qm.qq.com/q/oa0dRWJb34"];
        if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        return;
    }

    if (indexPath.section == 2) {
        if (indexPath.row == 0) {
            [self.navigationController pushViewController:[[ADStoreSettingsViewController alloc] init] animated:YES];
            return;
        }
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        ADSelectListTableViewController *listController =
            [[ADSelectListTableViewController alloc] initWithStyle:UITableViewStyleGrouped
                                                             title:@"文件管理器"
                                                             items:[ADSettings fileManagerTitles]
                                                            values:[ADSettings fileManagerValues]
                                                      currentValue:[NSString stringWithFormat:@"%td", (NSInteger)[ADSettings fileManager]]
                                                   popViewOnSelect:YES
                                                       changeBlock:^(NSString *value) {
            [ADSettings setFileManager:(ADFileManagerKind)[value integerValue]];
            cell.detailTextLabel.text = [ADSettings titleForFileManager:[ADSettings fileManager]];
        }];
        [self.navigationController pushViewController:listController animated:YES];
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
        ADPreferencesInfoViewController *infoController = [[ADPreferencesInfoViewController alloc] initWithStyle:UITableViewStyleGrouped];
        [self.navigationController pushViewController:infoController animated:YES];
    } else if (indexPath.section == 5) {
        // 作者 / 版本，仅展示
    }
}

@end

@implementation ADPreferencesInfoViewController

- (instancetype)init {
    if (self = [super initWithStyle:UITableViewStyleGrouped]) {
        self.title = @"使用说明";
    }
    return self;
}

- (instancetype)initWithStyle:(UITableViewStyle)style {
    if (self = [super initWithStyle:style]) {
        self.title = @"使用说明";
    }
    return self;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

// UITableViewDataSource 的 @required 方法：0 行，整页只有页脚说明
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return 0;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"上滑应用图标：打开应用数据面板。\n\
长按应用图标：打开菜单，包含插件入口、批量清理缓存、RootHide 黑名单。\n\
\n\
面板内功能：\n\
· 角标：设置或清除应用角标数字\n\
· 清除缓存：释放应用缓存空间\n\
· 清除数据：清理应用数据文件\n\
· 重置权限：恢复应用为首次打开状态，下次打开需重新询问权限。\n\
· 降级：降级 App 版本。\n\
· 卸载：彻底删除应用及其数据\n\
\n\
更多信息：查看应用详细信息、权限、协议等，点击可复制。\n\
\n\
文件管理器：在「接口与文件 › 文件管理器」里选 Filza 或 Fila（默认 Filza），\n\
决定点「程序包 / 数据目录」时用哪个 App 打开；没装选中的那个会自动回退。";
}

@end
