//
//  ADMoreDataSource.m
//  AppData
//
//  Created by Fouad Raheb on 7/15/20.
//

#import "ADMoreDataSource.h"
#import "ADAppData.h"
#import "ADDataViewController.h"
#import "ADPreferenceBrowserViewController.h"

@interface ADMoreDataSource ()
@property (nonatomic, assign) NSInteger expandedSection;
@end

@implementation ADMoreDataSource

- (instancetype)initWithAppData:(ADAppData *)data dataViewController:(ADDataViewController *)dataViewController {
    if (self = [super init]) {
        self.appData = data;
        self.dataViewController = dataViewController;
        self.expandedSection = -1;
    }
    return self;
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 6;
}

- (NSInteger)numberOfRowsInSection:(NSInteger)section {
    if (section == 1) {
        return self.appData.urlSchemes.count;
    } else if (section == 2) {
        return self.appData.queriesSchemes.count;
    } else if (section == 3) {
        return self.appData.activityTypes.count;
    } else if (section == 4) {
        return self.appData.backgroundModes.count;
    } else if (section == 5) {
        return self.appData.entitlementsIdentifiers.count;
    }
    return 0;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) {
        return 4;   // 内部版本号 / 最低系统 / 平台构建 / 偏好文件
    } else {
        return self.expandedSection == section ? [self numberOfRowsInSection:section] : 0;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    
    if (indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TextCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"TextCellIdentifier"];
            cell.backgroundColor = [UIColor clearColor];
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            cell.accessoryView = nil;
            cell.textLabel.font = [UIFont systemFontOfSize:14.5];
            cell.detailTextLabel.font = [UIFont systemFontOfSize:12.5];
        }
        [ADAppearance applyStylesToCell:cell];
        cell.accessoryView = nil;
        if (indexPath.row == 0) {
            cell.textLabel.text = @"内部版本号";
            cell.detailTextLabel.text = self.appData.internalVersion.length ? self.appData.internalVersion : @"—";
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"最低系统要求";
            NSString *minimum = [self.appData.minimumOSVersion isKindOfClass:[NSString class]] ? self.appData.minimumOSVersion : nil;
            cell.detailTextLabel.text = minimum.length ? minimum : @"—";
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"平台构建版本";
            NSString *platform = [self.appData.platformVersion isKindOfClass:[NSString class]] ? self.appData.platformVersion : nil;
            cell.detailTextLabel.text = platform.length ? platform : @"—";
        } else if (indexPath.row == 3) {
            cell.textLabel.text = @"偏好文件";
            cell.detailTextLabel.text = @"浏览 / 编辑";
            cell.accessoryView = [ADAppearance.sharedInstance tableCellChevronImageView];
        }
        return cell;
    } else {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ExpandableTextCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"ExpandableTextCellIdentifier"];
            cell.backgroundColor = [UIColor clearColor];
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            cell.accessoryView = nil;
            cell.textLabel.font = [UIFont systemFontOfSize:14.5];
        }
        [ADAppearance applyStylesToCell:cell];
        if (indexPath.section == 1) {
            cell.textLabel.text = [NSString stringWithFormat:@"%@",[self.appData.urlSchemes objectAtIndex:indexPath.row]];
        } else if (indexPath.section == 2) {
            cell.textLabel.text = [NSString stringWithFormat:@"%@",[self.appData.queriesSchemes objectAtIndex:indexPath.row]];
        } else if (indexPath.section == 3) {
            cell.textLabel.text = [NSString stringWithFormat:@"%@",[self.appData.activityTypes objectAtIndex:indexPath.row]];
        } else if (indexPath.section == 4) {
            cell.textLabel.text = [NSString stringWithFormat:@"%@",[self.appData.backgroundModes objectAtIndex:indexPath.row]];
        } else if (indexPath.section == 5) {
            cell.textLabel.text = [NSString stringWithFormat:@"%@",[self.appData.entitlementsIdentifiers objectAtIndex:indexPath.row]];
        }
        return cell;
    }
    return nil;
}

#pragma mark - UITableViewDelegate

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return section == 0 ? 38 : 30;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 0 ? 46 : 44;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    return 0;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    if (indexPath.section == 0) {
        if (indexPath.row == 3) {
            [self openPreferenceBrowser];
            return;
        }
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        NSString *text = cell.detailTextLabel.text;
        if (text.length) [[UIPasteboard generalPasteboard] setString:text];
        return;
    }

    if (indexPath.section != 5) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        NSString *text = cell.textLabel.text;
        if (text.length) [[UIPasteboard generalPasteboard] setString:text];
        return;
    }

    if (indexPath.section == 5) {
        NSString *entitlementIdentifier = [self.appData.entitlementsIdentifiers objectAtIndex:indexPath.row];
        id entitlementValue = [self.appData.entitlements objectForKey:entitlementIdentifier];
        NSString *detailText = entitlementValue ? [NSString stringWithFormat:@"%@", entitlementValue] : @"";
        
        UIAlertController *alertController = [UIAlertController alertControllerWithTitle:entitlementIdentifier message:detailText preferredStyle:UIAlertControllerStyleAlert];
        [alertController addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
        [alertController addAction:[UIAlertAction actionWithTitle:@"复制" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            if (detailText) [[UIPasteboard generalPasteboard] setString:detailText];
        }]];
        [self.dataViewController presentViewController:alertController animated:YES completion:nil];
    }
}

