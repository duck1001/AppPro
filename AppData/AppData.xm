#import "ADDataViewController.h"
#import "ADRoothideManager.h"
#import "ADProgressHUD.h"
#import <notify.h>

/// 黑名单变化后重建该 App 的快捷菜单（定义在文件末尾）
static void ADRefreshShortcutItemsForBundleID(NSString *bundleID);

/// 我们注入的四种快捷项 type
static BOOL ADIsOwnShortcutType(id type) {
    if (![type isKindOfClass:[NSString class]]) return NO;
    return [type isEqualToString:kSBApplicationShortcutItemType]
        || [type isEqualToString:kSBApplicationShortcutClearCachesType]
        || [type isEqualToString:kSBApplicationShortcutBlacklistAddType]
        || [type isEqualToString:kSBApplicationShortcutBlacklistRemoveType];
}

%group SHARED_HOOKS

#pragma mark - Swipe Up on Icon

%hook SBIconImageView

%property (nonatomic, retain) UISwipeGestureRecognizer *adSwipeGestureRecognizer;

- (SBIconImageView *)initWithFrame:(CGRect)arg1 {
    SBIconImageView *r = %orig;
    if (![r isKindOfClass:NSClassFromString(@"SBFolderIconImageView")]
        && [r respondsToSelector:@selector(setAdSwipeGestureRecognizer:)]
        && !r.adSwipeGestureRecognizer) {
        // 图标视图可能被复用重建，只在第一次装上，避免重复加手势
        // 手势常驻，开关在触发时判断：设置里一改就生效，不用监听通知
        UISwipeGestureRecognizer *gesture = [[UISwipeGestureRecognizer alloc] initWithTarget:r action:@selector(appDataDidSwipeUp:)];
        gesture.direction = UISwipeGestureRecognizerDirectionUp;
        // 不吞图标点击与长按
        gesture.cancelsTouchesInView = NO;
        gesture.delaysTouchesBegan = NO;
        r.adSwipeGestureRecognizer = gesture;
        r.userInteractionEnabled = YES;
        [r addGestureRecognizer:gesture];
    }
    return r;
}

%new
- (void)appDataDidSwipeUp:(UIGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateEnded) return;
    if (![ADSettings swipeUpEnabled]) return;
    [ADDataViewController presentControllerFromSBIconImageView:self fromContextMenu:NO];
}
%end

#pragma mark - Custom App Icon Name

%hook SBApplication

- (NSString *)displayName {
    if ([self respondsToSelector:@selector(bundleIdentifier)]) {
        NSString *customAppName = [ADSettings customAppNameForBundleIdentifier:self.bundleIdentifier];
        return customAppName ? : %orig;
    }
    return %orig;
}

%end

#pragma mark - System Appearance Changed

/// 系统深浅色切换后，把所有 App 的快捷菜单图标按新外观重烘焙一遍
%hook UIWindow

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    %orig;
    if (@available(iOS 13.0, *)) {
        UIUserInterfaceStyle oldStyle = previousTraitCollection ? previousTraitCollection.userInterfaceStyle : UIUserInterfaceStyleUnspecified;
        if (oldStyle == self.traitCollection.userInterfaceStyle) return;
        [ADHelper setInterfaceStyleHint:self.traitCollection.userInterfaceStyle];
        static NSTimeInterval lastStyleRefresh = 0;
        NSTimeInterval now = [NSDate date].timeIntervalSince1970;
        if (now - lastStyleRefresh < 0.4) return;
        lastStyleRefresh = now;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [ADHelper refreshAllApplicationShortcutItems];
        });
    }
}

%end

%end

#pragma mark - ForceTouch Menu

%group IOS13_AND_NEWER_HOOKS

%hook SBIconView

