//
//  ADZipArchive.h
//  App Pro
//
//  极简 zip 解包（stored / deflate），不依赖 unzip 二进制
//

#import <Foundation/Foundation.h>

@interface ADZipArchive : NSObject

/// 解压整个 zip 到目录；返回是否成功
+ (BOOL)extractArchiveAtPath:(NSString *)zipPath toDirectory:(NSString *)destination error:(NSError **)error;

/// 只解出匹配后缀的文件（例如 "Info.plist"），用于快速读取元数据
+ (BOOL)extractArchiveAtPath:(NSString *)zipPath
                 toDirectory:(NSString *)destination
                matchingName:(NSString *)name
                       error:(NSError **)error;

@end
