//
//  JpegMetadata.h
//
//  Stripping JPEG metadata must not change how the image looks. Two kinds of metadata do:
//  - the colour profile, unless it is sRGB (which viewers assume when there is none). Without
//    it, the colours of a Display P3 photo from an iPhone look dull.
//  - the rotation. Photos taken upright are often stored sideways with a flag to turn them.
//  This keeps those two, so the tools can strip everything else (EXIF, GPS, camera details…).
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface JpegMetadata : NSObject

/** What of this JPEG's metadata has to survive stripping, or nil if nothing has to */
+ (nullable instancetype)essentialMetadataOfFile:(NSURL *)path;

@property (readonly) int orientation; // 1 = not rotated

/** Puts back into the JPEG what a tool stripped. Returns the new file size, or 0 on failure */
- (NSUInteger)restoreInFile:(NSURL *)path;

@end

NS_ASSUME_NONNULL_END
