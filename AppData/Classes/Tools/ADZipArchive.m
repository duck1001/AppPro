//
//  ADZipArchive.m
//  App Pro
//

#import "ADZipArchive.h"
#import <zlib.h>

#define AD_ZIP_LOCAL_SIG   0x04034b50
#define AD_ZIP_CENTRAL_SIG 0x02014b50
#define AD_ZIP_END_SIG     0x06054b50

static uint16_t ADRead16(const uint8_t *p) { return (uint16_t)(p[0] | (p[1] << 8)); }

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
static uint32_t ADRead32(const uint8_t *p) { return (uint32_t)(p[0] | (p[1] << 8) | (p[2] << 16) | ((uint32_t)p[3] << 24)); }

@implementation ADZipArchive

+ (NSString *)nameForEntry:(NSData *)data offset:(NSUInteger)offset length:(NSUInteger)length {
    if (offset + length > data.length) return nil;
    NSData *sub = [data subdataWithRange:NSMakeRange(offset, length)];
    NSString *name = [[NSString alloc] initWithData:sub encoding:NSUTF8StringEncoding];
    return name;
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
        if (error) *error = [NSError errorWithDomain:@"ADZip" code:1 userInfo:@{NSLocalizedDescriptionKey: @"不是有效的 zip"}];
        return NO;
    }

    // 快速判定：不是 PK 头说明下到的是网页/文本
    const uint8_t *head = data.bytes;
    if (head[0] != 'P' || head[1] != 'K') {
        if (error) *error = [NSError errorWithDomain:@"ADZip" code:5 userInfo:@{NSLocalizedDescriptionKey: @"下载的不是 IPA 文件"}];
        return NO;
    }

    const uint8_t *bytes = data.bytes;
    NSUInteger length = data.length;
    BOOL needsFilter = name.length > 0;

    // 从尾部找 EOCD
    NSInteger eocd = -1;
    NSUInteger searchStart = length > 66000 ? length - 66000 : 0;
    for (NSUInteger i = length - 22; i + 4 <= length && i >= searchStart; i--) {
        if (ADRead32(bytes + i) == AD_ZIP_END_SIG) { eocd = (NSInteger)i; break; }
        if (i == 0) break;
    }
    if (eocd < 0) {
        if (error) *error = [NSError errorWithDomain:@"ADZip" code:2 userInfo:@{NSLocalizedDescriptionKey: @"找不到目录区"}];
        return NO;
    }

    NSUInteger entryCount = ADRead16(bytes + eocd + 10);
    uint32_t centralOffset = ADRead32(bytes + eocd + 16);
    if (centralOffset >= length) {
        if (error) *error = [NSError errorWithDomain:@"ADZip" code:3 userInfo:@{NSLocalizedDescriptionKey: @"目录偏移异常"}];
        return NO;
    }

    NSFileManager *manager = [NSFileManager defaultManager];
    [manager createDirectoryAtPath:destination withIntermediateDirectories:YES attributes:nil error:nil];
    BOOL extractedAny = NO;

    NSUInteger cursor = centralOffset;
    for (NSUInteger i = 0; i < entryCount; i++) {
        if (cursor + 46 > length) break;
        if (ADRead32(bytes + cursor) != AD_ZIP_CENTRAL_SIG) break;

        uint16_t method = ADRead16(bytes + cursor + 10);
        uint32_t expectedCRC = ADRead32(bytes + cursor + 16);
        uint32_t compressedSize = ADRead32(bytes + cursor + 20);
        uint32_t uncompressedSize = ADRead32(bytes + cursor + 24);
        uint16_t nameLength = ADRead16(bytes + cursor + 28);
        uint16_t extraLength = ADRead16(bytes + cursor + 30);
        uint16_t commentLength = ADRead16(bytes + cursor + 32);
        uint32_t localOffset = ADRead32(bytes + cursor + 42);

        NSString *entryName = [self nameForEntry:data offset:cursor + 46 length:nameLength];
        cursor += 46 + nameLength + extraLength + commentLength;

        if (!entryName.length) continue;
        if ([entryName hasPrefix:@"__MACOSX/"] || [entryName hasSuffix:@"/"]) continue;
        if (needsFilter && ![entryName.lastPathComponent isEqualToString:name]) continue;

        if (localOffset + 30 > length) continue;
        if (ADRead32(bytes + localOffset) != AD_ZIP_LOCAL_SIG) continue;

        uint16_t localNameLength = ADRead16(bytes + localOffset + 26);
        uint16_t localExtraLength = ADRead16(bytes + localOffset + 28);
        NSUInteger dataStart = localOffset + 30 + localNameLength + localExtraLength;
        if (dataStart + compressedSize > length) continue;

        NSData *chunk = [data subdataWithRange:NSMakeRange(dataStart, compressedSize)];
        NSData *output = nil;

        if (method == 0) {
            output = chunk;
        } else if (method == 8) {
            // ZIP64 的条目大小写作 0xFFFFFFFF，这里不解析 extra 字段，直接跳过，
            // 免得按 4GB 去 malloc
            if (uncompressedSize == 0xFFFFFFFFu || compressedSize == 0xFFFFFFFFu) continue;

            const NSUInteger kMaxEntrySize = (NSUInteger)1024 * 1024 * 1024;   // 单个文件 1GB 上限
            if (uncompressedSize > kMaxEntrySize) continue;

            NSUInteger capacity = uncompressedSize ?: (NSUInteger)chunk.length * 4;
            if (capacity < 64) capacity = 64;
            NSMutableData *inflated = [NSMutableData dataWithLength:capacity];

            z_stream stream;
            memset(&stream, 0, sizeof(stream));
            if (inflateInit2(&stream, -MAX_WBITS) != Z_OK) continue;
            stream.next_in = (Bytef *)chunk.bytes;
            stream.avail_in = (uInt)chunk.length;
            stream.next_out = (Bytef *)inflated.mutableBytes;
            stream.avail_out = (uInt)inflated.length;

            // 循环解压：输出写满就扩缓冲并把 next_out 挪到新空间，别用一次 inflate(Z_FINISH) 截断
            int status = Z_OK;
            BOOL failed = NO;
            while (YES) {
                status = inflate(&stream, Z_NO_FLUSH);
                if (status == Z_STREAM_END) break;

                if (stream.avail_out == 0) {
                    NSUInteger used = inflated.length - stream.avail_out;
                    if (used >= kMaxEntrySize) { failed = YES; break; }
                    NSUInteger newLength = MIN(inflated.length * 2, kMaxEntrySize);
                    [inflated increaseLengthBy:newLength - inflated.length];
                    stream.next_out = (Bytef *)inflated.mutableBytes + used;
                    stream.avail_out = (uInt)(inflated.length - used);
                    continue;
                }
                if (status == Z_BUF_ERROR) { failed = YES; break; }   // 输入耗尽但流没结束：文件被截断
                if (status != Z_OK) { failed = YES; break; }
            }

            NSUInteger produced = inflated.length - stream.avail_out;
            inflateEnd(&stream);
            if (failed) continue;   // 宁可整条跳过，也不要写半截文件
            inflated.length = produced;
            output = inflated;
        } else {
            continue;
        }

        // CRC 校验：坏包/截断包直接跳过，别把半截 .app 装上去
        if (expectedCRC != 0 && ADCRC32OfData(output) != expectedCRC) {
            continue;
        }

        NSString *target = [destination stringByAppendingPathComponent:entryName].stringByStandardizingPath;
        NSString *root = destination.stringByStandardizingPath;
        if (![target hasPrefix:root]) continue;   // 阻断 ../ 路径穿越

        NSString *parent = [target stringByDeletingLastPathComponent];
        [manager createDirectoryAtPath:parent withIntermediateDirectories:YES attributes:nil error:nil];
        if ([output writeToFile:target atomically:YES]) extractedAny = YES;
    }

    if (!extractedAny && error) {
        *error = [NSError errorWithDomain:@"ADZip" code:4 userInfo:@{NSLocalizedDescriptionKey: @"解包失败"}];
    }
    return extractedAny;
}

@end
