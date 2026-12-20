//
//  ADIPAInstaller.m
//  App Pro
//
//  只认 http(s) 下发的安装包：下载到临时目录 → ADZipArchive 解包 →
//  LSApplicationWorkspace 原地覆盖安装。全程单任务，防止重复点击造成两笔下载。
//

#import "ADIPAInstaller.h"
#import "ADHelper.h"

static NSString *const kADIPADownloadDirectory = @"AppProDownload";
static const unsigned long long kADIPAMaxDownloadBytes = 2ULL * 1024 * 1024 * 1024;

@interface ADIPAInstaller () <NSURLSessionDownloadDelegate>

@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSURLSessionDownloadTask *task;
@property (nonatomic, copy) NSString *installingBundleID;
@property (nonatomic, copy) NSString *targetVersion;
@property (nonatomic, copy) void (^progressBlock)(double);
@property (nonatomic, copy) void (^completionBlock)(BOOL, NSString *);
@property (nonatomic, copy) NSString *downloadedPath;
@property (nonatomic, copy) NSString *failureMessage;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, assign) BOOL finished;

- (void)finish:(BOOL)success message:(NSString *)message;
- (void)reportProgress:(double)value;
@end

@implementation ADIPAInstaller

+ (instancetype)sharedInstance {
    static ADIPAInstaller *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[ADIPAInstaller alloc] init];
    });
    return instance;
}

- (BOOL)isInstalling {
    return self.busy;
}

#pragma mark - 入口

- (void)installIPAFromURL:(NSURL *)url
                 bundleID:(NSString *)bundleID
                  version:(NSString *)version
                 progress:(void (^)(double))progress
               completion:(void (^)(BOOL, NSString *))completion {

    if (![url isKindOfClass:[NSURL class]]) {
        if (completion) completion(NO, @"安装包地址无效（只接受 https）");
        return;
    }
    NSString *scheme = url.scheme.lowercaseString;
    if (![scheme isEqualToString:@"https"]) {
        if (completion) completion(NO, @"安装包地址无效（只接受 https）");
        return;
    }

    @synchronized (self) {
        if (self.busy) {
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(NO, @"上一个安装任务还在进行中，请稍候");
                });
            }
            return;
        }
        self.busy = YES;
    }

    self.installingBundleID = bundleID;
    self.targetVersion = version;
    self.progressBlock = progress;
    self.completionBlock = completion;
    self.downloadedPath = nil;
    self.failureMessage = nil;
    self.finished = NO;

    NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    config.timeoutIntervalForRequest = 30;
    config.timeoutIntervalForResource = 600;
    config.HTTPAdditionalHeaders = @{@"User-Agent": @"AppPro/1.0"};

    // delegateQueue 传 nil → 系统自己开串行队列，不占主线程
    self.session = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:nil];
    self.task = [self.session downloadTaskWithURL:url];
    [self.task resume];
}

- (void)cancel {
    NSURLSessionDownloadTask *task = self.task;
    if (!task) return;
    [task cancel];
    [self finish:NO message:@"已取消"];
}

#pragma mark - 状态收敛

- (void)finish:(BOOL)success message:(NSString *)message {
    @synchronized (self) {
        if (self.finished) return;
        self.finished = YES;
    }

    [self.session invalidateAndCancel];
    self.session = nil;
    self.task = nil;

    void (^completion)(BOOL, NSString *) = self.completionBlock;
    self.completionBlock = nil;
    self.progressBlock = nil;
    self.installingBundleID = nil;
    self.targetVersion = nil;
    self.busy = NO;

    if (completion) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(success, message ?: @"");
        });
    }
}

- (void)reportProgress:(double)value {
    void (^block)(double) = self.progressBlock;
    if (!block) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        block(value);
    });
}

#pragma mark - NSURLSessionDownloadDelegate

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didWriteData:(int64_t)bytesWritten
 totalBytesWritten:(int64_t)totalBytesWritten
totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {

    // 已写字节先查：服务端不给 Content-Length 时 totalBytesExpectedToWrite 为 -1，也要能拦住超大包
    if ((unsigned long long)totalBytesWritten > kADIPAMaxDownloadBytes
        || (totalBytesExpectedToWrite > 0 && (unsigned long long)totalBytesExpectedToWrite > kADIPAMaxDownloadBytes)) {
        self.failureMessage = @"安装包超过 2GB 上限，已取消下载";
        [downloadTask cancel];
        return;
    }
    if (self.failureMessage.length) { [downloadTask cancel]; return; }
    if (totalBytesExpectedToWrite <= 0) {
        [self reportProgress:-1];
        return;
    }
    double fraction = (double)totalBytesWritten / (double)totalBytesExpectedToWrite;
    // 下载只占 0~0.9，剩下的留给解包与安装
    [self reportProgress:MIN(MAX(fraction, 0.0), 1.0) * 0.9];
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
didFinishDownloadingToURL:(NSURL *)location {

    NSHTTPURLResponse *response = (NSHTTPURLResponse *)downloadTask.response;
    if ([response isKindOfClass:[NSHTTPURLResponse class]] && response.statusCode >= 400) {
        self.failureMessage = [NSString stringWithFormat:@"下载失败：HTTP %ld", (long)response.statusCode];
        return;
    }

    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:kADIPADownloadDirectory];
    NSFileManager *manager = [NSFileManager defaultManager];
    [manager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];

    NSString *destination = [directory stringByAppendingPathComponent:
                             [NSString stringWithFormat:@"%@.ipa", [[NSUUID UUID] UUIDString]]];
    [manager removeItemAtPath:destination error:nil];

    NSError *moveError = nil;
    if (![manager moveItemAtURL:location toURL:[NSURL fileURLWithPath:destination] error:&moveError]) {
        self.failureMessage = moveError.localizedDescription.length ? moveError.localizedDescription : @"下载文件转存失败";
        return;
    }

    NSDictionary *attributes = [manager attributesOfItemAtPath:destination error:nil];
    unsigned long long fileSize = [attributes fileSize];
    if (fileSize < 1024) {
        [manager removeItemAtPath:destination error:nil];
        self.failureMessage = @"下载到的文件不是有效的安装包";
        return;
    }
    if (fileSize > kADIPAMaxDownloadBytes) {
        [manager removeItemAtPath:destination error:nil];
        self.failureMessage = @"安装包超过 2GB 上限，已丢弃";
        return;
    }

    self.downloadedPath = destination;
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (error) {
        if (error.code == NSURLErrorCancelled) {
            [self finish:NO message:self.failureMessage.length ? self.failureMessage : @"已取消"];
            return;
        }
        [self finish:NO message:error.localizedDescription.length ? error.localizedDescription : @"下载失败"];
        return;
    }
    if (!self.downloadedPath.length) {
        [self finish:NO message:self.failureMessage.length ? self.failureMessage : @"下载失败"];
        return;
    }

    NSString *path = self.downloadedPath;
    NSString *bundleID = self.installingBundleID;
    NSString *targetVersion = self.targetVersion;
    [self reportProgress:0.95];

    // 解包 + 身份校验 + 安装交给 ADHelper（内部自己切后台/主线程）
    [ADHelper installIPAAtPath:path bundleID:bundleID version:targetVersion completion:^(BOOL success, NSString *message) {
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        if (!success) {
            NSString *detail = message.length ? message : @"安装失败";
            [self finish:NO message:[NSString stringWithFormat:@"%@（%@）", detail, bundleID ?: @""]];
            return;
        }
        [self finish:YES message:message.length ? message : @"已提交安装"];
    }];
}

@end
