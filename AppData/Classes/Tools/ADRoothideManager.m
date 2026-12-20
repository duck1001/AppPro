//
//  ADRoothideManager.m
//  App Pro
//
//  RootHide 的 jbroot 目录带随机后缀（.jbroot-XXXXXXXX），每次重启都会变。
//  路径优先从插件自身镜像反推（dladdr），目录枚举只作为兜底 —— SpringBoard
//  沙盒下列不出 /var/containers/Bundle/Application 里的 .jbroot-* 条目。
//

#import "ADRoothideManager.h"
#import "ADHelper.h"
#import <notify.h>

@implementation ADRoothideManager

+ (instancetype)sharedInstance {
    static dispatch_once_t once;
    static ADRoothideManager *instance;
    dispatch_once(&once, ^{ instance = [[self alloc] init]; });
    return instance;
}

#pragma mark - 路径

- (NSArray<NSString *> *)candidateRoots {
    NSMutableArray<NSString *> *roots = [NSMutableArray array];

    // 0) 插件自身镜像反推 + 现扫（ADHelper 内部已去重）
    for (NSString *root in [ADHelper jbrootPaths]) {
        if (root.length && ![roots containsObject:root]) [roots addObject:root];
    }

    // 1) /var/mobile/Containers/Shared/AppGroup/.jbroot-*
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *appGroup = @"/var/mobile/Containers/Shared/AppGroup";
    for (NSString *name in [fm contentsOfDirectoryAtPath:appGroup error:nil]) {
        if (![name hasPrefix:@".jbroot-"]) continue;
        NSString *root = [appGroup stringByAppendingPathComponent:name];
        if (![roots containsObject:root]) [roots addObject:root];
    }

    // 2) /var/containers/Bundle/Application/.jbroot-*（部分版本）
    NSString *bundleApps = @"/var/containers/Bundle/Application";
    for (NSString *name in [fm contentsOfDirectoryAtPath:bundleApps error:nil]) {
        if (![name hasPrefix:@".jbroot-"]) continue;
        NSString *root = [bundleApps stringByAppendingPathComponent:name];
        if (![roots containsObject:root]) [roots addObject:root];
    }

    // 3) 环境变量兜底
    NSString *env = NSProcessInfo.processInfo.environment[@"JBROOT"];
    if (env.length && ![roots containsObject:env]) [roots addObject:env];

    return roots;
}

/// RootHide 的配置在不同版本里放过两个位置：真实路径与 jbroot 内
- (NSArray<NSString *> *)configCandidates {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];

    [paths addObject:@"/var/mobile/Library/RootHide/RootHideConfig.plist"];
    for (NSString *root in [self candidateRoots]) {
        [paths addObject:[root stringByAppendingPathComponent:@"var/mobile/Library/RootHide/RootHideConfig.plist"]];
        [paths addObject:[root stringByAppendingPathComponent:@"Library/RootHide/RootHideConfig.plist"]];
    }
    return paths;
}

- (NSString *)configPath {
    for (NSString *path in [self configCandidates]) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:path]) return path;
    }
    return nil;
}

/// 要写入的路径：已有配置就写回原处；没有就找一个 RootHide 目录
- (NSString *)writableConfigPath {
    NSFileManager *fm = [NSFileManager defaultManager];

    NSString *existing = [self configPath];
    if (existing) return existing;

    NSString *realDir = @"/var/mobile/Library/RootHide";
    if ([fm fileExistsAtPath:realDir]) {
        return [realDir stringByAppendingPathComponent:@"RootHideConfig.plist"];
    }

    for (NSString *root in [self candidateRoots]) {
        NSString *dir = [root stringByAppendingPathComponent:@"var/mobile/Library/RootHide"];
        if ([fm fileExistsAtPath:dir]) {
            return [dir stringByAppendingPathComponent:@"RootHideConfig.plist"];
        }
    }

    // 全都找不到说明不是 RootHide 环境，不要凭空造配置
    return nil;
}

- (BOOL)isAvailable {
    // 长按菜单每个图标都会问一次，这里做 10 秒缓存，别每次都扫目录
    static BOOL cached = NO;
    static NSDate *cachedAt = nil;
    NSTimeInterval elapsed = cachedAt ? -[cachedAt timeIntervalSinceNow] : 0;
    if (cachedAt && elapsed < 10) return cached;
    cached = ([self writableConfigPath] != nil);
    cachedAt = [NSDate date];
    return cached;
}

#pragma mark - 读写

- (NSDictionary *)readConfig {
    NSString *path = [self configPath];
    if (!path) return nil;
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:path];
    return [dict isKindOfClass:[NSDictionary class]] ? dict : nil;
}

- (BOOL)isAppBlacklisted:(NSString *)bundleIdentifier {
    if (bundleIdentifier.length == 0) return NO;
    NSDictionary *config = [self readConfig];
    if (![config isKindOfClass:[NSDictionary class]]) return NO;
    NSDictionary *appConfig = config[@"appconfig"];
    if (![appConfig isKindOfClass:[NSDictionary class]]) return NO;
    return [appConfig[bundleIdentifier] boolValue];
}

- (BOOL)setApp:(NSString *)bundleIdentifier blacklisted:(BOOL)blacklisted {
    if (bundleIdentifier.length == 0) return NO;

    @synchronized (self) {
        NSString *path = [self writableConfigPath];
        if (!path) {
            ADLog(@"[AppPro] 找不到 RootHide 配置目录，黑名单不可用");
            return NO;
        }

        NSMutableDictionary *config = [[self readConfig] mutableCopy];
        if (!config) config = [NSMutableDictionary dictionary];
        NSMutableDictionary *appConfig = [config[@"appconfig"] mutableCopy];
        if (!appConfig) appConfig = [NSMutableDictionary dictionary];

        BOOL currently = [appConfig[bundleIdentifier] boolValue];
        if (currently == blacklisted) {
            // 状态已经一致：不写盘，直接算成功
            return YES;
        }
        if (blacklisted) {
            appConfig[bundleIdentifier] = @YES;
        } else {
            [appConfig removeObjectForKey:bundleIdentifier];
        }
        config[@"appconfig"] = appConfig;

        BOOL ok = [config writeToFile:path atomically:YES];
        if (!ok) {
            ADLog(@"[AppPro] 黑名单写入失败 %@ -> %@", bundleIdentifier, blacklisted ? @"加入" : @"移出");
            return NO;
        }
        // 回读一次，确认真的落到磁盘（RootHide 读的是这个文件，写失败就等于没加）
        NSDictionary *written = [NSDictionary dictionaryWithContentsOfFile:path];
        BOOL persisted = [written[@"appconfig"][bundleIdentifier] boolValue];
        ADLog(@"[AppPro] 黑名单 %@ -> %@，回读=%@", bundleIdentifier, blacklisted ? @"加入" : @"移出", persisted ? @"是" : @"否");
        if (persisted != blacklisted) return NO;

        // 让 RootHide 重新读取配置（生效时机仍由 RootHide 决定）
        notify_post("com.roothide.reload");
        return YES;
    }
}

@end
