#import "ADDataViewController.h"
#import "ADRoothideManager.h"
#import "ADProgressHUD.h"

%group SHARED_HOOKS

#pragma mark - Swipe Up on Icon

%hook SBIconImageView

%property (nonatomic, retain) UISwipeGestureRecognizer *adSwipeGestureRecognizer;

- (SBIconImageView *)initWithFrame:(CGRect)arg1 {
    %log;
    SBIconImageView *r = %orig;
    if (![r isKindOfClass:NSClassFromString(@"SBFolderIconImageView")]
        && [r respondsToSelector:@selector(setAdSwipeGestureRecognizer:)]) {
        [[NSNotificationCenter defaultCenter] addObserver:r selector:@selector(appDataPreferencesChanged) name:kAppDataSwipeUpPreferencesChangedNotification object:nil];
        
        // Create Gesture Recognizer
        self.adSwipeGestureRecognizer = [[UISwipeGestureRecognizer alloc] initWithTarget:r action:@selector(appDataDidSwipeUp:)];
        self.adSwipeGestureRecognizer.direction = (UISwipeGestureRecognizerDirectionUp);
        r.userInteractionEnabled = YES;
        
        // Add gesture if enabled
        [self appDataPreferencesChanged];
    }
    return r;
}

%new
- (void)appDataPreferencesChanged {
    if ([ADSettings swipeUpEnabled]) {
        if (![self.gestureRecognizers containsObject:self.adSwipeGestureRecognizer]) {
            [self addGestureRecognizer:self.adSwipeGestureRecognizer];
        }
    } else {
        if ([self.gestureRecognizers containsObject:self.adSwipeGestureRecognizer]) {
            [self removeGestureRecognizer:self.adSwipeGestureRecognizer];
        }
    }
}

%new
- (void)appDataDidSwipeUp:(UIGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateEnded) {
        [ADDataViewController presentControllerFromSBIconImageView:self fromContextMenu:NO];
    }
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

%end

#pragma mark - ForceTouch Menu

%group IOS13_AND_NEWER_HOOKS

%hook SBIconView

- (void)setApplicationShortcutItems:(NSArray *)items {
    @try {
        if ([ADSettings forceTouchMenuEnabled] && [self ad_isSupportedIcon]) {
            NSString *bundleID = [ADHelper bundleIdentifierForIconView:self];
            if (bundleID.length) {
                NSMutableArray *newItems = [NSMutableArray arrayWithArray:items?:@[]];
                NSArray *appProItems = [ADHelper applicationShortcutItemsForBundleIdentifier:bundleID];
                for (NSInteger i = (NSInteger)appProItems.count - 1; i >= 0; i--) {
                    [newItems insertObject:appProItems[i] atIndex:0];
                }
                %orig(newItems);
                return;
            }
        }
    } @catch (NSException *exception) {
        NSLog(@"[AppPro] shortcut inject failed: %@", exception);
    }
    %orig;
}

+ (void)activateShortcut:(SBSApplicationShortcutItem *)item withBundleIdentifier:(NSString *)bundleID forIconView:(SBIconView *)iconView {
    NSLog(@"[AppData]: iconView: %@",iconView);
    if ([item.type isEqualToString:kSBApplicationShortcutItemType]) {
        [ADDataViewController presentControllerFromSBIconView:iconView fromContextMenu:YES];
    } else if ([item.type isEqualToString:kSBApplicationShortcutBlacklistAddType]
               || [item.type isEqualToString:kSBApplicationShortcutBlacklistRemoveType]) {
        BOOL add = [item.type isEqualToString:kSBApplicationShortcutBlacklistAddType];
        ADRoothideManager *manager = [ADRoothideManager sharedInstance];
        [manager setApp:bundleID blacklisted:add];
    } else if ([item.type isEqualToString:kSBApplicationShortcutClearCachesType]) {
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
        [root presentViewController:hud animated:YES completion:^{
            [ADHelper clearCachesOfRunningApplicationsWithProgress:^(NSInteger done, NSInteger total, unsigned long long bytes) {
                [hud updateProgress:(total > 0 ? (CGFloat)done / (CGFloat)total : 1.0)];
                [hud updateText:[ADHelper formattedBytes:bytes]];
            } completion:^(NSInteger count, unsigned long long bytes) {
                [hud updateProgress:1.0];
                [hud updateText:[NSString stringWithFormat:@"%@ · %ld 个", [ADHelper formattedBytes:bytes], (long)count]];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [hud dismissViewControllerAnimated:YES completion:nil];
                });
            }];
        }];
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

%end

%hook SBSApplicationShortcutItem

// iOS 13
- (BOOL)sbh_isSystemShortcut {
    if ([self respondsToSelector:@selector(type)]
        && [self.type respondsToSelector:@selector(isEqualToString:)]
        && ([self.type isEqualToString:kSBApplicationShortcutItemType]
            || [self.type isEqualToString:kSBApplicationShortcutClearCachesType]
            || [self.type isEqualToString:kSBApplicationShortcutBlacklistAddType]
            || [self.type isEqualToString:kSBApplicationShortcutBlacklistRemoveType])) {
        return YES;
    }
    return %orig;
}

// iOS 14
- (NSUInteger)sbh_shortcutSection {
    if ([self respondsToSelector:@selector(type)]
        && [self.type respondsToSelector:@selector(isEqualToString:)]
        && ([self.type isEqualToString:kSBApplicationShortcutItemType]
            || [self.type isEqualToString:kSBApplicationShortcutClearCachesType]
            || [self.type isEqualToString:kSBApplicationShortcutBlacklistAddType]
            || [self.type isEqualToString:kSBApplicationShortcutBlacklistRemoveType])) {
        return 2;
    }
    return %orig;
}

%end

%end


%group IOS12_AND_OLDER_HOOKS

%hook SBUIAppIconForceTouchControllerDataProvider

- (id)applicationShortcutItems {
    if ([ADSettings forceTouchMenuEnabled]) {
        NSArray *originalItems = %orig;
        NSMutableArray *newItems = [NSMutableArray arrayWithArray:originalItems ?: @[]];
        SBSApplicationShortcutItem *shortcutItem = [ADHelper applicationShortcutItem];
        if (shortcutItem) {
            [newItems insertObject:shortcutItem atIndex:0];
        }
        return newItems;
    }
    return %orig;
}

%end

%hook SBUIAppIconForceTouchController

- (void)appIconForceTouchShortcutViewController:(id)arg1 activateApplicationShortcutItem:(SBSApplicationShortcutItem *)item {
    if ([item.type isEqualToString:kSBApplicationShortcutClearCachesType]) {
        [self dismissAnimated:YES withCompletionHandler:nil];
        [ADHelper clearCachesOfRunningApplicationsWithCompletion:^(NSInteger count, NSString *formattedSize) {
        }];
        return;
    }
    if ([item.type isEqualToString:kSBApplicationShortcutItemType]) {
        [self dismissAnimated:YES withCompletionHandler:nil];
        
        SBUIAppIconForceTouchControllerDataProvider* _dataProvider = [self valueForKey:@"_dataProvider"];
        SBIconView *iconView = (SBIconView *)_dataProvider.gestureRecognizer.view;
        
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 0.2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            [ADDataViewController presentControllerFromSBIconView:iconView fromContextMenu:YES];
        });
    } else {
        %orig;
    }
}

%end

%end


%ctor {
    %init(SHARED_HOOKS);
    
    if (@available(iOS 13, *)) {
        %init(IOS13_AND_NEWER_HOOKS);
    } else {
        %init(IOS12_AND_OLDER_HOOKS);
    }
}
