//
//  ADRoothideManager.m
//  App Pro
//
//  RootHide 的 jbroot 目录带随机后缀（.jbroot-XXXXXXXX），每次重启都会变，
//  所以这里每次操作都重新扫描，不能缓存路径。
//

#import "ADRoothideManager.h"
#import <notify.h>

@implementation ADRoothideManager

+ (instancetype)sharedInstance {
    static dispatch_once_t once;
    static ADRoothideManager *instance;
    dispatch_once(&once, ^{ instance = [[self alloc] init]; });
    return instance;
}

- (NSArray<NSString *> *)candidateRoots {
    NSMutableArray *roots = [NSMutableArray array];

    // 1) /var/mobile/Containers/Shared/AppGroup/.jbroot-*
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *appGroup = @"/var/mobile/Containers/Shared/AppGroup";
    NSArray *entries = [fm contentsOfDirectoryAtPath:appGroup error:nil];
    for (NSString *name in entries) {
        if ([name hasPrefix:@".jbroot-"]) {
            [roots addObject:[appGroup stringByAppendingPathComponent:name]];
        }
    }

    // 2) /var/containers/Bundle/Application/.jbroot-*（部分版本）
    NSString *bundleApps = @"/var/containers/Bundle/Application";
    for (NSString *name in [fm contentsOfDirectoryAtPath:bundleApps error:nil]) {
        if ([name hasPrefix:@".jbroot-"]) {
            [roots addObject:[bundleApps stringByAppendingPathComponent:name]];
        }
    }

    // 3) 环境变量兜底
    NSString *env = NSProcessInfo.processInfo.environment[@"JBROOT"];
    if (env.length) [roots addObject:env];

    return roots;
}

- (NSString *)configPath {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *root in [self candidateRoots]) {
        NSString *path = [root stringByAppendingPathComponent:@"var/mobile/Library/RootHide/RootHideConfig.plist"];
        if ([fm fileExistsAtPath:path]) return path;
    }
    return nil;
}

- (BOOL)isAvailable {
    return [self configPath] != nil;
}

- (NSDictionary *)readConfig {
    NSString *path = [self configPath];
    if (!path) return nil;
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:path];
    if (![dict isKindOfClass:[NSDictionary class]]) dict = nil;
    return dict;
}

- (BOOL)isAppBlacklisted:(NSString *)bundleIdentifier {
    if (bundleIdentifier.length == 0) return NO;
    NSDictionary *config = [self readConfig];
    NSDictionary *appConfig = config[@"appconfig"];
    if (![appConfig isKindOfClass:[NSDictionary class]]) return NO;
    return [appConfig[bundleIdentifier] boolValue];
}

- (BOOL)setApp:(NSString *)bundleIdentifier blacklisted:(BOOL)blacklisted {
    if (bundleIdentifier.length == 0) return NO;
    NSString *path = [self configPath];
    if (!path) return NO;

    NSMutableDictionary *config = [[self readConfig] mutableCopy];
    if (!config) config = [NSMutableDictionary dictionary];
    NSMutableDictionary *appConfig = [config[@"appconfig"] mutableCopy];
    if (!appConfig) appConfig = [NSMutableDictionary dictionary];

    NSNumber *value = [NSNumber numberWithBool:blacklisted];
    BOOL changed = ([appConfig[bundleIdentifier] boolValue] != blacklisted) || (appConfig[bundleIdentifier] == nil);
    if (changed) {
        appConfig[bundleIdentifier] = value;
        // 保持 appconfig 键存在
        config[@"appconfig"] = appConfig;
    }
    if (config[@"appconfig"] == nil) config[@"appconfig"] = appConfig;

    BOOL ok = [config writeToFile:path atomically:YES];
    if (ok) {
        // 让 RootHide 重新读取配置
        notify_post("com.roothide.reload");
    }
    return ok;
}

@end
