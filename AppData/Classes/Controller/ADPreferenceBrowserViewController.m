//
//  ADPreferenceBrowserViewController.m
//  App Pro
//

#import "ADPreferenceBrowserViewController.h"
#import "ADTerminator.h"
#import <objc/runtime.h>
#include <string.h>

#pragma mark - Preference Editor

@interface ADPreferenceEditorViewController : UITableViewController
@property (nonatomic, copy) NSString *filePath;
@property (nonatomic, copy) NSString *bundleID;
@property (nonatomic, strong) NSMutableDictionary *plist;
@property (nonatomic, strong) NSArray<NSString *> *keys;
@property (nonatomic, assign) NSPropertyListFormat plistFormat;
- (instancetype)initWithFilePath:(NSString *)filePath bundleID:(NSString *)bundleID;
@end

@implementation ADPreferenceEditorViewController

- (instancetype)initWithFilePath:(NSString *)filePath bundleID:(NSString *)bundleID {
    if (self = [super initWithStyle:UITableViewStyleInsetGrouped]) {
        _filePath = [filePath copy];
        _bundleID = [bundleID copy];
        self.title = filePath.lastPathComponent;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = 52;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                                                          target:self
                                                                                          action:@selector(addPreferenceEntry)];

    // 编辑前先强退目标 App，避免它把内存里的旧偏好写回来覆盖修改
    if (self.bundleID.length) {
        SBSApplicationTerminationAssertionRef assertion = SBSApplicationTerminationAssertionCreateWithError(NULL, self.bundleID, 1, NULL);
        if (assertion) SBSApplicationTerminationAssertionInvalidate(assertion);
    }
    [self loadPlist];
}

- (void)loadPlist {
    NSData *data = [NSData dataWithContentsOfFile:self.filePath];
    NSPropertyListFormat format = NSPropertyListXMLFormat_v1_0;
    id root = nil;
    if (data.length) {
        root = [NSPropertyListSerialization propertyListWithData:data
                                                         options:NSPropertyListMutableContainersAndLeaves
                                                          format:&format
                                                           error:nil];
    }
    if ([root isKindOfClass:[NSDictionary class]]) {
        self.plist = [root mutableCopy];
        self.plistFormat = format;
        self.keys = [[self.plist allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    } else {
        self.plist = nil;
        self.keys = @[];
    }
    [self.tableView reloadData];
}

- (NSString *)displayValueForObject:(id)value {
    if (!value) return @"—";
    if ([value isKindOfClass:[NSString class]]) return value;
    if ([value isKindOfClass:[NSNumber class]]) {
        if (CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) {
            return [value boolValue] ? @"YES" : @"NO";
        }
        return [value stringValue];
    }
    if ([value isKindOfClass:[NSArray class]]) {
        return [NSString stringWithFormat:@"Array (%lu)", (unsigned long)[value count]];
    }
    if ([value isKindOfClass:[NSDictionary class]]) {
        return [NSString stringWithFormat:@"Dictionary (%lu)", (unsigned long)[value count]];
    }
    return [value description];
}

- (BOOL)isBooleanNumber:(id)value {
    return [value isKindOfClass:[NSNumber class]] && CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.plist ? (NSInteger)self.keys.count : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.filePath.lastPathComponent;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (!self.plist) return @"读取失败：文件不是字典类型的 plist。";
    return @"点键值编辑：布尔项点一下直接切换，数字/字符串弹窗修改，数组与字典只读可复制；左滑删除，右上角 + 新增字符串项。修改前已强退该 App，原文件自动备份到 /var/mobile/Documents/AppPro/PreferenceBackups。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PrefCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"PrefCell"];
        cell.detailTextLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
        cell.textLabel.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightRegular];
    }
    if (!self.plist) {
        cell.textLabel.text = @"不是字典类型的 plist";
        cell.detailTextLabel.text = @"";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryType = UITableViewCellAccessoryNone;
        return cell;
    }
    NSString *key = self.keys[indexPath.row];
    id value = self.plist[key];
    cell.textLabel.text = key;
    cell.detailTextLabel.text = [self displayValueForObject:value];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessoryType = [value isKindOfClass:[NSArray class]] || [value isKindOfClass:[NSDictionary class]]
        ? UITableViewCellAccessoryDetailDisclosureButton : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!self.plist) return;
    NSString *key = self.keys[indexPath.row];
    id value = self.plist[key];

    if ([self isBooleanNumber:value]) {
        self.plist[key] = @(![value boolValue]);
        if ([self savePlist]) [self.tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
        return;
    }

    if ([value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSNumber class]]) {
        BOOL isNumber = [value isKindOfClass:[NSNumber class]];
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:key
                                                                       message:(isNumber ? @"修改数值" : @"修改字符串")
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
            textField.text = [self displayValueForObject:value];
            textField.autocorrectionType = UITextAutocorrectionTypeNo;
            textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
            textField.clearButtonMode = UITextFieldViewModeAlways;
        }];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            NSString *text = alert.textFields.firstObject.text ?: @"";
            if (isNumber) {
                const char *type = [value objCType];
                if (type && (strcmp(type, @encode(double)) == 0 || strcmp(type, @encode(float)) == 0)) {
                    self.plist[key] = @([text doubleValue]);
                } else {
                    self.plist[key] = @([text longLongValue]);
                }
            } else {
                self.plist[key] = text;
            }
            if ([self savePlist]) [self.tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }

    // 数组 / 字典：只读展示，支持复制
    NSString *description = [value description] ?: @"";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:key message:description preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"复制" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [[UIPasteboard generalPasteboard] setString:description];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView accessoryButtonTappedForRowWithIndexPath:(NSIndexPath *)indexPath {
    [self tableView:tableView didSelectRowAtIndexPath:indexPath];
}

