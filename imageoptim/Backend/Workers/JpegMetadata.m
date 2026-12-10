//
//  JpegMetadata.m
//

#import "JpegMetadata.h"
#import "../../log.h"
@import ImageIO;

typedef struct {
    BOOL valid;
    BOOL hasExif, hasICC;
    NSUInteger insertAt; // where new segments go: after the JFIF header if there is one
} JpegHeader;

/** Reads the segments before the image data. Collects the ICC profile segments if asked to. */
static JpegHeader readHeader(NSData *data, NSMutableArray<NSData *> *_Nullable iccSegments) {
    JpegHeader h = {0};
    const uint8_t *b = data.bytes;
    const NSUInteger len = data.length;
    if (len < 4 || b[0] != 0xFF || b[1] != 0xD8) {
        return h;
    }
    h.insertAt = 2;
    NSUInteger pos = 2;
    while (pos + 4 <= len && b[pos] == 0xFF) {
        const uint8_t marker = b[pos + 1];
        if (marker == 0xFF) { // padding
            pos++;
            continue;
        }
        if (marker == 0xDA || marker == 0xD9) { // image data starts, or the file ends
            break;
        }
        const NSUInteger segmentLength = ((NSUInteger)b[pos + 2] << 8) | b[pos + 3];
        if (segmentLength < 2 || pos + 2 + segmentLength > len) {
            return h;
        }
        const uint8_t *body = b + pos + 4;
        const NSUInteger bodyLength = segmentLength - 2;
        if (marker == 0xE0 && pos == 2) {
            h.insertAt = pos + 2 + segmentLength;
        } else if (marker == 0xE1 && bodyLength >= 6 && memcmp(body, "Exif\0\0", 6) == 0) {
            h.hasExif = YES;
        } else if (marker == 0xE2 && bodyLength >= 12 && memcmp(body, "ICC_PROFILE\0", 12) == 0) {
            h.hasICC = YES;
            [iccSegments addObject:[data subdataWithRange:NSMakeRange(pos, 2 + segmentLength)]];
        }
        pos += 2 + segmentLength;
    }
    h.valid = YES;
    return h;
}

@implementation JpegMetadata {
    NSArray<NSData *> *iccSegments; // empty if the profile is sRGB
}

@synthesize orientation;

+ (nullable instancetype)essentialMetadataOfFile:(NSURL *)path {
    NSData *data = [NSData dataWithContentsOfURL:path options:NSDataReadingMappedIfSafe error:nil];
    if (!data) {
        return nil;
    }
    NSMutableArray<NSData *> *icc = [NSMutableArray new];
    JpegHeader header = readHeader(data, icc);
    if (!header.valid) {
        return nil;
    }

    int rotation = 1;
    NSString *profileName = nil;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (source) {
        NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
        CFRelease(source);
        int value = [properties[(id)kCGImagePropertyOrientation] intValue];
        if (value >= 2 && value <= 8) {
            rotation = value;
        }
        profileName = properties[(id)kCGImagePropertyProfileName];
    }

    // ImageIO names a profile even for files without one (they are taken as sRGB), so look at the
    // file itself. A profile that can't be identified is kept, to be safe.
    if (!header.hasICC || [profileName rangeOfString:@"sRGB" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        [icc removeAllObjects];
    }

    if (rotation == 1 && icc.count == 0) {
        return nil;
    }
    JpegMetadata *metadata = [self new];
    metadata->orientation = rotation;
    metadata->iccSegments = icc;
    return metadata;
}

/** The smallest Exif block that holds the rotation, and nothing else (36 bytes) */
- (NSData *)exifWithOrientation {
    const uint8_t segment[] = {
        0xFF, 0xE1, 0x00, 0x22,                        // APP1, 34 bytes
        'E', 'x', 'i', 'f', 0, 0,
        'M', 'M', 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08,  // TIFF header, big-endian, first directory at 8
        0x00, 0x01,                                    // 1 entry
        0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, // Orientation, a SHORT, 1 value:
        0x00, (uint8_t)orientation, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00,                        // no more directories
    };
    return [NSData dataWithBytes:segment length:sizeof(segment)];
}

- (NSUInteger)restoreInFile:(NSURL *)path {
    NSData *data = [NSData dataWithContentsOfURL:path];
    if (!data) {
        return 0;
    }
    JpegHeader header = readHeader(data, nil);
    if (!header.valid) {
        IOWarn("Can't read the JPEG header of %@", path.path);
        return 0;
    }

    NSMutableData *missing = [NSMutableData new];
    if (orientation != 1 && !header.hasExif) {
        [missing appendData:[self exifWithOrientation]];
    }
    if (iccSegments.count && !header.hasICC) {
        for (NSData *segment in iccSegments) {
            [missing appendData:segment];
        }
    }
    if (!missing.length) {
        return data.length;
    }

    NSMutableData *restored = [NSMutableData dataWithCapacity:data.length + missing.length];
    [restored appendData:[data subdataWithRange:NSMakeRange(0, header.insertAt)]];
    [restored appendData:missing];
    [restored appendData:[data subdataWithRange:NSMakeRange(header.insertAt, data.length - header.insertAt)]];

    NSError *error = nil;
    if (![restored writeToURL:path options:NSDataWritingAtomic error:&error]) {
        IOWarn("Can't write %@: %@", path.path, error);
        return 0;
    }
    return restored.length;
}

@end
