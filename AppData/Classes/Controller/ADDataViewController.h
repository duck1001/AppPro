//
//  ADDataViewController.h
//  AppData
//
//  Created by Fouad Raheb on 6/29/20.
//

#import <UIKit/UIKit.h>
#import "ADAppData.h"

@interface ADDataViewController : UIViewController

@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UITableView *moreTableView;

@property (nonatomic, strong) ADAppData *appData;

@property (nonatomic, assign) BOOL dockDismissed;

- (instancetype)initWithAppData:(ADAppData *)data;

+ (void)presentControllerFromSBIconView:(SBIconView *)iconView fromContextMenu:(BOOL)contextMenu;

/// 菜单激活时系统直接给了 bundleIdentifier，以它为准
+ (void)presentControllerFromSBIconView:(SBIconView *)iconView
                       bundleIdentifier:(NSString *)bundleIdentifier
                         fromContextMenu:(BOOL)contextMenu;
+ (void)presentControllerFromSBIconImageView:(SBIconImageView *)iconImageView fromContextMenu:(BOOL)contextMenu;

- (void)switchTableViews;

- (void)dismiss;
- (void)dismissAppDataControllerAnimated:(BOOL)animated completion:(void(^)())completion;

+ (BOOL)dismissFloatingDockIfNeededWithCompletion:(void(^)())completion;
+ (void)presentFloatingDockIfNeeded;

/// 该图标当前是否被面板故意隐藏
+ (BOOL)isIconCurrentlyHidden:(UIView *)view;

/// 图标视图 → bundle id（不是图标视图返回 nil）
+ (NSString *)bundleIdentifierForIconView:(UIView *)iconView;

/// 当前被面板藏起来的 App 标识符（nil 表示没有）
+ (NSString *)hiddenBundleIdentifier;
+ (BOOL)isBundleIdentifierHidden:(NSString *)bundleIdentifier;
/// SpringBoard 重建图标视图后重新应用隐藏规则
+ (void)applyIconVisibilityRulesToView:(UIView *)view bundleIdentifier:(NSString *)bundleIdentifier;

@end
