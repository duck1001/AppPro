//
//  ADIPADownloader.m
//  App Pro
//

#import "ADIPADownloader.h"
#import "ADZipArchive.h"

@implementation ADIPADownloader

+ (NSArray<NSString *> *)candidateURLsForVersion:(ADStoreVersion *)version trackID:(NSString *)trackID {
    if (!version.externalID.length || !trackID.length || [trackID isEqualToString:@"0"]) return @[];
    NSArray<NSString *> *hosts = @[
        @"https://apis.bilin.eu.org",
        @"https://iosdump.apdoilaan.work",
        @"https://app.agzy.cn",
    ];
    NSMutableArray *urls = [NSMutableArray array];
    for (NSString *host in hosts) {
        [urls addObject:[NSString stringWithFormat:@"%@/download/%@/%@", host, trackID, version.externalID]];
    }
    return urls;
}

+ (NSURLSession *)session {
    static NSURLSession *session = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.timeoutIntervalForRequest = 20;
        config.timeoutIntervalForResource = 600;
        session = [NSURLSession sessionWithConfiguration:config];
    });
    return session;
}

+ (void)downloadFirstValidIPAFromURLs:(NSArray<NSString *> *)urls
                           completion:(void (^)(NSString *, NSString *))completion {
    [self attemptURLs:urls index:0 lastError:nil completion:completion];
}

+ (void)attemptURLs:(NSArray<NSString *> *)urls
              index:(NSInteger)index
          lastError:(NSString *)lastError
         completion:(void (^)(NSString *, NSString *))completion {
    if (index >= (NSInteger)urls.count) {
        if (completion) completion(nil, lastError ?: @"全部源无有效 IPA");
        return;
    }

    NSURL *url = [NSURL URLWithString:urls[index]];
    if (!url) {
        [self attemptURLs:urls index:index + 1 lastError:lastError completion:completion];
        return;
    }

    NSURLSessionDownloadTask *task = [[self session] downloadTaskWithURL:url completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        NSString *mime = (response.MIMEType ?: @"").lowercaseString;

        NSString *failure = nil;
        if (error) {
            failure = error.localizedDescription ?: @"网络错误";
        } else if (status >= 400) {
            failure = [NSString stringWithFormat:@"HTTP %ld", (long)status];
        }
        if (failure) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self attemptURLs:urls index:index + 1 lastError:failure completion:completion];
            });
            return;
        }

        // 不信任 MIME：一律落盘后按 ZIP 结构判定
        NSString *target = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"AppProCandidate%ld.ipa", (long)index]];
        NSFileManager *manager = [NSFileManager defaultManager];
        [manager removeItemAtPath:target error:nil];
        NSError *moveError = nil;
        [manager moveItemAtURL:location toURL:[NSURL fileURLWithPath:target] error:&moveError];
        if (moveError) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self attemptURLs:urls index:index + 1 lastError:@"保存失败" completion:completion];
            });
            return;
        }

        // 内容校验：必须能解出 Payload/*.app/Info.plist
        NSString *validateDir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"AppProValidate"];
        [[NSFileManager defaultManager] removeItemAtPath:validateDir error:nil];
        BOOL valid = [ADZipArchive extractArchiveAtPath:target toDirectory:validateDir matchingName:@"Info.plist" error:nil]
                  && [[NSFileManager defaultManager] contentsOfDirectoryAtPath:[validateDir stringByAppendingPathComponent:@"Payload"] error:nil].count > 0;
        [[NSFileManager defaultManager] removeItemAtPath:validateDir error:nil];
        if (!valid) {
            [manager removeItemAtPath:target error:nil];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self attemptURLs:urls index:index + 1 lastError:@"内容不是有效 IPA" completion:completion];
            });
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(target, nil);
        });
    }];
    [task resume];
}

@end
