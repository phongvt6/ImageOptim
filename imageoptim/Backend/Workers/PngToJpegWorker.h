//
//  PngToJpegWorker.h
//
//  Turns photos saved as PNG into JPEG, which is usually 5-7 times smaller for photos.
//  Leaves graphics, text, screenshots and anything with transparency as PNG.
//

#import "Worker.h"

@interface PngToJpegWorker : Worker
/** Lossy minification is on: the JPEG tools will compress the JPEG further */
@property (nonatomic) BOOL lossy;
@end
