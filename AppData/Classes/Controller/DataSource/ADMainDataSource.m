//
//  ADMainDataSource.m
//  AppData
//
//  Created by Fouad Raheb on 7/15/20.
//

#import "ADMainDataSource.h"
#import "ADAppData.h"
#import "ADDataViewController.h"
#import "ADActionsBarView.h"
#import "ADTitleSectionHeaderView.h"
#import "ADStoreClient.h"
#import "ADDowngradeViewController.h"
#import "ADRoothideManager.h"
#import "ADProgressHUD.h"

@implementation ADMainDataSource

- (instancetype)initWithAppData:(ADAppData *)data dataViewController:(ADDataViewController *)dataViewController {
    if (self = [super init]) {
        self.appData = data;
        self.dataViewController = dataViewController;
    }
    return self;
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if (!self.appData) {
        return 0;
    }
    return 3;
}

- (NSInteger)tableView:(nonnull UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if ([self isContainersSection:section]) {
        NSInteger rows = 0;
        if (self.appData.bundleURL) rows++;
        if (self.appData.dataContainerURL) rows++;
        return rows;
    } else if ([self isAppGroupsSection:section]) {
        return self.appData.appGroups.count;
    } else if ([self isManageSection:section]) {
        //return 6;
        return 2;
    }
    return 0;
}

