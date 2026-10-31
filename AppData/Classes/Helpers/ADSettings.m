//
//  ADSettings.m
//  AppData
//
//  Created by Fouad Raheb on 3/29/21.
//

#import "ADSettings.h"
#import <notify.h>

@implementation ADSettings

+ (instancetype)sharedInstance {
    static dispatch_once_t p = 0;
    __strong static ADSettings *_sharedInstance = nil;
    dispatch_once(&p, ^{
        _sharedInstance = [[self alloc] init];
        [_sharedInstance initialize];
    });
    return _sharedInstance;
}

- (void)initialize {
    // Load tweak preferences
    self.userDefaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.milkway.apppro"];
    [self.userDefaults registerDefaults:self.class.defaultsDictionary];

    // 设置 App 与 SpringBoard 是两个进程：写入方 notify_post，本进程收到后重新同步再发本地通知
    __weak typeof(self) weakSelf = self;
    int token = 0;
    notify_register_dispatch(kAppDataPreferencesChangedDarwinNotification, &token, dispatch_get_main_queue(), ^(int __unused t) {
        [weakSelf.userDefaults synchronize];
        CFPreferencesAppSynchronize(CFSTR("com.milkway.apppro"));
        [[NSNotificationCenter defaultCenter] postNotificationName:kAppDataSwipeUpPreferencesChangedNotification object:nil];
        [[NSNotificationCenter defaultCenter] postNotificationName:kAppDataAppearancePreferencesChangedNotification object:nil];
    });
}

+ (void)notifyPreferencesChanged {
    notify_post(kAppDataPreferencesChangedDarwinNotification);
}

+ (NSDictionary *)defaultsDictionary {
    return @{
        kSwipeUpEnabled:            @(YES),
        kForceTouchMenuEnabled:     @(NO),
        kShortcutClearCaches:       @(YES),
        kShortcutRootHide:          @(YES),
        kAppearance:                @(ADAppearanceStyleDark),
        kStoreSource:               @(0),
        kFileManager:               @(ADFileManagerKindFilza),
        kIPADownloadTemplate:       @"",
    };
}

+ (id)objectForKey:(NSString *)key {
    return [[self.sharedInstance userDefaults] objectForKey:key];
}

+ (BOOL)boolForKey:(NSString *)key {
    return [[self.sharedInstance userDefaults] boolForKey:key];
}

+ (NSInteger)integerForKey:(NSString *)key {
    return [[self.sharedInstance userDefaults] integerForKey:key];
}

+ (void)setObject:(id)object forKey:(NSString *)key {
    [[self.sharedInstance userDefaults] setObject:object forKey:key];
    [[self.sharedInstance userDefaults] synchronize];
    [self notifyPreferencesChanged];
}

+ (void)setBool:(BOOL)value forKey:(NSString *)key {
    [self setObject:@(value) forKey:key];
}

+ (void)setInteger:(NSInteger)integer forKey:(NSString *)key {
    [self setObject:@(integer) forKey:key];
}

+ (NSInteger)storeSource {
    // 设置面板与 SpringBoard 是两个进程，这里每次取新实例，避免读到旧缓存
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.milkway.apppro"];
    return [defaults integerForKey:kStoreSource];
}

+ (void)setStoreSource:(NSInteger)source {
    [self setInteger:source forKey:kStoreSource];
}

+ (BOOL)shortcutClearCachesEnabled {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.milkway.apppro"];
    id value = [defaults objectForKey:kShortcutClearCaches];
    return value ? [defaults boolForKey:kShortcutClearCaches] : YES;
}

+ (BOOL)shortcutRootHideEnabled {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.milkway.apppro"];
    id value = [defaults objectForKey:kShortcutRootHide];
    return value ? [defaults boolForKey:kShortcutRootHide] : YES;
}

#pragma mark - File Manager

+ (ADFileManagerKind)fileManager {
    NSInteger value = [self integerForKey:kFileManager];
    return value == ADFileManagerKindFila ? ADFileManagerKindFila : ADFileManagerKindFilza;
}

+ (void)setFileManager:(ADFileManagerKind)kind {
    [self setInteger:kind forKey:kFileManager];
}

+ (NSArray<NSString *> *)fileManagerTitles {
    return @[@"Filza", @"Fila"];
}

