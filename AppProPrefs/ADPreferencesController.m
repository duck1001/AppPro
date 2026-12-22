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
    return 7;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 1;   // 头部
        case 1: return 4;   // 激活方式 / 长按菜单子项
        case 2: return 1;   // 接口与文件（合并一页）
        case 3: return 1;   // 外观
        case 4: return 2;   // 维护：重启桌面 / 重建图标缓存
        case 5: return 1;   // 使用说明
        case 6: return 2;   // 关于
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
            [cell configureWithTitle:@"3D Touch：清理所有缓存" switchKey:kShortcutClearCaches symbolName:@"trash.slash.fill"];
            return cell;
        } else {
            ADSwitchTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:ADSwitchTableViewCell.reuseIdentifier];
            [cell configureWithTitle:@"3D Touch：RootHide 黑名单" switchKey:kShortcutRootHide symbolName:@"shield.lefthalf.filled"];
            return cell;
        }
    } else if (indexPath.section == 2) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"BehaviorCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"BehaviorCellIdentifier"];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        }
        cell.textLabel.text = @"接口与文件";
        [self applySymbol:@"slider.horizontal.3" toCell:cell];
        NSString *storeName = @[@"bilin", @"iosdump", @"agzy"][MIN(MAX([ADSettings storeSource], 0), 2)];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", storeName,
                                     [ADSettings titleForFileManager:[ADSettings fileManager]]];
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
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"MaintenanceCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"MaintenanceCellIdentifier"];
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        }
        if (indexPath.row == 0) {
            cell.textLabel.text = @"重启桌面";
            [self applySymbol:@"arrow.clockwise.circle.fill" toCell:cell];
            cell.detailTextLabel.text = @"SpringBoard";
        } else {
            cell.textLabel.text = @"重建图标缓存";
            [self applySymbol:@"square.grid.2x2.fill" toCell:cell];
            cell.detailTextLabel.text = @"刷新桌面图标";
        }
        return cell;
    } else if (indexPath.section == 5) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"InfoCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"InfoCellIdentifier"];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.textLabel.text = @"使用说明";
            [self applySymbol:@"info.circle.fill" toCell:cell];
        }
        return cell;
    } else if (indexPath.section == 6) {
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
        case 1: return @"激活方式与 3D Touch";
        case 2: return @"接口与文件";
        case 4: return @"维护";
        case 6: return @"关于";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case 1: return @"上滑手势、长按 app 图标分别控制两种激活方式；下面两个 3D Touch 开关各自独立生效：开启就在长按菜单显示对应项，关闭就隐藏，不受「长按 app 图标」影响。";
        case 4: return @"重启桌面会立即重新加载 SpringBoard；重建图标缓存会刷新桌面与 LaunchServices 图标记录。";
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
    if (indexPath.section == 6 && indexPath.row == 0) {
        NSURL *url = [NSURL URLWithString:@"https://qm.qq.com/q/oa0dRWJb34"];
        if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        return;
    }

    if (indexPath.section == 4) {
        if (indexPath.row == 0) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"重启桌面"
                                                                           message:@"SpringBoard 会立即重启，正在进行的桌面操作会中断。"
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"重启" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
                [ADSettings requestRespring];
            }]];
            [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        } else {
            [ADSettings requestRebuildIconCache];
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"重建图标缓存"
                                                                           message:@"已发送重建请求，桌面图标会在完成后刷新。"
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        }
        return;
    }

    if (indexPath.section == 2) {
        [self.navigationController pushViewController:[[ADStoreSettingsViewController alloc] init] animated:YES];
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
    } else if (indexPath.section == 5) {
        ADPreferencesInfoViewController *infoController = [[ADPreferencesInfoViewController alloc] initWithStyle:UITableViewStyleGrouped];
        [self.navigationController pushViewController:infoController animated:YES];
    } else if (indexPath.section == 6) {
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
    return @"激活方式与 3D Touch：\n\
· 上滑手势：在桌面图标上向上滑，打开 App 数据面板。\n\
· 长按 app 图标：长按菜单显示「App Pro」面板入口。\n\
· 3D Touch：清理所有缓存 / RootHide 黑名单：各自独立生效，开关打开就在长按菜单显示对应项，关闭就隐藏，不受「长按 app 图标」影响。\n\
\n\
面板功能：\n\
· 顶部右侧来源徽标：App Store / 官方 Sileo / 官方 TrollStore 图标，点按 App Store 图标可跳商店。\n\
· 版本号行：显示版本号与安装包占用大小，TrollStore / Sileo 应用自动扫目录补算；有 App Store 新版本时追加蓝色「可更新至 x.y.z」。\n\
· 角标：设置或清除应用角标数字。\n\
· 清除缓存：清理 Library/Caches 与 tmp。\n\
· 清除数据：清理应用数据文件并重置权限。\n\
· 重置权限：恢复为首次打开状态，下次打开重新询问权限。\n\
· 降级：ActionSheet 列出历史版本「版本 x (externalID)」，当前版本红色标记；接口带下载地址走下载安装，否则走 App Store 覆盖安装。\n\
· 卸载：立即收起面板并在后台彻底删除应用与数据。\n\
\n\
更多信息：内部版本、最低系统、平台构建、URL / 查询协议、活动类型、后台模式、授权条目；「偏好文件」可浏览并编辑 Library/Preferences 下的 plist（布尔点按切换、数字与字符串弹窗修改、左滑删除、右上角新增），修改前自动强退 App 并备份到 /var/mobile/Documents/AppPro/PreferenceBackups。\n\
\n\
设置项：\n\
· 接口与文件：降级接口（bilin / iosdump / agzy）与文件管理器（Filza / Fila）合并在一页。\n\
· 外观：深色 / 浅色 / 自动。\n\
· 维护：重启桌面（SpringBoard 重启）、重建图标缓存（刷新 LaunchServices 图标记录）。\n\
\n\
文件管理器决定点「程序包 / 数据目录 / App Group」时用哪个 App 打开；没装选中的那个会自动回退到另一个，再尝试 iFile。";
}

@end