- (BOOL)isManageSection:(NSInteger)section {
    return section == 0;
}
- (BOOL)isContainersSection:(NSInteger)section {
    return section == 1;
}
- (BOOL)isAppGroupsSection:(NSInteger)section {
    return section == 2;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self isContainersSection:indexPath.section] || [self isAppGroupsSection:indexPath.section]) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"InfoCellIdentifier"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"InfoCellIdentifier"];
            cell.backgroundColor = [UIColor clearColor];
            cell.textLabel.font = [UIFont systemFontOfSize:15];
            cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
            cell.detailTextLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        }
        cell.accessoryView = [ADAppearance.sharedInstance tableCellChevronImageView];
        [ADAppearance applyStylesToCell:cell];
        
        if ([self isContainersSection:indexPath.section]) {
            if (indexPath.row == 0) {
                cell.textLabel.text = @"程序包";
                cell.detailTextLabel.text = self.appData.bundleURL.path;
            } else if (indexPath.row == 1) {
                cell.textLabel.text = @"数据目录";
                cell.detailTextLabel.text = self.appData.dataContainerURL.path;
            }
        } else if ([self isAppGroupsSection:indexPath.section]) {
            ADAppDataGroup *group = [self.appData.appGroups objectAtIndex:indexPath.row];
            cell.textLabel.text = group.identifier;
            cell.detailTextLabel.text = group.url.path;
        }
        return cell;
    } else if ([self isManageSection:indexPath.section]) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ManageCellIdentifier"];
            if (!cell) {
                cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"ManageCellIdentifier"];
                cell.backgroundColor = [UIColor clearColor];
                cell.selectionStyle = UITableViewCellSelectionStyleNone;
                cell.accessoryType = UITableViewCellAccessoryNone;
                
                ADActionsBarView *actionsBar = [[ADActionsBarView alloc] init];
                actionsBar.translatesAutoresizingMaskIntoConstraints = NO;
                [cell.contentView addSubview:actionsBar];
                [actionsBar.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:4].active = YES;
                [actionsBar.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:6].active = YES;
                [actionsBar.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-6].active = YES;
                [actionsBar.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-4].active = YES;

                __weak ADActionsBarView *weakActionsBar = actionsBar;
                
                // Clear Badge
                [actionsBar addItemWithTitle:@"角标"
                                      detail:[NSString stringWithFormat:@"%td",[self.appData appBadgeCount]]
                                       image:[ADHelper actionImage:@"app.badge.fill" fallback:@"ClearBadge"]
                                     handler:^{
                    UIAlertController *alertController = [UIAlertController alertControllerWithTitle:@"角标"
                                                                                             message:[NSString stringWithFormat:@"更新或清除应用角标数字"]
                                                                                      preferredStyle:UIAlertControllerStyleAlert];
                    [alertController addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull textField) {
                        textField.text = [NSString stringWithFormat:@"%td",self.appData.appBadgeCount];
                        textField.placeholder = @"角标数字";
                        textField.textAlignment = NSTextAlignmentCenter;
                        textField.enabled = NO;
                    }];
                    [alertController addAction:[UIAlertAction actionWithTitle:@"更新" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
                        UITextField *field = alertController.textFields.firstObject;
                        NSInteger count = [field.text integerValue];
                        [self.appData setAppBadgeCount:count];
                        [weakActionsBar setDetail:@"已更新" forItemAtIndex:0];
                        DISPATCH_AFTER(0.5, { [weakActionsBar setDetail:[NSString stringWithFormat:@"%td",count] forItemAtIndex:0]; });
                        if (self.dataViewController.dockDismissed && IS_IPAD) [ADDataViewController presentFloatingDockIfNeeded];
                    }]];
                    [alertController addAction:[UIAlertAction actionWithTitle:@"清除" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
                        [self.appData setAppBadgeCount:0];
                        [weakActionsBar setDetail:@"已清除" forItemAtIndex:0];
                        DISPATCH_AFTER(0.5, { [weakActionsBar setDetail:@"0" forItemAtIndex:0]; });
                        if (self.dataViewController.dockDismissed && IS_IPAD) [ADDataViewController presentFloatingDockIfNeeded];
                    }]];
                    [alertController addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(UIAlertAction * _Nonnull action) {
                        if (self.dataViewController.dockDismissed && IS_IPAD) [ADDataViewController presentFloatingDockIfNeeded];
                    }]];
                    
                    if (IS_IPAD) {
                        self.dataViewController.dockDismissed = [ADDataViewController dismissFloatingDockIfNeededWithCompletion:^{
                            [self.dataViewController presentViewController:alertController animated:YES completion:^{
                                alertController.textFields.firstObject.enabled = true;
                            }];
                        }];
                    } else {
                        [self.dataViewController presentViewController:alertController animated:YES completion:^{
                            alertController.textFields.firstObject.enabled = true;
                        }];
                    }
                }];
                
                // Clear Caches
                [actionsBar addItemWithTitle:@"清除缓存"
                                detail:@"载入中..."
                                 image:[ADHelper actionImage:@"trash.slash" fallback:@"ClearCache"]
                                     handler:^{
                    NSInteger itemIndex = 1;
                    [weakActionsBar showLoadingIndicatorForItemAtIndex:itemIndex];
                    [weakActionsBar setDetail:@"清除中..." forItemAtIndex:itemIndex];
                    DISPATCH_AFTER(0.5, {
                        [self.appData clearAppCachesWithCompletion:^{
                            [weakActionsBar hideLoadingIndicatorForItemAtIndex:itemIndex];
                            [weakActionsBar setDetail:@"已清除" forItemAtIndex:itemIndex];
                            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                            DISPATCH_AFTER(0.5, {
                                [self.appData getCachesDirectorySizeWithCompletion:^(NSString *formattedSize) {
                                    [weakActionsBar setDetail:formattedSize forItemAtIndex:itemIndex];
                                }];
                            });
                        }];
                    });
                }];
                
                // Clear App Data
                [actionsBar addItemWithTitle:@"清除数据"
                                      detail:@"载入中..."
                                       image:[ADHelper actionImage:@"clear.fill" fallback:@"ClearData"]
                                     handler:^{
                    if (self.appData.bundleIdentifier.length > 0) {
                        [self showDestructiveConfirmationAlertWithTitle:@"清除应用数据" message:@"删除 Library / Documents，不影响 App Groups。" confirmTitle:@"清除" confirmHandler:^{
                            NSInteger itemIndex = 2;
                            [weakActionsBar showLoadingIndicatorForItemAtIndex:itemIndex];
                            [weakActionsBar setDetail:@"清除中..." forItemAtIndex:itemIndex];
                            DISPATCH_AFTER(0.5, {
                                [self.appData resetDiskContentWithCompletion:^{
                                    [weakActionsBar hideLoadingIndicatorForItemAtIndex:itemIndex];
                                    [weakActionsBar setDetail:@"已清除" forItemAtIndex:itemIndex];
                                    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                                    DISPATCH_AFTER(0.5, {
                                        [self.appData getAppUsageDirectorySizeWithCompletion:^(NSString *formattedSize) {
                                            [weakActionsBar setDetail:formattedSize forItemAtIndex:itemIndex];
                                        }];
                                    });
                                }];
                            });
                        }];
                    }
                }];
                
                // Reset Permissions
                [actionsBar addItemWithTitle:@"重置权限"
                                      detail:[NSString stringWithFormat:@"%td",[self.appData getPermissions].count]
                                       image:[ADHelper actionImage:@"hand.raised.slash" fallback:@"ResetPermissions"]
                                     handler:^{
                    if (self.appData.bundleIdentifier.length > 0) {
                        [self showDestructiveConfirmationAlertWithTitle:@"重置权限" message:@"清除该应用的全部权限。" confirmTitle:@"重置" confirmHandler:^{
                            NSInteger itemIndex = 3;
                            [self.appData resetAllAppPermissions];
                            [weakActionsBar setDetail:@"已重置" forItemAtIndex:itemIndex];
                            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                            DISPATCH_AFTER(0.5, {
                               [weakActionsBar setDetail:[NSString stringWithFormat:@"%td",[self.appData getPermissions].count] forItemAtIndex:itemIndex];
                            });
                        }];
                    }
                }];
                
                // 降级
                [actionsBar addItemWithTitle:@"版本管理"
                                      detail:self.appData.version
                                       image:[ADHelper actionImage:@"arrow.down.circle" fallback:@"OffloadApp"]
                                     handler:^{
                    [self presentDowngradeList];
                }];

                // 长按「版本管理」切换降级接口，切换后主屏幕菜单与按钮同步
                [actionsBar setLongPressHandler:^{
                    [self presentSourcePicker];
                } forItemAtIndex:4];

                // 卸载：行为由设置里的「卸载方式」决定，默认彻底删除；系统应用不可删
                BOOL keepData = [ADSettings uninstallKeepData];
                BOOL removable = self.appData.isRemovable;
                [actionsBar addItemWithTitle:@"卸载"
                                      detail:(removable ? (keepData ? @"保留数据" : @"含数据") : @"系统应用")
                                       image:[ADHelper actionImage:(keepData ? @"arrow.down.app" : @"trash.fill") fallback:@"OffloadApp"]
                                     handler:^{
                    BOOL keep = [ADSettings uninstallKeepData];
                    [self confirmUninstallKeepingData:keep];
                }];
                if (!removable) {
                    [actionsBar setItemEnabled:NO atIndex:5];
                }

                // Set Cache Size
                [actionsBar showLoadingIndicatorForItemAtIndex:1];
                [self.appData getCachesDirectorySizeWithCompletion:^(NSString *formattedSize) {
                    [actionsBar setDetail:formattedSize forItemAtIndex:1];
                    [actionsBar hideLoadingIndicatorForItemAtIndex:1];
                }];
                
                // Set App Data Size
                [actionsBar showLoadingIndicatorForItemAtIndex:2];
                [self.appData getAppUsageDirectorySizeWithCompletion:^(NSString *formattedSize) {
                    [actionsBar setDetail:formattedSize forItemAtIndex:2];
                    [actionsBar hideLoadingIndicatorForItemAtIndex:2];
                }];
            }
            return cell;
        } else if (indexPath.row == 1) {
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"MoreInfoCellIdentifier"];
            if (!cell) {
                cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"MoreInfoCellIdentifier"];
                cell.backgroundColor = [UIColor clearColor];
            }
            cell.accessoryView = [ADAppearance.sharedInstance tableCellChevronImageView];
            cell.textLabel.text = @"更多信息";
            [ADAppearance applyStylesToCell:cell];
            return cell;
        }
    }
    return nil;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self isManageSection:indexPath.section] && indexPath.row == 0) {
        if ([cell respondsToSelector:@selector(setSeparatorInset:)]) {
            [cell setSeparatorInset:UIEdgeInsetsZero];
        }
        if ([cell respondsToSelector:@selector(setLayoutMargins:)]) {
            [cell setLayoutMargins:UIEdgeInsetsZero];
        }
    }
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    NSString *title = [self titleForHeaderInSection:section];
    if (title) {
        ADTitleSectionHeaderView *header = [tableView dequeueReusableHeaderFooterViewWithIdentifier:ADTitleSectionHeaderView.reuseIdentifier];
        [header configureHeaderWithTitle:[title uppercaseString]];
        return header;
    }
    return nil;
}