- (void)openPreferenceBrowser {
    if (self.dataViewController.presentedViewController) return;
    ADPreferenceBrowserViewController *browser = [[ADPreferenceBrowserViewController alloc] initWithAppData:self.appData];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:browser];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [self.dataViewController presentViewController:nav animated:YES completion:nil];
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (section == 0) {
        ADTitleSectionHeaderView *header = [tableView dequeueReusableHeaderFooterViewWithIdentifier:ADTitleSectionHeaderView.reuseIdentifier];
        [header configureBackHeaderWithTitle:@"更多信息"];
        header.delegate = self;
        return header;
    } else {
        ADExpandableSectionHeaderView *header = [tableView dequeueReusableHeaderFooterViewWithIdentifier:ADExpandableSectionHeaderView.reuseIdentifier];
        header.section = section;
        header.delegate = self;
        // header 会被复用：箭头状态必须按当前展开的段落还原
        header.isExpanded = (self.expandedSection == section);
        if (section == 1) {
            header.titleLabel.text = [NSString stringWithFormat:@"URL 协议 (%td)",self.appData.urlSchemes.count];
        } else if (section == 2) {
            header.titleLabel.text = [NSString stringWithFormat:@"查询协议 (%td)",self.appData.queriesSchemes.count];
        } else if (section == 3) {
            header.titleLabel.text = [NSString stringWithFormat:@"活动类型 (%td)",self.appData.activityTypes.count];
        } else if (section == 4) {
            header.titleLabel.text = [NSString stringWithFormat:@"后台模式 (%td)",self.appData.backgroundModes.count];
        } else if (section == 5) {
            header.titleLabel.text = [NSString stringWithFormat:@"授权条目 (%td)",self.appData.entitlementsIdentifiers.count];
        }
        return header;
    }
}

#pragma mark - ADTitleSectionHeaderViewDelegate

- (void)titleSectionHeaderViewDidTapBackButton {
    [self.dataViewController switchTableViews];
}

#pragma mark - ADExpandableSectionHeaderViewDelegate

- (void)expandableSectionHeaderViewDidChange:(ADExpandableSectionHeaderView *)headerView {
    UITableView *tableView = self.dataViewController.moreTableView;
    
    NSInteger currentSection = self.expandedSection;
    
    [tableView beginUpdates];
    if (self.expandedSection == -1) {
        self.expandedSection = headerView.section;
        [self showRowsOfSection:headerView.section inTableView:tableView];
    } else if (self.expandedSection == headerView.section) {
        self.expandedSection = -1;
        [self hideRowsOfSection:currentSection inTableView:tableView];
    } else {
        self.expandedSection = headerView.section;
        
        ADExpandableSectionHeaderView *currentHeaderView = (ADExpandableSectionHeaderView *)([tableView headerViewForSection:currentSection]);
        currentHeaderView.isExpanded = NO;
        
        [self hideRowsOfSection:currentSection inTableView:tableView];
        [self showRowsOfSection:headerView.section inTableView:tableView];
    }
    [tableView endUpdates];
}

- (void)hideRowsOfSection:(NSInteger)section inTableView:(UITableView *)tableView {
    NSArray *indexPaths = [self indexPathsForRowsinSection:section tableView:tableView];
    [tableView deleteRowsAtIndexPaths:indexPaths withRowAnimation:UITableViewRowAnimationFade];
}

- (void)showRowsOfSection:(NSInteger)section inTableView:(UITableView *)tableView {
    NSArray *indexPaths = [self indexPathsForRowsinSection:section tableView:tableView];
    [tableView insertRowsAtIndexPaths:indexPaths withRowAnimation:UITableViewRowAnimationAutomatic];
}

- (NSArray *)indexPathsForRowsinSection:(NSInteger)section tableView:(UITableView *)tableView {
    NSInteger numberOfRowsInSection = [self numberOfRowsInSection:section];
    NSMutableArray *indexPaths = [NSMutableArray new];
    for (NSInteger i = 0; i < numberOfRowsInSection; i++) {
        [indexPaths addObject:[NSIndexPath indexPathForRow:i inSection:section]];
    }
    return indexPaths;
}

#pragma mark - UITableViewDelegate / Context Menu

- (UIContextMenuConfiguration *)tableView:(UITableView *)tableView contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath point:(CGPoint)point  API_AVAILABLE(ios(13.0)) {
    UIContextMenuConfiguration *configuration = [UIContextMenuConfiguration configurationWithIdentifier:indexPath
                                                                                        previewProvider:nil
                                                                                         actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> * _Nonnull suggestedActions) {
        NSMutableArray *actions = [NSMutableArray new];
        [actions addObject:[UIAction actionWithTitle:@"复制" image:nil identifier:@"copy-action" handler:^(__kindof UIAction * _Nonnull action) {
            UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
            if (!cell) return;
            // 第 0 段是 Value1 样式，值在右侧 detailTextLabel；其余段的协议/类型都写在 textLabel
            NSString *text = (indexPath.section == 0) ? cell.detailTextLabel.text : cell.textLabel.text;
            if (text.length) [[UIPasteboard generalPasteboard] setString:text];
        }]];
        return [UIMenu menuWithTitle:@"" children:actions];
    }];
    return configuration;

}

- (UITargetedPreview *)tableView:(UITableView *)tableView previewForHighlightingContextMenuWithConfiguration:(UIContextMenuConfiguration *)configuration API_AVAILABLE(ios(13.0)) {
    NSIndexPath *indexPath = (NSIndexPath *)[configuration identifier];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    if (!cell) return nil;
    UIPreviewParameters *parameters = [UIPreviewParameters new];
    parameters.backgroundColor = [UIColor clearColor];
    return [[UITargetedPreview alloc] initWithView:cell parameters:parameters];
}

- (nullable UITargetedPreview *)tableView:(UITableView *)tableView previewForDismissingContextMenuWithConfiguration:(UIContextMenuConfiguration *)configuration API_AVAILABLE(ios(13.0)) {
    return [self tableView:tableView previewForHighlightingContextMenuWithConfiguration:configuration];
}

@end
