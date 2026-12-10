//
//  PngToJpegWorker.m
//
//  A PNG is converted only if JPEG suits it: it has no transparency, it is not tiny, and as JPEG
//  it gets at most 40% of the size of the PNG. Photos (even black-and-white ones) come out at
//  15-35% of the PNG; text, charts, logos and screenshots stay larger than 50%, often larger than
//  the PNG itself, because JPEG blurs sharp edges and flat colours compress better in PNG.
//

#import "PngToJpegWorker.h"
#import "../Job.h"
#import "../TempFile.h"
#import "../../log.h"
@import ImageIO;

static const double kJpegQuality = 0.9;  // high, the JPEG optimizers then apply the JPEG quality setting
static const double kMaxSizeRatio = 0.4; // JPEG must be at most this much of the PNG
static const size_t kMinPixels = 500 * 500; // smaller images are usually icons and graphics

@implementation PngToJpegWorker

- (NSInteger)settingsIdentifier {
    return 1; // change when the rules above change, to recheck files that were skipped before
}

- (BOOL)makesNonOptimizingModifications {
    return YES; // lossy, and it has to run before the PNG and JPEG tools
}

- (void)run {
    File *input = job.wipInput;
    if (!input || input->fileType != FILETYPE_PNG) {
        return;
    }

    @autoreleasepool {
        NSData *jpeg = [self jpegIfPhoto:input];
        if (!jpeg || [self isCancelled]) {
            return;
        }

        NSString *name = [NSString stringWithFormat:@"ImageOptim.%@.%@.jpg", [self className], [NSUUID UUID].UUIDString];
        NSURL *temp = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
        NSError *err = nil;
        if (![jpeg writeToURL:temp options:0 error:&err]) {
            IOWarn("Can't write %@: %@", temp.path, err);
            return;
        }
        // TempFile deletes the file when it is no longer used
        [job setFileOptimized:[[TempFile alloc] initWithData:jpeg fromPath:temp] toolName:@"PNG→JPEG"];
    }
}

- (nullable NSData *)jpegIfPhoto:(File *)input {
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)input.path, NULL);
    if (!source) {
        return nil;
    }
    NSData *jpeg = nil;
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    if (image) {
        NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
        jpeg = [self jpegFromSource:source image:image properties:properties inputSize:input.byteSize];
        CGImageRelease(image);
    }
    CFRelease(source);
    return jpeg;
}

- (nullable NSData *)jpegFromSource:(CGImageSourceRef)source image:(CGImageRef)image properties:(NSDictionary *)properties inputSize:(NSUInteger)inputSize {
    if (CGImageGetWidth(image) * CGImageGetHeight(image) < kMinPixels) {
        return nil;
    }

    // A rotation stored in the file could be lost when the JPEG tools strip metadata
    NSNumber *orientation = properties[(id)kCGImagePropertyOrientation];
    if (orientation && orientation.intValue != 1) {
        return nil;
    }

    if (![self isOpaque:image]) {
        return nil;
    }

    // Converted to sRGB, so the colours stay right even when the JPEG tools strip the colour profile
    NSDictionary *options = @{
        (id)kCGImageDestinationLossyCompressionQuality : @(kJpegQuality),
        (id)kCGImageDestinationOptimizeColorForSharing : @YES,
    };
    NSData *jpeg = [self encodeImage:nil orSource:source type:@"public.jpeg" options:options];
    if (!jpeg || jpeg.length > inputSize * kMaxSizeRatio) {
        return nil;
    }

    // The PNG could be one saved with little or no compression, which would make even text look
    // like a photo next to it. Compare with the PNG saved properly too.
    NSData *png = [self encodeImage:image orSource:NULL type:@"public.png" options:nil];
    if (!png || jpeg.length > png.length * kMaxSizeRatio) {
        return nil;
    }

    IODebug("Converting photo %@ to JPEG: %lu bytes instead of %lu", job.fileName, (unsigned long)jpeg.length, (unsigned long)inputSize);
    return jpeg;
}

- (BOOL)isOpaque:(CGImageRef)image {
    CGImageAlphaInfo alphaInfo = CGImageGetAlphaInfo(image);
    if (alphaInfo == kCGImageAlphaNone || alphaInfo == kCGImageAlphaNoneSkipLast || alphaInfo == kCGImageAlphaNoneSkipFirst) {
        return YES;
    }

    // Many PNGs have an alpha channel in which every pixel is opaque. Read just the alpha channel.
    const size_t width = CGImageGetWidth(image), height = CGImageGetHeight(image);
    CGContextRef ctx = CGBitmapContextCreate(NULL, width, height, 8, width, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    if (!ctx) {
        return NO;
    }
    CGContextSetBlendMode(ctx, kCGBlendModeCopy);
    CGContextDrawImage(ctx, CGRectMake(0, 0, width, height), image);

    BOOL opaque = YES;
    const uint8_t *alpha = CGBitmapContextGetData(ctx);
    const size_t bytesPerRow = CGBitmapContextGetBytesPerRow(ctx);
    for (size_t y = 0; y < height && opaque; y++) {
        const uint8_t *row = alpha + y * bytesPerRow;
        for (size_t x = 0; x < width; x++) {
            if (row[x] != 255) {
                opaque = NO;
                break;
            }
        }
    }
    CGContextRelease(ctx);
    return opaque;
}

- (nullable NSData *)encodeImage:(nullable CGImageRef)image orSource:(nullable CGImageSourceRef)source type:(NSString *)type options:(nullable NSDictionary *)options {
    NSMutableData *data = [NSMutableData new];
    CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, (__bridge CFStringRef)type, 1, NULL);
    if (!dest) {
        return nil;
    }
    if (source) {
        CGImageDestinationAddImageFromSource(dest, source, 0, (__bridge CFDictionaryRef)options); // keeps metadata
    } else {
        CGImageDestinationAddImage(dest, image, (__bridge CFDictionaryRef)options);
    }
    BOOL ok = CGImageDestinationFinalize(dest);
    CFRelease(dest);
    return ok && data.length ? data : nil;
}

@end