- (NSString *)titleForHeaderInSection:(NSInteger)section {
    if ([self isContainersSection:section]) {
        return self.appData.isApplication ? @"容器目录" : nil;
    } else if ([self isAppGroupsSection:section]) {
        return !self.appData.appGroups || self.appData.appGroups.count == 0 ? nil : @"App Groups 分组";
    } else if ([self isManageSection:section]) {
        return @"管理";
    }
    return nil;
}

#pragma mark - UITableViewDelegate

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self isManageSection:indexPath.section]) {
        if (indexPath.row == 0) {
            return [ADActionsBarView heightForRows:1] + 10;
        }
        return 45;
    }
    return 50;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 25;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    return 0;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([self isManageSection:indexPath.section]) {
        if (indexPath.row == 1) {
            [self.dataViewController switchTableViews];
        }
    } else if ([self isContainersSection:indexPath.section] || [self isAppGroupsSection:indexPath.section]) {
        [self didSelectContainerOrAppGroupSectionAtIndexPath:indexPath];
    }
}

- (void)didSelectContainerOrAppGroupSectionAtIndexPath:(NSIndexPath *)indexPath {
    if ([self isContainersSection:indexPath.section]) {
        if (indexPath.row == 0) {
            if (self.appData.bundleURL) {
                [ADHelper openDirectoryAtURL:self.appData.bundleURL fromController:self.dataViewController];
            }
        } else if (indexPath.row == 1) {
            if (self.appData.dataContainerURL) {
                [ADHelper openDirectoryAtURL:self.appData.dataContainerURL fromController:self.dataViewController];
            }
        }
    } else if ([self isAppGroupsSection:indexPath.section]) {
        ADAppDataGroup *group = [self.appData.appGroups objectAtIndex:indexPath.row];
        if (group.url) {
            [ADHelper openDirectoryAtURL:group.url fromController:self.dataViewController];
        }
    }
}

