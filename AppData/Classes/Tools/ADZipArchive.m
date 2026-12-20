//
//  ADZipArchive.m
//  App Pro
//
//  极简 zip 解包（stored / deflate），带 CRC 校验、路径穿越拦截、ZIP64 检测、总量限制。
//

#import "ADZipArchive.h"
#import <zlib.h>
#import <sys/stat.h>

#define AD_ZIP_LOCAL_SIG   0x04034b50
#define AD_ZIP_CENTRAL_SIG 0x02014b50
#define AD_ZIP_END_SIG     0x06054b50

/// 单个文件上限 1GB，整包解压总量上限 4GB，条目上限与 16 位条目计数字段对齐
static const NSUInteger kADZipMaxEntrySize = (NSUInteger)1024 * 1024 * 1024;
static const unsigned long long kADZipMaxTotalSize = 4ULL * 1024 * 1024 * 1024;

static uint16_t ADRead16(const uint8_t *p) { return (uint16_t)(p[0] | (p[1] << 8)); }
static uint32_t ADRead32(const uint8_t *p) { return (uint32_t)(p[0] | (p[1] << 8) | (p[2] << 16) | ((uint32_t)p[3] << 24)); }

static uint32_t ADCRC32OfData(NSData *data) {
    uLong crc = crc32(0L, Z_NULL, 0);
    const Bytef *bytes = (const Bytef *)data.bytes;
    NSUInteger remaining = data.length;
    while (remaining > 0) {
        uInt chunk = (uInt)MIN(remaining, (NSUInteger)(1 << 20));
        crc = crc32(crc, bytes, chunk);
        bytes += chunk;
        remaining -= chunk;
    }
    return (uint32_t)crc;
}

/// 条目名只允许相对路径：不以 / 开头、不含反斜杠、任何一段不是 ".."、不是空段名
static BOOL ADZipEntryNameIsSafe(NSString *entryName) {
    if (![entryName isKindOfClass:[NSString class]] || entryName.length == 0) return NO;
    if ([entryName hasPrefix:@"/"]) return NO;
    if ([entryName rangeOfString:@"\\"].location != NSNotFound) return NO;
    unichar zero = 0;
    if ([entryName rangeOfString:[NSString stringWithCharacters:&zero length:1]].location != NSNotFound) return NO;
    NSArray<NSString *> *components = [entryName componentsSeparatedByString:@"/"];
    for (NSString *component in components) {
        if ([component isEqualToString:@".."]) return NO;
    }
    return YES;
}

static NSError *ADZipError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"ADZip" code:code userInfo:@{NSLocalizedDescriptionKey: message ?: @"解包失败"}];
}

@implementation ADZipArchive

+ (NSString *)nameForEntry:(NSData *)data offset:(NSUInteger)offset length:(NSUInteger)length {
    if (length == 0 || offset > data.length || length > data.length - offset) return nil;
    NSData *sub = [data subdataWithRange:NSMakeRange(offset, length)];
    return [[NSString alloc] initWithData:sub encoding:NSUTF8StringEncoding];
}

+ (BOOL)extractArchiveAtPath:(NSString *)zipPath toDirectory:(NSString *)destination error:(NSError **)error {
    return [self extractArchiveAtPath:zipPath toDirectory:destination matchingName:@"" error:error];
}

