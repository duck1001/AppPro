//
//  ADPreferencesController.m
//  AppDataPrefs
//
//  Created by Fouad Raheb on 3/29/21.
//

#import "ADPreferencesController.h"
#import "ADSettings.h"
#import "ADStoreClient.h"

#import "ADSwitchTableViewCell.h"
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
        case 1: return 4;   // 激活方式 / 长按菜单子项
        case 2: return 2;   // 降级接口 / 卸载方式
        case 3: return 2;   // 外观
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
        } else if (indexPath.row == 2) {
            ADSwitchTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ADSwitchTableViewCell.reuseIdentifier];
            [cell configureWithTitle:@"长按菜单 › 清理缓存" switchKey:kShortcutClearCaches symbolName:@"trash.slash.fill"];
            return cell;
        } else {
            ADSwitchTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ADSwitchTableViewCell.reuseIdentifier];
            [cell configureWithTitle:@"长按菜单 › RootHide" switchKey:kShortcutRootHide symbolName:@"shield.lefthalf.filled"];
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
            ADStoreSource source = (ADStoreSource)[ADSettings storeSource];
            cell.detailTextLabel.text = [[ADStoreClient sharedInstance] sourceDisplayNames][source == ADStoreSourceIosDump ? 1 : 0];
        } else {
            cell.textLabel.text = @"卸载方式";
            [self applySymbol:@"trash.circle.fill" toCell:cell];
            BOOL keep = [ADSettings uninstallKeepData];
            cell.detailTextLabel.text = keep ? @"保留数据" : @"彻底删除";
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
        } else {
            cell.textLabel.text = @"图标主题";
            [self applySymbol:@"square.grid.2x2.fill" toCell:cell];
            cell.detailTextLabel.text = ([ADSettings iconTheme] == 1) ? @"New" : @"原生";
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
            cell.detailTextLabel.text = @"Milkyway";
            cell.detailTextLabel.textColor = [UIColor systemBlueColor];
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            cell.accessoryType = UITableViewCellAccessoryNone;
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
        case 1: return @"后两项决定长按菜单里是否出现对应入口。";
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
    if (indexPath.section == 3 && indexPath.row == 1) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        NSInteger current = [ADSettings iconTheme];
        ADSelectListTableViewController *listController = [[ADSelectListTableViewController alloc] initWithStyle:UITableViewStyleGrouped
                                                                                                           title:@"图标主题"
                                                                                                           items:@[@"原生", @"New"]
                                                                                                          values:@[@"0", @"1"]
                                                                                                    currentValue:[NSString stringWithFormat:@"%ld", (long)current]
                                                                                                 popViewOnSelect:YES
                                                                                                     changeBlock:^(NSString *value) {
            NSInteger index = [value integerValue];
            [ADSettings setIconTheme:index];
            cell.detailTextLabel.text = index == 1 ? @"New" : @"原生";
            [[NSNotificationCenter defaultCenter] postNotificationName:@"com.milkway.apppro.sourcechanged" object:nil];
        }];
        [self.navigationController pushViewController:listController animated:YES];
        return;
    }

    if (indexPath.section == 5 && indexPath.row == 0) {
        NSURL *url = [NSURL URLWithString:@"https://qm.qq.com/q/oa0dRWJb34"];
        if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        return;
    }

    if (indexPath.section == 2 && indexPath.row == 0) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        NSInteger current = [ADSettings storeSource];
        ADSelectListTableViewController *listController = [[ADSelectListTableViewController alloc] initWithStyle:UITableViewStyleGrouped
                                                                                                           title:@"降级接口"
                                                                                                           items:@[@"bilin", @"iosdump"]
                                                                                                          values:@[@"0", @"1"]
                                                                                                    currentValue:[NSString stringWithFormat:@"%ld", (long)current]
                                                                                                 popViewOnSelect:YES
                                                                                                     changeBlock:^(NSString *value) {
            NSInteger index = [value integerValue];
            [[ADStoreClient sharedInstance] selectSourceAtIndex:index];
            cell.detailTextLabel.text = [[ADStoreClient sharedInstance] sourceDisplayNames][index == 1 ? 1 : 0];
            [[NSNotificationCenter defaultCenter] postNotificationName:@"com.milkway.apppro.sourcechanged" object:nil];
        }];
        [self.navigationController pushViewController:listController animated:YES];
        return;
    }

    if (indexPath.section == 2) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        BOOL keep = [ADSettings uninstallKeepData];
        ADSelectListTableViewController *listController = [[ADSelectListTableViewController alloc] initWithStyle:UITableViewStyleGrouped
                                                                                                           title:@"卸载方式"
                                                                                                           items:@[@"彻底删除（含数据）", @"保留数据"]
                                                                                                          values:@[@"0", @"1"]
                                                                                                    currentValue:(keep ? @"1" : @"0")
                                                                                                 popViewOnSelect:YES
                                                                                                     changeBlock:^(NSString *value) {
            [ADSettings setUninstallKeepData:[value boolValue]];
            cell.detailTextLabel.text = [value boolValue] ? @"保留数据" : @"彻底删除";
            [[NSNotificationCenter defaultCenter] postNotificationName:@"com.milkway.apppro.sourcechanged" object:nil];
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
    return @"上滑图标：打开面板。\n\
长按图标：App Pro / 清理 app 缓存 / RootHide 黑名单；后两项可在上面单独关掉。\n\
版本管理：查看历史版本，当前版本标绿；接口在设置里切换（bilin / iosdump），失败自动回退。\n\
直接降级：把旧版 .ipa 放进「文件 › 我的 iPhone › Documents」，版本页会列出来，点一下由 TrollStore 安装。App Store 不提供旧版下载，i4 也没有公开接口。\n\
卸载方式：设置里选彻底删除（默认）或保留数据；TrollStore 应用同样可卸载。\n\
清理 app 缓存：清理全部运行中 App 的 Caches 与 tmp，无确认、带环形进度。\n\
RootHide 黑名单：写入 RootHideConfig.plist，jbroot 随机目录自动识别。\n\
打开目录需要安装 Filza。";
}

@end