#pragma mark - UITableViewDelegate / Copy Action

- (BOOL)tableView:(UITableView *)tableView shouldShowMenuForRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (BOOL)tableView:(UITableView *)tableView canPerformAction:(SEL)action forRowAtIndexPath:(NSIndexPath *)indexPath withSender:(id)sender {
    return (action == @selector(copy:));
}

- (void)tableView:(UITableView *)tableView performAction:(SEL)action forRowAtIndexPath:(NSIndexPath *)indexPath withSender:(id)sender {
    if (action == @selector(copy:)) {
        if ([self isContainersSection:indexPath.section] || [self isAppGroupsSection:indexPath.section]) {
            UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
            if (cell.detailTextLabel.text) [[UIPasteboard generalPasteboard] setString:cell.detailTextLabel.text];
        }
    }
}

#pragma mark - UITableViewDelegate / Context Menu

- (UIContextMenuConfiguration *)tableView:(UITableView *)tableView contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath point:(CGPoint)point  API_AVAILABLE(ios(13.0)) {
    if ([self isManageSection:indexPath.section]) {
        if (indexPath.row != 0) return nil;
        return [UIContextMenuConfiguration configurationWithIdentifier:indexPath
                                                       previewProvider:nil
                                                        actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> * _Nonnull suggestedActions) {
            NSMutableArray<UIMenuElement *> *actions = [NSMutableArray new];

            // 1) 清理全部缓存
            UIImage *sparkIcon = [ADHelper sfSymbol:@"sparkles" pointSize:20];
            UIAction *cleanAction = [UIAction actionWithTitle:@"清理 app 缓存"
                                                        image:sparkIcon
                                                   identifier:nil
                                                      handler:^(__kindof UIAction * _Nonnull a) {
                [self runGlobalCacheClean];
            }];
            [actions addObject:cleanAction];

            // 2) RootHide 黑名单开关
            ADRoothideManager *rootHide = [ADRoothideManager sharedInstance];
            if ([rootHide isAvailable]) {
                BOOL blacklisted = [rootHide isAppBlacklisted:self.appData.bundleIdentifier];
                NSString *title = blacklisted ? @"移出 RootHide 黑名单" : @"加入 RootHide 黑名单";
                UIImage *icon = [ADHelper sfSymbol:(blacklisted ? @"shield.slash" : @"shield.lefthalf.filled") pointSize:20];
                UIAction *blacklistAction = [UIAction actionWithTitle:title
                                                                image:icon
                                                           identifier:nil
                                                              handler:^(__kindof UIAction * _Nonnull a) {
                    BOOL now = [rootHide isAppBlacklisted:self.appData.bundleIdentifier];
                    BOOL ok = [rootHide setApp:self.appData.bundleIdentifier blacklisted:!now];
                    if (!ok) {
                        [self showConfirmationAlertWithTitle:@"操作失败"
                                                     message:@"无法写入 RootHide 配置，请确认已安装 RootHide。"
                                                confirmTitle:@"好"
                                               confirmStyle:UIAlertActionStyleCancel
                                             confirmHandler:nil];
                    }
                }];
                [actions addObject:blacklistAction];
            }

            // 3) 降级（子菜单切换接口）
            NSArray<NSString *> *sourceNames = [[ADStoreClient sharedInstance] sourceDisplayNames];
            NSInteger current = [ADStoreClient sharedInstance].source;
            NSMutableArray<UIAction *> *sourceActions = [NSMutableArray new];
            for (NSInteger i = 0; i < (NSInteger)sourceNames.count; i++) {
                NSString *title = sourceNames[i];
                if (i == current) title = [title stringByAppendingString:@" ✓"];
                UIAction *action = [UIAction actionWithTitle:title
                                                      image:nil
                                                 identifier:nil
                                                    handler:^(__kindof UIAction * _Nonnull a) {
                    [[ADStoreClient sharedInstance] selectSourceAtIndex:i];
                    [self presentDowngradeList];
                }];
                [sourceActions addObject:action];
            }
            UIImage *downgradeIcon = [ADHelper sfSymbol:@"arrow.down.circle" pointSize:20];
            UIMenu *downgradeMenu = nil;
            if (@available(iOS 15.0, *)) {
                downgradeMenu = [UIMenu menuWithTitle:@"降级版本" image:downgradeIcon identifier:nil options:0 children:sourceActions];
            } else {
                downgradeMenu = [UIMenu menuWithTitle:@"降级版本" children:sourceActions];
            }
            [actions addObject:downgradeMenu];

            // 4) 彻底删除（系统应用不提供）
            if (self.appData.isRemovable) {
                UIImage *trashIcon = [ADHelper sfSymbol:@"trash.fill" pointSize:20];
                UIAction *deleteAction = [UIAction actionWithTitle:@"彻底删除应用"
                                                             image:trashIcon
                                                        identifier:nil
                                                           handler:^(__kindof UIAction * _Nonnull a) {
                    [self confirmUninstallKeepingData:NO];
                }];
                deleteAction.attributes = UIMenuElementAttributesDestructive;
                [actions addObject:deleteAction];
            }

            return [UIMenu menuWithTitle:@"管理" children:actions];
        }];
    }
    if ([self isContainersSection:indexPath.section] || [self isAppGroupsSection:indexPath.section]) {
        UIContextMenuConfiguration *configuration = [UIContextMenuConfiguration configurationWithIdentifier:indexPath
                                                                                            previewProvider:nil
                                                                                             actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> * _Nonnull suggestedActions) {
            NSMutableArray *actions = [NSMutableArray new];
            [actions addObject:[UIAction actionWithTitle:@"在 Filza 中打开" image:nil identifier:@"open-action" handler:^(__kindof UIAction * _Nonnull action) {
                [self didSelectContainerOrAppGroupSectionAtIndexPath:indexPath];
            }]];
            [actions addObject:[UIAction actionWithTitle:@"复制路径" image:nil identifier:@"copy-action" handler:^(__kindof UIAction * _Nonnull action) {
                UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
                if (cell.detailTextLabel.text) [[UIPasteboard generalPasteboard] setString:cell.detailTextLabel.text];
            }]];
            if ([self isAppGroupsSection:indexPath.section]) {
                [actions addObject:[UIAction actionWithTitle:@"复制标识符" image:nil identifier:@"copy-action" handler:^(__kindof UIAction * _Nonnull action) {
                    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
                    if (cell.textLabel.text) [[UIPasteboard generalPasteboard] setString:cell.textLabel.text];
                }]];
            }
            NSString *title = @"";
            if ([self isContainersSection:indexPath.section]) {
                if (indexPath.row == 0) title = @"程序包";
                else if (indexPath.row == 1) title = @"数据目录";
            } else if ([self isAppGroupsSection:indexPath.section]) {
                title = @"App Group";
            }
            return [UIMenu menuWithTitle:title children:actions];
        }];
        return configuration;
    }
    return nil;
}