- (void)setApplicationShortcutItems:(NSArray *)items {
    @try {
        // 图标视图所在窗口的 trait 才是真实深浅色，先喂给 ADHelper 再烘焙快捷图标
        if (@available(iOS 13.0, *)) {
            [ADHelper setInterfaceStyleHint:self.traitCollection.userInterfaceStyle];
        }
        if ([self ad_isSupportedIcon]) {
            NSString *bundleID = [ADHelper bundleIdentifierForIconView:self];
            if (bundleID.length) {
                NSMutableArray *newItems = [NSMutableArray arrayWithArray:items?:@[]];
                // 同一个 type 只留一份：刷新过 dynamicApplicationShortcutItems 之后
                // 系统给的数组里可能已经带着我们自己的项，再插就会重复
                NSSet *ownTypes = [NSSet setWithObjects:kSBApplicationShortcutItemType,
                                   kSBApplicationShortcutClearCachesType,
                                   kSBApplicationShortcutBlacklistAddType,
                                   kSBApplicationShortcutBlacklistRemoveType, nil];
                NSIndexSet *duplicates = [newItems indexesOfObjectsPassingTest:^BOOL(id obj, NSUInteger idx, BOOL *stop) {
                    if (![obj respondsToSelector:@selector(type)]) return NO;
                    id type = [obj valueForKey:@"type"];
                    if (![type isKindOfClass:[NSString class]]) return NO;
                    return [ownTypes containsObject:type];
                }];
                if (duplicates.count) [newItems removeObjectsAtIndexes:duplicates];

                NSArray *appProItems = [ADHelper applicationShortcutItemsForBundleIdentifier:bundleID];
                for (NSInteger i = (NSInteger)appProItems.count - 1; i >= 0; i--) {
                    [newItems insertObject:appProItems[i] atIndex:0];
                }
                %orig(newItems);
                return;
            }
        }
    } @catch (NSException *exception) {
        ADLog(@"[AppPro] shortcut inject failed: %@", exception);
    }
    %orig;
}

+ (void)activateShortcut:(SBSApplicationShortcutItem *)item withBundleIdentifier:(NSString *)bundleID forIconView:(SBIconView *)iconView {
    if ([item.type isEqualToString:kSBApplicationShortcutItemType]) {
        // 系统已经把 bundleIdentifier 给过来了，按它开面板，别再从图标视图猜
        [ADDataViewController presentControllerFromSBIconView:iconView bundleIdentifier:bundleID fromContextMenu:YES];
    } else if ([item.type isEqualToString:kSBApplicationShortcutBlacklistAddType]
               || [item.type isEqualToString:kSBApplicationShortcutBlacklistRemoveType]) {
        // 连点会两次写同一个键，加一个 1 秒节流
        static NSTimeInterval lastBlacklistAt = 0;
        NSTimeInterval now = [NSDate date].timeIntervalSince1970;
        if (now - lastBlacklistAt < 1.0) return;
        lastBlacklistAt = now;

        BOOL add = [item.type isEqualToString:kSBApplicationShortcutBlacklistAddType];
        ADRoothideManager *manager = [ADRoothideManager sharedInstance];
        // 加入就加入、移出就移出：只写配置，不碰 App 进程
        BOOL ok = [manager setApp:bundleID blacklisted:add];
        if (ok) {
            // 按新状态重建该 App 的快捷菜单，下次长按显示的就是反向操作
            ADRefreshShortcutItemsForBundleID(bundleID);
        } else {
            ADProgressHUD *hud = [[ADProgressHUD alloc] initWithTitle:@"RootHide 配置写入失败"];
            UIViewController *root = [ADHelper topViewController];
            [root presentViewController:hud animated:YES completion:^{
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [hud dismissViewControllerAnimated:YES completion:nil];
                });
            }];
        }
    } else if ([item.type isEqualToString:kSBApplicationShortcutClearCachesType]) {
        // 连点两次会起两个清理任务
        static NSTimeInterval lastClearAt = 0;
        NSTimeInterval clearNow = [NSDate date].timeIntervalSince1970;
        if (clearNow - lastClearAt < 3.0) return;
        lastClearAt = clearNow;

        ADProgressHUD *hud = [[ADProgressHUD alloc] initWithTitle:@"正在清理缓存"];
        UIViewController *root = nil;
        UIApplication *app = [UIApplication sharedApplication];
        if (@available(iOS 13.0, *)) {
            for (UIScene *scene in app.connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                if (scene.activationState != UISceneActivationStateForegroundActive) continue;
                for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                    if (w.isKeyWindow) { root = w.rootViewController; break; }
                }
                if (root) break;
            }
        }
        if (!root) root = app.keyWindow.rootViewController;
        while (root.presentedViewController) root = root.presentedViewController;

        void (^runClear)(void) = ^{
            [ADHelper clearCachesOfRunningApplicationsWithProgress:^(NSInteger done, NSInteger total, unsigned long long bytes, NSString *appName) {
                [hud updateProgress:(total > 0 ? (CGFloat)done / (CGFloat)total : 1.0)];
                if (appName.length) {
                    [hud updateTitle:appName];
                }
                [hud updateDetail:[NSString stringWithFormat:@"已释放 %@", [ADHelper formattedBytes:bytes]]];
            } completion:^(NSInteger count, unsigned long long bytes) {
                [hud updateProgress:1.0];
                [hud updateTitle:@"清理完成"];
                [hud updateDetail:[NSString stringWithFormat:@"共释放 %@", [ADHelper formattedBytes:bytes]]];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [hud dismissViewControllerAnimated:YES completion:nil];
                });
            }];
        };

        // 没有可 present 的控制器时 completion 不会执行，活还是要干；
        // 长按菜单收起动画期间先等 0.25 秒再弹 HUD
        if (root) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIViewController *top = root;
                while (top.presentedViewController && ![top.presentedViewController isKindOfClass:[ADProgressHUD class]]) {
                    top = top.presentedViewController;
                }
                [top presentViewController:hud animated:YES completion:runClear];
            });
        } else {
            runClear();
        }
    } else {
        %orig;
    }
}