+ (NSArray<NSString *> *)fileManagerValues {
    return @[[NSString stringWithFormat:@"%td", (NSInteger)ADFileManagerKindFilza],
             [NSString stringWithFormat:@"%td", (NSInteger)ADFileManagerKindFila]];
}

+ (NSString *)titleForFileManager:(ADFileManagerKind)kind {
    switch (kind) {
        case ADFileManagerKindFila: return @"Fila";
        default: return @"Filza";
    }
}

#pragma mark - IPA Download

+ (NSString *)ipaDownloadTemplate {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.milkway.apppro"];
    NSString *value = [defaults stringForKey:kIPADownloadTemplate];
    return [value isKindOfClass:[NSString class]] ? value : @"";
}

+ (void)setIPADownloadTemplate:(NSString *)templateString {
    NSString *value = [templateString isKindOfClass:[NSString class]] ? [templateString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    [self setObject:(value ?: @"") forKey:kIPADownloadTemplate];
}

#pragma mark - Activation

+ (BOOL)swipeUpEnabled {
    return [self boolForKey:kSwipeUpEnabled];
}

+ (BOOL)forceTouchMenuEnabled {
    return [self boolForKey:kForceTouchMenuEnabled];
}

#pragma mark - Appearance

+ (ADAppearanceStyle)appearanceStyle {
    ADAppearanceStyle currentValue = (ADAppearanceStyle)[self integerForKey:kAppearance];
    if (@available(iOS 13.0, *)) {
        // iOS 13+ 支持自动
    } else if (currentValue == ADAppearanceStyleAutomatic) {
        // 旧系统没有自动外观：返回深色，但不写回偏好（getter 不应该有副作用）
        return ADAppearanceStyleDark;
    }
    return currentValue;
}

+ (NSArray <NSString *> *)appearanceValues {
    if (@available(iOS 13.0, *)) {
        return @[[NSString stringWithFormat:@"%td",ADAppearanceStyleDark], [NSString stringWithFormat:@"%td",ADAppearanceStyleLight], [NSString stringWithFormat:@"%td",ADAppearanceStyleAutomatic]];
    } else {
        return @[[NSString stringWithFormat:@"%td",ADAppearanceStyleDark], [NSString stringWithFormat:@"%td",ADAppearanceStyleLight]];
    }
}

+ (NSArray <NSString *> *)appearanceTitles {
    if (@available(iOS 13.0, *)) {
        return @[[self titleForAppearanceStyle:ADAppearanceStyleDark], [self titleForAppearanceStyle:ADAppearanceStyleLight], [self titleForAppearanceStyle:ADAppearanceStyleAutomatic]];
    } else {
        return @[[self titleForAppearanceStyle:ADAppearanceStyleDark], [self titleForAppearanceStyle:ADAppearanceStyleLight]];
    }
}

+ (NSString *)titleForAppearanceStyle:(ADAppearanceStyle)style {
    switch (style) {
        case ADAppearanceStyleDark: return @"深色";
        case ADAppearanceStyleLight: return @"浅色";
        case ADAppearanceStyleAutomatic: return @"自动";
        default: return @"N/A";
    }
}

#pragma mark - Custom App Names

+ (NSString *)customAppNameForBundleIdentifier:(NSString *)identifier {
    if (!identifier.length) return nil;
    return [[ADSettings.sharedInstance.userDefaults dictionaryForKey:kCustomAppNames] objectForKey:identifier];
}

+ (void)setCustomAppName:(NSString *)name forBundleIdentifier:(NSString *)bundleIdentifier {
    if (!bundleIdentifier) return;

    NSDictionary *dictionary = [ADSettings.sharedInstance.userDefaults dictionaryForKey:kCustomAppNames];
    NSMutableDictionary *mutableDictionary = dictionary ? [dictionary mutableCopy] : [NSMutableDictionary new];
    if (name.length) {
        [mutableDictionary setObject:name forKey:bundleIdentifier];
    } else {
        [mutableDictionary removeObjectForKey:bundleIdentifier];
    }
    [ADSettings.sharedInstance.userDefaults setObject:mutableDictionary forKey:kCustomAppNames];
    [ADSettings.sharedInstance.userDefaults synchronize];
    [self notifyPreferencesChanged];
}

@end