- (UITargetedPreview *)tableView:(UITableView *)tableView previewForHighlightingContextMenuWithConfiguration:(UIContextMenuConfiguration *)configuration API_AVAILABLE(ios(13.0)) {
    NSIndexPath *indexPath = (NSIndexPath *)[configuration identifier];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    UIPreviewParameters *parameters = [UIPreviewParameters new];
    parameters.backgroundColor = [UIColor clearColor];
    if ([self isAppGroupsSection:indexPath.section]) {
        return [[UITargetedPreview alloc] initWithView:cell parameters:parameters];
    } else {
        return [[UITargetedPreview alloc] initWithView:cell.detailTextLabel parameters:parameters];
    }
}

- (nullable UITargetedPreview *)tableView:(UITableView *)tableView previewForDismissingContextMenuWithConfiguration:(UIContextMenuConfiguration *)configuration API_AVAILABLE(ios(13.0)) {
    return [self tableView:tableView previewForHighlightingContextMenuWithConfiguration:configuration];
}

#pragma mark - Helpers

- (void)showDestructiveConfirmationAlertWithTitle:(NSString *)title message:(NSString *)message confirmTitle:(NSString *)confirmTitle confirmHandler:(void(^)())confirmHandler {
    return [self showConfirmationAlertWithTitle:title message:message confirmTitle:confirmTitle confirmStyle:UIAlertActionStyleDestructive confirmHandler:confirmHandler];
}
- (void)showConfirmationAlertWithTitle:(NSString *)title message:(NSString *)message confirmTitle:(NSString *)confirmTitle confirmStyle:(UIAlertActionStyle)style confirmHandler:(void(^)())confirmHandler {
    UIAlertController *alertController = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alertController addAction:[UIAlertAction actionWithTitle:confirmTitle style:style handler:^(UIAlertAction * _Nonnull action) {
        if (confirmHandler) confirmHandler();
    }]];
    [alertController addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self.dataViewController presentViewController:alertController animated:YES completion:nil];
}