%new
- (BOOL)ad_isSupportedIcon {
    if ([self respondsToSelector:@selector(icon)]) {
        return ![self.icon isKindOfClass:%c(SBFolderIcon)]
            && ![self.icon isKindOfClass:%c(SBWidgetIcon)];
    }
    return YES;
}

/// 黑名单状态变了以后，让该 App 的快捷菜单按新状态重建
static void ADRefreshShortcutItemsForBundleID(NSString *bundleID) {
    if (!bundleID.length) return;
    @try {
        Class controllerClass = NSClassFromString(@"SBApplicationController");
        id controller = [controllerClass respondsToSelector:@selector(sharedInstance)]
            ? [controllerClass performSelector:@selector(sharedInstance)] : nil;
        if (!controller || ![controller respondsToSelector:@selector(applicationWithBundleIdentifier:)]) return;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        id app = [controller performSelector:@selector(applicationWithBundleIdentifier:) withObject:bundleID];
#pragma clang diagnostic pop
        if (!app) return;

        // 只替换属于我们的项，App 自己设的动态快捷项原样保留
        NSArray *existing = nil;
        @try { existing = [app valueForKey:@"dynamicApplicationShortcutItems"]; } @catch (NSException *e) { existing = nil; }
        if (![existing isKindOfClass:[NSArray class]]) existing = @[];
        NSMutableArray *merged = [NSMutableArray array];
        for (id item in existing) {
            id type = nil;
            @try { if ([item respondsToSelector:@selector(type)]) type = [item valueForKey:@"type"]; } @catch (NSException *e) { type = nil; }
            if (ADIsOwnShortcutType(type)) continue;
            [merged addObject:item];
        }
        [merged addObjectsFromArray:[ADHelper applicationShortcutItemsForBundleIdentifier:bundleID]];
        if ([app respondsToSelector:@selector(setDynamicApplicationShortcutItems:)]) {
            [app setValue:[merged copy] forKey:@"dynamicApplicationShortcutItems"];
        }
    } @catch (NSException *exception) {
        ADLog(@"[AppPro] 刷新快捷菜单失败: %@", exception);
    }
}

%end

%end


/// 设置页发来的维护动作：重启桌面 / 重建图标缓存
static void ADSetupMaintenanceNotifications(void) {
    int token = 0;
    notify_register_dispatch(kAppDataMaintenanceRespringNotification, &token, dispatch_get_main_queue(), ^(int __unused t) {
        [ADHelper respring];
    });
    notify_register_dispatch(kAppDataMaintenanceRebuildIconsNotification, &token, dispatch_get_main_queue(), ^(int __unused t) {
        ADProgressHUD *hud = [[ADProgressHUD alloc] initWithTitle:@"重建图标缓存"];
        [hud updateDetail:@"请稍候…"];
        UIViewController *root = [ADHelper topViewController];
        if (root && !root.presentedViewController) {
            [root presentViewController:hud animated:YES completion:^{
                [ADHelper rebuildIconCacheWithCompletion:^(BOOL success) {
                    [hud updateProgress:1.0];
                    [hud updateTitle:success ? @"图标缓存已重建" : @"重建失败"];
                    [hud updateDetail:success ? @"桌面图标已刷新" : @"系统接口不可用"];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        [hud dismissViewControllerAnimated:YES completion:nil];
                    });
                }];
            }];
        } else {
            [ADHelper rebuildIconCacheWithCompletion:nil];
        }
    });
    // 设置页开关变化后，立即按新开关重建所有 App 的 3D Touch 项
    notify_register_dispatch(kAppDataPreferencesChangedDarwinNotification, &token, dispatch_get_main_queue(), ^(int __unused t) {
        [ADHelper refreshAllApplicationShortcutItems];
    });
}

%ctor {
    %init(SHARED_HOOKS);
    %init(IOS13_AND_NEWER_HOOKS);
    ADSetupMaintenanceNotifications();
}