+ (BOOL)extractArchiveAtPath:(NSString *)zipPath
                 toDirectory:(NSString *)destination
                matchingName:(NSString *)name
                       error:(NSError **)error {
    NSData *data = [NSData dataWithContentsOfFile:zipPath options:NSDataReadingMappedIfSafe error:nil];
    if (data.length < 22) {
        if (error) *error = ADZipError(1, @"不是有效的 zip");
        return NO;
    }

    // 快速判定：不是 PK 头说明下到的是网页/文本
    const uint8_t *head = data.bytes;
    if (head[0] != 'P' || head[1] != 'K') {
        if (error) *error = ADZipError(5, @"下载的不是 IPA 文件");
        return NO;
    }

    const uint8_t *bytes = data.bytes;
    NSUInteger length = data.length;
    BOOL needsFilter = name.length > 0;

    // 从尾部找 EOCD（最多回扫 64KB 注释）
    NSInteger eocd = -1;
    NSUInteger searchStart = length > 66000 ? length - 66000 : 0;
    for (NSUInteger i = length - 22; i + 4 <= length && i >= searchStart; i--) {
        if (ADRead32(bytes + i) == AD_ZIP_END_SIG) { eocd = (NSInteger)i; break; }
        if (i == 0) break;
    }
    if (eocd < 0) {
        if (error) *error = ADZipError(2, @"找不到目录区");
        return NO;
    }

    uint16_t rawEntryCount = ADRead16(bytes + eocd + 10);
    uint32_t centralOffset = ADRead32(bytes + eocd + 16);
    NSUInteger entryCount = rawEntryCount;

    // ZIP64：条目数 0xFFFF 或中央目录偏移 0xFFFFFFFF，当前解析器不处理，明确报错，别装半截
    if (rawEntryCount == 0xFFFF || centralOffset == 0xFFFFFFFFu) {
        if (error) *error = ADZipError(6, @"该安装包是 ZIP64 格式，当前解包器暂不支持");
        return NO;
    }
    if (centralOffset >= length) {
        if (error) *error = ADZipError(3, @"目录偏移异常");
        return NO;
    }

    NSFileManager *manager = [NSFileManager defaultManager];
    [manager createDirectoryAtPath:destination withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *root = destination.stringByStandardizingPath;
    NSString *rootPrefix = [root hasSuffix:@"/"] ? root : [root stringByAppendingString:@"/"];

    BOOL extractedAny = NO;
    NSUInteger skipped = 0;
    unsigned long long totalBytes = 0;
    NSUInteger skippedUnsupported = 0;
    NSUInteger skippedTraversal = 0;

    NSUInteger cursor = centralOffset;
    BOOL centralTruncated = NO;
    for (NSUInteger i = 0; i < entryCount; i++) {
        if (cursor > length || length - cursor < 46) { centralTruncated = YES; break; }
        if (ADRead32(bytes + cursor) != AD_ZIP_CENTRAL_SIG) { centralTruncated = YES; break; }

        uint16_t method = ADRead16(bytes + cursor + 10);
        uint32_t expectedCRC = ADRead32(bytes + cursor + 16);
        uint32_t compressedSize = ADRead32(bytes + cursor + 20);
        uint32_t uncompressedSize = ADRead32(bytes + cursor + 24);
        uint16_t nameLength = ADRead16(bytes + cursor + 28);
        uint16_t extraLength = ADRead16(bytes + cursor + 30);
        uint16_t commentLength = ADRead16(bytes + cursor + 32);
        uint32_t externalAttributes = ADRead32(bytes + cursor + 38);
        uint32_t localOffset = ADRead32(bytes + cursor + 42);

        if (cursor + 46 > length) break;
        NSString *entryName = [self nameForEntry:data offset:cursor + 46 length:nameLength];
        NSUInteger nextCursor = cursor + 46 + (NSUInteger)nameLength + (NSUInteger)extraLength + (NSUInteger)commentLength;
        if (nextCursor < cursor || nextCursor > length) { centralTruncated = YES; break; }
        cursor = nextCursor;

        if (!entryName.length) { skipped++; continue; }
        if ([entryName hasPrefix:@"__MACOSX/"] || [entryName hasSuffix:@"/"]) continue;
        if (needsFilter && ![entryName.lastPathComponent isEqualToString:name]) continue;

        if (!ADZipEntryNameIsSafe(entryName)) {
            skipped++;
            skippedTraversal++;
            continue;
        }

        if (localOffset == 0xFFFFFFFFu || compressedSize == 0xFFFFFFFFu || uncompressedSize == 0xFFFFFFFFu) {
            skipped++;
            skippedUnsupported++;
            continue;
        }
        if (localOffset > length || length - localOffset < 30) { skipped++; continue; }
        if (ADRead32(bytes + localOffset) != AD_ZIP_LOCAL_SIG) { skipped++; continue; }

        uint16_t localNameLength = ADRead16(bytes + localOffset + 26);
        uint16_t localExtraLength = ADRead16(bytes + localOffset + 28);
        NSUInteger headerEnd = (NSUInteger)localOffset + 30 + (NSUInteger)localNameLength + (NSUInteger)localExtraLength;
        if (headerEnd < (NSUInteger)localOffset || headerEnd > length) { skipped++; continue; }
        if (compressedSize > length - headerEnd) { skipped++; continue; }

        NSData *chunk = [data subdataWithRange:NSMakeRange(headerEnd, compressedSize)];
        NSData *output = nil;

        if (method == 0) {
            if (uncompressedSize != 0 && chunk.length != uncompressedSize) { skipped++; continue; }
            output = chunk;
        } else if (method == 8) {
            if (uncompressedSize > kADZipMaxEntrySize) { skipped++; skippedUnsupported++; continue; }

            NSUInteger capacity = uncompressedSize ?: (NSUInteger)chunk.length * 4;
            if (capacity < 64) capacity = 64;
            capacity = MIN(capacity, kADZipMaxEntrySize);
            NSMutableData *inflated = [NSMutableData dataWithLength:capacity];

            z_stream stream;
            memset(&stream, 0, sizeof(stream));
            if (inflateInit2(&stream, -MAX_WBITS) != Z_OK) { skipped++; continue; }
            stream.next_in = (Bytef *)chunk.bytes;
            stream.avail_in = (uInt)chunk.length;
            stream.next_out = (Bytef *)inflated.mutableBytes;
            stream.avail_out = (uInt)inflated.length;

            int status = Z_OK;
            BOOL failed = NO;
            while (YES) {
                status = inflate(&stream, Z_NO_FLUSH);
                if (status == Z_STREAM_END) break;

                if (stream.avail_out == 0) {
                    NSUInteger used = inflated.length - stream.avail_out;
                    if (used >= kADZipMaxEntrySize) { failed = YES; break; }
                    NSUInteger newLength = MIN(inflated.length * 2, kADZipMaxEntrySize);
                    if (newLength <= inflated.length) { failed = YES; break; }
                    [inflated increaseLengthBy:newLength - inflated.length];
                    stream.next_out = (Bytef *)inflated.mutableBytes + used;
                    stream.avail_out = (uInt)(inflated.length - used);
                    continue;
                }
                if (status == Z_BUF_ERROR) { failed = YES; break; }
                if (status != Z_OK) { failed = YES; break; }
            }

            NSUInteger produced = inflated.length - stream.avail_out;
            inflateEnd(&stream);
            if (failed) { skipped++; continue; }
            if (uncompressedSize != 0 && produced != uncompressedSize) { skipped++; continue; }
            inflated.length = produced;
            output = inflated;
        } else {
            skipped++;
            skippedUnsupported++;
            continue;
        }

        if (totalBytes + (unsigned long long)output.length > kADZipMaxTotalSize) {
            if (error) *error = ADZipError(7, @"安装包解压总量超过 4GB 上限");
            return NO;
        }
        totalBytes += (unsigned long long)output.length;

        // CRC 校验：坏包/截断包整包判失败
        if (expectedCRC != 0 && ADCRC32OfData(output) != expectedCRC) {
            skipped++;
            continue;
        }

        NSString *target = [destination stringByAppendingPathComponent:entryName].stringByStandardizingPath;
        if (![target isEqualToString:root] && ![target hasPrefix:rootPrefix]) {
            skipped++;
            skippedTraversal++;
            continue;
        }

        NSString *parent = [target stringByDeletingLastPathComponent];
        if (parent.length) [manager createDirectoryAtPath:parent withIntermediateDirectories:YES attributes:nil error:nil];
        if ([output writeToFile:target atomically:YES]) {
            mode_t mode = (mode_t)((externalAttributes >> 16) & 0x0FFF);
            if (mode != 0) chmod(target.fileSystemRepresentation, mode);
            extractedAny = YES;
        } else {
            skipped++;
        }
    }

    if (centralTruncated) skipped++;

    if (skipped > 0) {
        if (error) {
            NSString *detail = skippedTraversal ? @"检测到非法路径条目" : (skippedUnsupported ? @"含不支持的压缩条目" : @"部分条目校验失败");
            *error = ADZipError(4, [NSString stringWithFormat:@"解包不完整：跳过 %lu 个条目（%@）", (unsigned long)skipped, detail]);
        }
        return NO;
    }
    if (!extractedAny) {
        if (error) *error = ADZipError(4, @"解包失败");
        return NO;
    }
    return YES;
}

@end