#pragma mark - 降级

- (void)presentSourcePicker {
    ADStoreClient *client = [ADStoreClient sharedInstance];
    NSString *current = [client sourceDisplayName];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"接口" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSInteger i = 0; i < [client sourceDisplayNames].count; i++) {
        NSString *name = [client sourceDisplayNames][i];
        NSString *title = [name isEqualToString:current] ? [NSString stringWithFormat:@"%@ ✓", name] : name;
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            [client selectSourceAtIndex:i];
            [[NSNotificationCenter defaultCenter] postNotificationName:@"com.milkway.apppro.sourcechanged" object:nil];
            [self reloadVisibleCell];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.dataViewController.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.dataViewController.view.bounds), CGRectGetMidY(self.dataViewController.view.bounds), 1, 1);
    [self.dataViewController presentViewController:sheet animated:YES completion:nil];
}

- (void)reloadVisibleCell {
    // 版本管理按钮的副标题跟随当前接口刷新
    [self.dataViewController.tableView reloadData];
}

- (void)presentDowngradeList {
    ADDowngradeViewController *controller = [[ADDowngradeViewController alloc] initWithAppData:self.appData];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:controller];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = nav.sheetPresentationController;
        sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
        sheet.prefersGrabberVisible = YES;
        sheet.preferredCornerRadius = 22;
    }
    [self.dataViewController presentViewController:nav animated:YES completion:nil];
}

