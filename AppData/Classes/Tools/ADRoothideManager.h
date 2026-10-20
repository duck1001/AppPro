//
//  ADRoothideManager.h
//  App Pro
//
//  RootHide 黑名单（RootHideConfig.plist）读写
//

#import <Foundation/Foundation.h>

@interface ADRoothideManager : NSObject

+ (instancetype)sharedInstance;

/// RootHide 是否安装（能找到配置目录）
- (BOOL)isAvailable;

/// 是否已加入黑名单
- (BOOL)isAppBlacklisted:(NSString *)bundleIdentifier;

/// 加入 / 移出黑名单；返回是否成功
- (BOOL)setApp:(NSString *)bundleIdentifier blacklisted:(BOOL)blacklisted;

/// 当前解析到的配置路径（调试用）
- (NSString *)configPath;

@end
