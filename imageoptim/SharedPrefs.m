
#import "SharedPrefs.h"

NSUserDefaults *IOSharedPrefs(void) {
    return [[NSUserDefaults alloc] initWithSuiteName:@"io.github.phongvt6.ImagoOptimPVT.shared"];
}

static void copyToDefs(const NSArray *__nonnull keys, const NSUserDefaults *__nonnull defs, NSUserDefaults *__nonnull shared) {
    for (NSString *key in keys) {
        id val = [defs objectForKey:key];
        id old = [shared objectForKey:key];
        if (val == old || [val isEqual:old]) {
            continue; // unchanged; writing anyway costs a synchronous call to cfprefsd
        }
        if (val) {
            [shared setObject:val forKey:key];
        } else {
            [shared removeObjectForKey:key];
        }
    }
}

void IOSharedPrefsCopy(NSUserDefaults *__nonnull defs) {
    // Whole dictionaryRepresentation is massive, so just copy interesting bits
    const NSArray *keys = @[
        @"AdvPngEnabled", @"AdvPngLevel", @"GifsicleEnabled",
        @"JpegOptimEnabled", @"JpegTranEnabled", @"JpegTranStripAll",
        @"OptiPngEnabled",
        @"PngCrush2Enabled", @"PngOutEnabled",
        @"PngOutRemoveChunks", @"ZopfliEnabled",
        @"PngMinQuality", @"JpegOptimMaxQuality", @"GifQuality",
    ];

    NSUserDefaults *shared = IOSharedPrefs();

    copyToDefs(keys, defs, shared);

    [[NSNotificationCenter defaultCenter] addObserverForName:NSUserDefaultsDidChangeNotification object:defs queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note){
        copyToDefs(keys, defs, shared);
    }];
}