#pragma mark - 清理运行中 App 缓存

- (void)runGlobalCacheClean {
    UIViewController *presenter = self.dataViewController.presentingViewController ?: self.dataViewController;

    // 点击即关闭面板菜单
    [self.dataViewController dismiss];

    ADProgressHUD *hud = [[ADProgressHUD alloc] initWithTitle:@"正在清理缓存"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [presenter presentViewController:hud animated:YES completion:^{
            [ADHelper clearCachesOfRunningApplicationsWithProgress:^(NSInteger done, NSInteger total, unsigned long long bytes) {
                CGFloat p = total > 0 ? (CGFloat)done / (CGFloat)total : 1.0;
                [hud updateProgress:p];
                [hud updateText:[ADHelper formattedBytes:bytes]];
            } completion:^(NSInteger count, unsigned long long bytes) {
                [hud updateProgress:1.0];
                [hud updateText:[NSString stringWithFormat:@"%@ · %ld 个", [ADHelper formattedBytes:bytes], (long)count]];
                [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [hud dismissViewControllerAnimated:YES completion:nil];
                });
            }];
        }];
    });
}

#pragma mark - 卸载 / 删除

- (void)confirmUninstallKeepingData:(BOOL)keepData {
    NSString *name = self.appData.name ?: @"该应用";
    NSString *message = keepData ? @"删除应用本体，数据保留。" : @"应用和数据一并删除。";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"删除「%@」？", name]
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"删除" style:UIAlertActionStyleDestructive handler:^(UIAlertAction * _Nonnull action) {
        [self performUninstallKeepingData:keepData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self.dataViewController presentViewController:alert animated:YES completion:nil];
}

- (void)performUninstallKeepingData:(BOOL)keepData {
    [self.appData uninstallAppKeepingData:keepData completion:^(BOOL success) {
        if (!success) {
            [self showConfirmationAlertWithTitle:@"卸载失败" message:@"系统拒绝，TrollStore 应用请在 TrollStore 内卸载。" confirmTitle:@"好" confirmStyle:UIAlertActionStyleCancel confirmHandler:nil];
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self.dataViewController dismiss];
        });
    }];
}

@end