- (void)addPreferenceEntry {
    if (!self.plist) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"新增偏好项" message:@"写入字符串类型；同名键会被覆盖" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = @"键名";
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
        textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = @"值（字符串）";
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"添加" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *key = alert.textFields.firstObject.text ?: @"";
        NSString *value = alert.textFields.lastObject.text ?: @"";
        if (!key.length) return;
        self.plist[key] = value;
        if ([self savePlist]) {
            self.keys = [[self.plist allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
            [self.tableView reloadData];
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return self.plist != nil;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete || !self.plist) return;
    NSString *key = self.keys[indexPath.row];
    [self.plist removeObjectForKey:key];
    if ([self savePlist]) {
        self.keys = [[self.plist allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    }
}

#pragma mark - 保存 + 备份

- (BOOL)savePlist {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSError *error = nil;

    // 1) 备份原文件
    NSString *backupDir = [NSString stringWithFormat:@"/var/mobile/Documents/AppPro/PreferenceBackups/%@", self.bundleID ?: @"unknown"];
    [fm createDirectoryAtPath:backupDir withIntermediateDirectories:YES attributes:nil error:nil];
    if ([fm fileExistsAtPath:self.filePath]) {
        NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"yyyyMMdd-HHmmss";
        NSString *stamp = [formatter stringFromDate:[NSDate date]];
        NSString *backupPath = [backupDir stringByAppendingPathComponent:
                                [NSString stringWithFormat:@"%@-%@.plist", self.filePath.lastPathComponent, stamp]];
        if (![fm fileExistsAtPath:backupPath]) {
            [fm copyItemAtPath:self.filePath toPath:backupPath error:NULL];
        }
    }

    // 2) 按原格式写回
    NSPropertyListFormat format = self.plistFormat ? self.plistFormat : NSPropertyListXMLFormat_v1_0;
    NSData *out = [NSPropertyListSerialization dataWithPropertyList:self.plist format:format options:0 error:&error];
    if (!out || ![out writeToFile:self.filePath atomically:YES]) {
        NSString *message = error.localizedDescription.length ? error.localizedDescription : @"写入失败，检查文件权限";
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"保存失败" message:message preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return NO;
    }
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    ADLog(@"[AppPro] 偏好已保存 %@", self.filePath);
    return YES;
}

@end

#pragma mark - Preference Browser

@interface ADPreferenceBrowserViewController ()
@property (nonatomic, strong) ADAppData *appData;
@property (nonatomic, copy) NSString *prefsDirectory;
@property (nonatomic, strong) NSArray<NSString *> *files;
@end

@implementation ADPreferenceBrowserViewController

- (instancetype)initWithAppData:(ADAppData *)appData {
    if (self = [super initWithStyle:UITableViewStyleInsetGrouped]) {
        _appData = appData;
        self.title = @"偏好文件";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = 52;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                                          target:self
                                                                                          action:@selector(close)];
    [self loadFiles];
}

- (void)close {
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

- (void)loadFiles {
    NSString *dataPath = self.appData.dataContainerURL.path;
    self.prefsDirectory = dataPath.length ? [dataPath stringByAppendingPathComponent:@"Library/Preferences"] : nil;
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    if (self.prefsDirectory.length) {
        NSArray<NSString *> *contents = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:self.prefsDirectory error:nil];
        for (NSString *name in contents) {
            if ([[name.pathExtension lowercaseString] isEqualToString:@"plist"]) [files addObject:name];
        }
    }
    [files sortUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    self.files = files;
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.files.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.appData.bundleIdentifier ?: @"Library/Preferences";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (!self.files.count) {
        return @"这个 App 的数据容器里没有 Library/Preferences 或没有 plist 文件。";
    }
    return @"点文件查看 / 编辑键值。修改前会自动强退该 App 并备份原文件到 /var/mobile/Documents/AppPro/PreferenceBackups。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PrefFileCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"PrefFileCell"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.textLabel.font = [UIFont systemFontOfSize:15];
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
    }
    NSString *name = self.files[indexPath.row];
    NSString *path = [self.prefsDirectory stringByAppendingPathComponent:name];
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
    unsigned long long size = [[attrs objectForKey:NSFileSize] unsignedLongLongValue];
    cell.textLabel.text = name;
    cell.detailTextLabel.text = [NSByteCountFormatter stringFromByteCount:(long long)size countStyle:NSByteCountFormatterCountStyleFile];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *name = self.files[indexPath.row];
    NSString *path = [self.prefsDirectory stringByAppendingPathComponent:name];
    ADPreferenceEditorViewController *editor = [[ADPreferenceEditorViewController alloc] initWithFilePath:path bundleID:self.appData.bundleIdentifier];
    [self.navigationController pushViewController:editor animated:YES];
}

@end
