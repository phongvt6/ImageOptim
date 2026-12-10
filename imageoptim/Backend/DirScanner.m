//
//  DirScanner.m
//
//  Created by porneL on 30.wrz.07.
//

#import "DirScanner.h"
#import "../FilesController.h"
#import "../log.h"

@implementation DirScanner

@synthesize path;

- (instancetype)initWithPath:(NSURL *)aPath filesController:(FilesController *)q extensions:(NSArray *)theExtensions {
    if (self = [super init]) {
        self.path = aPath;
        filesController = q;
        extensions = theExtensions;
    }
    return self;
}

- (void)main {
    const NSUInteger buffer_capacity = 256;
    NSUInteger buffer_size = 16;
    NSMutableArray *buffer = [NSMutableArray arrayWithCapacity:buffer_capacity];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *keys = @[ NSURLIsDirectoryKey ];

    // Walk folders one at a time in Finder's name order (album2 before album10): the images of a
    // folder first, then its subfolders. Files are optimized in the order they are added, so with
    // thousands of folders they get finished one after another. (Listing a whole tree with
    // enumeratorAtURL gives APFS's own order, which jumps between folders seemingly at random.)
    NSMutableArray<NSURL *> *foldersToScan = [NSMutableArray arrayWithObject:path]; // stack: last is next
    // Path of each of those folders relative to the dropped one. Thousands of folders often hold
    // files with the same names (IMG_0001.jpg), so the list shows "Album/IMG_0001.jpg".
    NSMutableArray<NSString *> *folderNames = [NSMutableArray arrayWithObject:@""];
    NSMutableArray *names = [NSMutableArray arrayWithCapacity:buffer_capacity];
    NSComparator byName = ^NSComparisonResult(NSURL *a, NSURL *b) {
        return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];
    };

    @try {
        while (foldersToScan.count && !self.isCancelled) {
            NSURL *folder = foldersToScan.lastObject;
            NSString *folderName = folderNames.lastObject;
            [foldersToScan removeLastObject];
            [folderNames removeLastObject];

            NSError *err = nil;
            NSArray<NSURL *> *items = [fm contentsOfDirectoryAtURL:folder includingPropertiesForKeys:keys options:0 error:&err];
            if (!items) {
                IOWarn("Can't list %@: %@", folder.path, err);
                continue;
            }

            NSMutableArray<NSURL *> *subfolders = [NSMutableArray new];
            for (NSURL *__strong newPath in [items sortedArrayUsingComparator:byName]) {
                NSNumber *isDirectory = nil;
                [newPath getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:nil];
                if (isDirectory.boolValue) {
                    [subfolders addObject:newPath];
                    continue;
                }
                if (![extensions containsObject:[newPath pathExtension]]) {
                    continue;
                }
                if ([self isTemporarySaveFile:newPath]) {
                    newPath = [self restoreInterruptedSave:newPath];
                    if (!newPath) continue;
                }
                [buffer addObject:newPath];
                [names addObject:folderName.length ? [folderName stringByAppendingPathComponent:newPath.lastPathComponent] : [NSNull null]];
                if ([buffer count] >= buffer_size) {
                    // assuming that previous buffer flushes created some work to do
                    // buffer size can be increased to lower overhead
                    buffer_size = MIN(buffer_capacity, buffer_size * 4);
                    [filesController addURLs:buffer filesOnly:YES displayNames:names];
                    [buffer removeAllObjects];
                    [names removeAllObjects];
                }
            }
            // reversed, so that the first subfolder is scanned next
            for (NSURL *subfolder in subfolders.reverseObjectEnumerator) {
                [foldersToScan addObject:subfolder];
                [folderNames addObject:[folderName stringByAppendingPathComponent:subfolder.lastPathComponent]];
            }
        }

        if ([buffer count]) {
            [filesController addURLs:buffer filesOnly:YES displayNames:names];
        }
    }
    @catch (NSException *ex) {
        IOWarn("DIR worker failed %@", ex);
    }
}

/** While saving, Job moves the original to ".NAME~imageoptim.ext" for a moment */
- (BOOL)isTemporarySaveFile:(NSURL *)url {
    NSString *name = url.lastPathComponent;
    return [name hasPrefix:@"."] && [name.stringByDeletingPathExtension hasSuffix:@"~imageoptim"];
}

/** If a save was interrupted (app killed, crash, power loss) the image may be left only under its
    temporary name. Put it back under its own name. Returns the restored file, or nil to skip it. */
- (NSURL *)restoreInterruptedSave:(NSURL *)tempURL {
    NSString *name = tempURL.lastPathComponent;
    NSString *base = [[name substringFromIndex:1] stringByDeletingPathExtension];
    base = [base substringToIndex:base.length - @"~imageoptim".length];
    if (!base.length) return nil;
    NSURL *originalURL = [[tempURL URLByDeletingLastPathComponent] URLByAppendingPathComponent:[base stringByAppendingPathExtension:tempURL.pathExtension]];

    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:originalURL.path]) {
        return nil; // the image is there, this is just a leftover copy
    }
    NSError *err = nil;
    if (![fm moveItemAtURL:tempURL toURL:originalURL error:&err]) {
        IOWarn("Can't restore %@ from %@: %@", originalURL.path, tempURL.path, err);
        return nil;
    }
    IOWarn("Restored %@ left under a temporary name by an interrupted save", originalURL.path);
    return originalURL;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"Dir %@ (%@)", path, [super description]];
}

@end
