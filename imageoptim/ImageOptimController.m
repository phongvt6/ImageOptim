#import "ImageOptimController.h"
#import "FilesController.h"
#import "RevealButtonCell.h"
#import "Backend/Job.h"
#import "JobProxy.h"
#import "File.h"
#import "Backend/Workers/Worker.h"
#import "PrefsController.h"
#import "MyTableView.h"
#import "SharedPrefs.h"
#include <mach/mach_host.h>
#include <mach/host_info.h>
#import <Quartz/Quartz.h>

@implementation ImageOptimController

extern int quitWhenDone;

static const char *kIMPreviewPanelContext = "preview";

@synthesize filesController;

- (void)applicationWillFinishLaunching:(NSNotification *)unused {
    if (quitWhenDone) {
        [NSApp hide:self];
    }

    NSMutableDictionary *defs = [NSMutableDictionary dictionaryWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"defaults" ofType:@"plist"]];

    NSUInteger maxTasks = [[NSProcessInfo processInfo] activeProcessorCount];

    defs[@"RunConcurrentFiles"] = @(maxTasks);
    defs[@"RunConcurrentDirscans"] = @((int)ceil((double)maxTasks / 3.9));

    // Use lighter defaults on slower machines
    if (maxTasks <= 4) {
        defs[@"PngOutEnabled"] = @(NO);
        if (maxTasks <= 2) {
            defs[@"PngCrush2Enabled"] = @(NO);
        }
    }

    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    [userDefaults registerDefaults:defs];

    [self initStatusbarWithDefaults:userDefaults];

    IOSharedPrefsCopy(userDefaults);

    [filesController configureWithTableView:tableView];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(observeNotification:) name:kJobQueueFinished object:filesController];

    NSArray *monospaceFontColumns = @[
        fileColumn,
        sizeColumn,
        originalSizeColumn,
        savingsColumn,
        bestToolColumn,
    ];
    for (NSTableColumn *column in monospaceFontColumns) {
        NSFont *font = [NSFont systemFontOfSize:13];
        if ([NSFont respondsToSelector:@selector(monospacedDigitSystemFontOfSize:weight:)]) {
            if (@available(macOS 10.11, *)) {
                font = [NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightRegular];
            } else {
                // Fallback on earlier versions
            }
        }
        [column.dataCell setFont:font];
    }

    [NSApp setServicesProvider:self];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self name:kJobQueueFinished object:filesController];
    [credits removeObserver:self forKeyPath:@"effectiveAppearance"];
}

- (void)handleServices:(NSPasteboard *)pboard
              userData:(NSString *)userData
                 error:(NSString **)error {
    NSArray *paths = [pboard propertyListForType:NSFilenamesPboardType];
    if (paths && [paths count] > 0) {
        [filesController performSelectorInBackground:@selector(addPaths:) withObject:paths];
        return;
    }

    NSURL *url = [pboard propertyListForType:NSPasteboardTypeFileURL];
    if (url) {
        NSArray *urls = @[url];
        [filesController performSelectorInBackground:@selector(addURLs:) withObject:urls];
    }
}

static void appendFormatNameIfLossyEnabled(NSUserDefaults *defs, NSString *name, NSString *key, NSMutableArray *arr) {
    NSInteger q = [defs integerForKey:key];
    if (q > 0 && q < 100) {
        [arr addObject:[NSString stringWithFormat:@"%@ %ld%%", name, q]];
    }
}

- (void)initStatusbarWithDefaults:(NSUserDefaults *)defs {
    [[statusBarLabel cell] setBackgroundStyle:NSBackgroundStyleRaised];

    static BOOL overallAvg = NO;
    static NSString *defaultText;
    defaultText = statusBarLabel.stringValue;
    NSByteCountFormatter *sizeFormatter = [[NSByteCountFormatter alloc] init];

    static NSNumberFormatter *percFormatter, *countFormatter, *progressFormatter;
    percFormatter = [NSNumberFormatter new];
    countFormatter = [NSNumberFormatter new];
    countFormatter.numberStyle = NSNumberFormatterDecimalStyle;
    progressFormatter = [NSNumberFormatter new];
    progressFormatter.numberStyle = NSNumberFormatterPercentStyle;
    progressFormatter.maximumFractionDigits = 0;

    if (quitWhenDone) {
        defaultText = NSLocalizedString(@"ImageOptim will quit when optimizations are complete", @"status bar");
    }

    [percFormatter setMaximumFractionDigits:1];
    [percFormatter setNumberStyle:NSNumberFormatterPercentStyle];

    statusBarUpdateQueue = dispatch_source_create(DISPATCH_SOURCE_TYPE_DATA_OR, 0, 0,
                                                  dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0));
    dispatch_source_set_event_handler(statusBarUpdateQueue, ^{
        NSString *str = defaultText;
        BOOL selectable = NO;
        @synchronized(self->filesController) {
            const IOFileStats stats = [self->filesController currentRunStats];
            const long long bytesTotal = stats.bytesOriginal, optimizedTotal = stats.bytesOptimized;
            const double maxOptimizedFraction = stats.maxSavedFraction;

            if (stats.optimizedFiles > 1 && bytesTotal) {
                const double savedTotal = 1.0 - (double)optimizedTotal / (double)bytesTotal;
                const double savedAvg = stats.savedFractionSum / (double)stats.optimizedFiles;
                if (savedTotal > 0.001) {
                    if (savedTotal * 0.8 > savedAvg) {
                        overallAvg = YES;
                    } else if (savedAvg * 0.8 > savedTotal) {
                        overallAvg = NO;
                    }

                    NSString *fmtStr;
                    double avgNum;
                    if (overallAvg) {
                        fmtStr = NSLocalizedString(@"Saved %@ out of %@. %@ overall (up to %@ per file)", "total ratio, status bar");
                        avgNum = savedTotal;
                    } else {
                        fmtStr = NSLocalizedString(@"Saved %@ out of %@. %@ per file on average (up to %@)", "per file avg, status bar");
                        avgNum = savedAvg;
                    }

                    const long long bytesSaved = bytesTotal - optimizedTotal;

                    str = [NSString stringWithFormat:fmtStr,
                                                     [sizeFormatter stringFromByteCount:bytesSaved],
                                                     [sizeFormatter stringFromByteCount:bytesTotal],
                                                     [percFormatter stringFromNumber:@(avgNum)],
                                                     [percFormatter stringFromNumber:@(maxOptimizedFraction)]];
                    selectable = YES;
                }
            } else if ([defs boolForKey:@"GuetzliEnabled"]) {
                str = @"Warning: Guetzli tool enabled. Optimizations may take a very long time.";
            } else if ([defs boolForKey:@"LossyEnabled"]) {
                NSMutableArray *arr = [NSMutableArray new];
                appendFormatNameIfLossyEnabled(defs, @"JPEG", @"JpegOptimMaxQuality", arr);
                appendFormatNameIfLossyEnabled(defs, @"PNG", @"PngMinQuality", arr);
                appendFormatNameIfLossyEnabled(defs, @"GIF", @"GifQuality", arr);
                if ([arr count]) {
                    str = [NSString stringWithFormat:@"%@ (%@)",
                                                     NSLocalizedString(@"Lossy minification enabled", @"status bar"),
                                                     [arr componentsJoinedByString:@", "]];
                }
            } else if (self->filesController.isBusy) {
                str = @"";
            }

            // How far along: "1,234 of 30,000 files done (4%)", in front of the rest
            if (stats.files > 1) {
                NSString *done = [countFormatter stringFromNumber:@(stats.finishedFiles)];
                NSString *total = [countFormatter stringFromNumber:@(stats.files)];
                NSString *progress;
                if (self->filesController.isScanningFolders) {
                    progress = [NSString stringWithFormat:NSLocalizedString(@"%@ of %@+ files done (still scanning folders)", @"progress while more files are being found, status bar"), done, total];
                } else {
                    // rounded down, so it says 100% only when every file is done
                    const double fraction = (double)(stats.finishedFiles * 100 / stats.files) / 100.0;
                    progress = [NSString stringWithFormat:NSLocalizedString(@"%@ of %@ files done (%@)", @"progress, status bar"), done, total, [progressFormatter stringFromNumber:@(fraction)]];
                }
                str = (str.length && str != defaultText) ? [NSString stringWithFormat:@"%@ · %@", progress, str] : progress;
                selectable = YES;
            }

            // that was also in KVO, but caused deadlocks there. Here it's deferred.
            [self->filesController updateStoppableState];
        }

        dispatch_async(dispatch_get_main_queue(), ^() {
            [self->statusBarLabel setStringValue:str];
            [self->statusBarLabel setSelectable:selectable];
            self->statusBarLabel.toolTip = selectable ? str : nil; // whole text, when the window is too narrow for it
        });
        usleep(100000); // 1/10th of a sec to avoid updating statusbar as fast as possible (100% cpu on the statusbar alone is ridiculous)
    });
    dispatch_resume(statusBarUpdateQueue);

    [filesController addObserver:self forKeyPath:@"isBusy" options:0 context:nil];
    [filesController addObserver:self forKeyPath:@"arrangedObjects.@count" options:0 context:nil];
    [filesController addObserver:self forKeyPath:@"arrangedObjects.@sum.byteSizeOptimized" options:0 context:nil];
    [filesController addObserver:self forKeyPath:@"selectionIndexes" options:0 context:(void *)kIMPreviewPanelContext];

    [self updateStatusBar]; // Initial display

    [[NSNotificationCenter defaultCenter] addObserverForName:NSUserDefaultsDidChangeNotification
                                                      object:defs
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
                                                      [self updateStatusBar];
                                                  }];
}

- (void)updateStatusBar {
    dispatch_source_merge_data(statusBarUpdateQueue, 1);
}

- (void)awakeFromNib {
    if (quitWhenDone) {
        [NSApp hide:self];
    }

    RevealButtonCell *cell = [[tableView tableColumnWithIdentifier:@"filename"] dataCell];
    [cell setInfoButtonAction:@selector(openInFinder:)];
    [cell setTarget:tableView];

    [credits setString:@""];

    // this creates and sets the text for textview
    [self performSelectorInBackground:@selector(loadCreditsHTML:) withObject:nil];
    [credits addObserver:self forKeyPath:@"effectiveAppearance" options:0 context:nil];
}

- (void)loadCreditsHTML:(id)_unused {
    static const char header[] = "<!DOCTYPE html>\
    <meta charset=utf-8>\
    <style>\
    html,body {font:11px/1.5 'Lucida Grande', sans-serif; color: #000; background: transparent; margin:0;}\
    </style>\
    <title>Credits</title>";

    NSMutableData *html = [NSMutableData dataWithBytesNoCopy:(void *)header length:sizeof(header) freeWhenDone:NO];
    NSString*creditsPath = [[NSBundle mainBundle] pathForResource:@"Credits" ofType:@"html"];
    NSData *credits = [NSData dataWithContentsOfFile:creditsPath];
    if (!credits) {
        return;
    }
    [html appendData:credits];
    NSAttributedString *tmpStr = [[NSAttributedString alloc]
              initWithHTML:html
        documentAttributes:nil];

    if (!tmpStr) return;
    dispatch_async(dispatch_get_main_queue(), ^() {
        @try {
            [self->credits setEditable:YES];
            [self->credits insertText:tmpStr replacementRange:NSMakeRange(0, 0)];
            [self->credits setEditable:NO];
            [self adaptCreditsAppearance];
        } @catch (id) { /*nothing*/
        }
    });
}

- (BOOL)isDarkMode {
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 101400
    if (@available(macOS 10.14, *)) {
        NSAppearanceName bestAppearance = [credits.effectiveAppearance bestMatchFromAppearancesWithNames:@[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]];
        return [bestAppearance isEqualToString:NSAppearanceNameDarkAqua];
    }
#endif
    return false;
}

- (void)adaptCreditsAppearance {
    credits.textColor = [self isDarkMode] ? [NSColor whiteColor] : [NSColor blackColor];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    // Defer and coalesce statusbar updates
    dispatch_source_merge_data(statusBarUpdateQueue, 1);

    if (object == credits && [keyPath isEqualToString:@"effectiveAppearance"]) {
        [self adaptCreditsAppearance];
    }

    if (context == kIMPreviewPanelContext) {
        [previewPanel reloadData];
    }
}

- (void)observeNotification:(NSNotification *)notif {
    if (!filesController.isBusy) {
        if (quitWhenDone) {
            [NSApp terminate:self];
        } else if ([[NSUserDefaults standardUserDefaults] boolForKey:@"BounceDock"]) {
            [NSApp requestUserAttention:NSInformationalRequest];
        }
    }
}

// invoked by Dock
- (void)application:(NSApplication *)sender openFiles:(NSArray *)paths {
    [filesController setRow:-1];
    [sender replyToOpenOrPrint:[filesController addPaths:paths] ? NSApplicationDelegateReplySuccess : NSApplicationDelegateReplyFailure];
}

- (IBAction)quickLookAction:(id)sender {
    [tableView performSelector:@selector(quickLook)];
}

- (IBAction)revert:(id)sender {
    [filesController revert];
}

- (IBAction)stop:(id)sender {
    [filesController stopSelected];
}

- (IBAction)startAgain:(id)sender {
    // alt-click on a button (this is used from menu too, but alternative menu item covers that anyway
    BOOL onlyOptimized = !!([[NSApp currentEvent] modifierFlags] & NSEventModifierFlagOption);
    [filesController startAgainOptimized:onlyOptimized];
}

- (IBAction)startAgainOptimized:(id)sender {
    [filesController startAgainOptimized:YES];
}

- (IBAction)clearComplete:(id)sender {
    [filesController clearComplete];
}

- (IBAction)showPrefs:(id)sender {
    if (!prefsController) {
        prefsController = [PrefsController new];
    }
    [prefsController showWindow:self];
}

- (IBAction)showLossyPrefs:(id)sender {
    if (!prefsController) {
        prefsController = [PrefsController new];
    }
    [prefsController showLossySettings:sender];
}

- (IBAction)openApiHomepage:(id)sender {
    [self openURL:@"https://imageoptim.com/app-api"];
}

- (IBAction)openHomepage:(id)sender {
    [self openURL:@"https://imageoptim.com"];
}

- (IBAction)viewSource:(id)sender {
    [self openURL:@"https://imageoptim.com/source"];
}

- (IBAction)openDonationPage:(id)sender {
    [self openURL:@"https://imageoptim.com/donate.html"];
}

- (void)openURL:(NSString *)stringURL {
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:stringURL]];
}

#pragma mark - What's New (CHANGELOG.md)

// HTML for one line of CHANGELOG.md text: **bold**, `code` and [text](url).
static NSString *ChangelogInlineHTML(NSString *text) {
    NSString *s = [[[text stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"]
                    stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"]
                   stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
    static NSArray<NSArray<NSString *> *> *rules;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        rules = @[
            @[@"`([^`]+)`", @"<code>$1</code>"],
            @[@"\\*\\*(.+?)\\*\\*", @"<b>$1</b>"],
            @[@"\\[([^\\]]+)\\]\\(([^)\\s\"]+)\\)", @"<a href=\"$2\">$1</a>"],
        ];
    });
    for (NSArray<NSString *> *rule in rules) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:rule[0] options:0 error:nil];
        s = [re stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:rule[1]];
    }
    return s;
}

// CHANGELOG.md uses only a small part of Markdown: # headings, "- " lists
// (wrapped lines indented), paragraphs and <!-- comments -->. Turn that into HTML.
static NSString *ChangelogHTML(NSString *markdown) {
    NSMutableString *html = [NSMutableString string];
    NSMutableString *paragraph = [NSMutableString string];
    NSMutableString *item = [NSMutableString string];
    __block BOOL inList = NO;
    BOOL inComment = NO;

    void (^flushParagraph)(void) = ^{
        if (paragraph.length) {
            [html appendFormat:@"<p>%@</p>\n", ChangelogInlineHTML(paragraph)];
            [paragraph setString:@""];
        }
    };
    void (^flushItem)(void) = ^{
        if (item.length) {
            [html appendFormat:@"<li>%@</li>\n", ChangelogInlineHTML(item)];
            [item setString:@""];
        }
    };
    void (^closeList)(void) = ^{
        flushItem();
        if (inList) {
            [html appendString:@"</ul>\n"];
            inList = NO;
        }
    };

    for (NSString *rawLine in [markdown componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *line = [rawLine stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (inComment) {
            inComment = ![line containsString:@"-->"];
            continue;
        }
        if ([line hasPrefix:@"<!--"]) {
            inComment = ![line containsString:@"-->"];
            continue;
        }
        if (!line.length) {
            flushParagraph();
            flushItem();
            continue;
        }
        NSUInteger level = 0;
        while (level < line.length && level < 4 && [line characterAtIndex:level] == '#') level++;
        if (level >= 1 && level <= 3 && line.length > level + 1 && [line characterAtIndex:level] == ' ') {
            flushParagraph();
            closeList();
            [html appendFormat:@"<h%lu>%@</h%lu>\n", (unsigned long)level,
                ChangelogInlineHTML([line substringFromIndex:level + 1]), (unsigned long)level];
            continue;
        }
        if ([line hasPrefix:@"- "] || [line hasPrefix:@"* "]) {
            flushParagraph();
            flushItem();
            if (!inList) {
                [html appendString:@"<ul>\n"];
                inList = YES;
            }
            [item setString:[line substringFromIndex:2]];
            continue;
        }
        if (item.length && [rawLine hasPrefix:@" "]) { // wrapped line of a list item
            [item appendFormat:@" %@", line];
            continue;
        }
        closeList();
        if (paragraph.length) [paragraph appendString:@" "];
        [paragraph appendString:line];
    }
    flushParagraph();
    closeList();
    return html;
}

- (IBAction)showChangelog:(id)sender {
    if (!changelogWindow) {
        NSString *path = [[NSBundle mainBundle] pathForResource:@"CHANGELOG" ofType:@"md"];
        NSString *markdown = path ? [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil] : nil;
        if (!markdown) {
            NSBeep();
            return;
        }
        NSString *page = [NSString stringWithFormat:@"<!DOCTYPE html><meta charset=utf-8><style>"
            "body {font: 13px/1.45 -apple-system, 'Helvetica Neue', sans-serif; margin: 0}"
            "h1 {font-size: 20px; margin: 0 0 6px} h2 {font-size: 16px; margin: 20px 0 4px} h3 {font-size: 13px; margin: 14px 0 2px}"
            "p {margin: 0 0 8px} ul {margin: 0 0 8px; padding-left: 18px} li {margin: 0 0 4px}"
            "code {font: 12px Menlo, monospace}"
            "</style>%@", ChangelogHTML(markdown)];
        NSAttributedString *text = [[NSAttributedString alloc] initWithHTML:[page dataUsingEncoding:NSUTF8StringEncoding]
                                                         documentAttributes:nil];
        if (!text) {
            NSBeep();
            return;
        }

        NSScrollView *scrollView = [NSTextView scrollableTextView];
        NSTextView *textView = scrollView.documentView;
        textView.editable = NO;
        textView.textContainerInset = NSMakeSize(18, 16);
        [textView.textStorage setAttributedString:text];
        textView.textColor = NSColor.labelColor; // readable in both light and dark mode

        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 620, 640)
                                                       styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                                 NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                                         backing:NSBackingStoreBuffered
                                                           defer:YES];
        window.title = NSLocalizedString(@"What’s New", @"title of the window that shows CHANGELOG.md");
        window.releasedWhenClosed = NO;
        window.minSize = NSMakeSize(360, 300);
        window.contentView = scrollView;
        [window center];
        [window setFrameAutosaveName:@"Changelog"];
        changelogWindow = window;
    }
    [changelogWindow makeKeyAndOrderFront:sender];
}

- (IBAction)browseForFiles:(id)sender {
    NSOpenPanel *oPanel = [NSOpenPanel openPanel];

    [oPanel setAllowsMultipleSelection:YES];
    [oPanel setCanChooseDirectories:YES];
    [oPanel setResolvesAliases:YES];
    [oPanel setAllowedFileTypes:[filesController fileTypes]];

    [oPanel beginSheetModalForWindow:[tableView window]
                   completionHandler:^(NSInteger returnCode) {
                       if (returnCode == NSModalResponseOK) {
                           NSWindow *myWindow = [self->tableView window];
                           [myWindow setStyleMask:[myWindow styleMask] | NSWindowStyleMaskResizable];
                           [self->filesController setRow:-1];
                           [self->filesController addURLs:oPanel.URLs];
                       }
                   }];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)theApplication {
    return YES;
}

- (void)applicationWillTerminate:(NSNotification *)n {
    [filesController cleanup];
}

- (NSString *)version {
    NSDictionary *info = [[NSBundle mainBundle] infoDictionary];
    NSString *version = info[@"CFBundleShortVersionString"];
    NSString *pvtVersion = info[@"PVTVersion"]; // this fork's own version, see CHANGELOG.md
    return pvtVersion ? [NSString stringWithFormat:@"%@ · PVT %@", version, pvtVersion] : version;
}

// Quick Look panel support
- (BOOL)acceptsPreviewPanelControl:(QLPreviewPanel *)panel;
{
    return YES;
}

- (void)beginPreviewPanelControl:(QLPreviewPanel *)panel {
    // This document is now responsible of the preview panel
    // It is allowed to set the delegate, data source and refresh panel.
    previewPanel = panel;
    panel.delegate = self;
    panel.dataSource = self;
}

- (void)endPreviewPanelControl:(QLPreviewPanel *)panel {
    // This document loses its responsisibility on the preview panel
    // Until the next call to -beginPreviewPanelControl: it must not
    // change the panel's delegate, data source or refresh it.
    previewPanel = nil;
}

// Quick Look panel data source
- (NSInteger)numberOfPreviewItemsInPreviewPanel:(QLPreviewPanel *)panel {
    return [[filesController selectedObjects] count];
}

- (id<QLPreviewItem>)previewPanel:(QLPreviewPanel *)panel previewItemAtIndex:(NSInteger)index {
    return [filesController selectedObjects][index];
}

// Quick Look panel delegate
- (BOOL)previewPanel:(QLPreviewPanel *)panel handleEvent:(NSEvent *)event {
    // redirect all key down events to the table view
    if ([event type] == NSEventTypeKeyDown) {
        [tableView keyDown:event];
        return YES;
    }
    return NO;
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {
    SEL action = [menuItem action];
    if (action == @selector(startAgain:)) {
        return [filesController canStartAgainOptimized:NO];
    } else if (action == @selector(startAgainOptimized:)) {
        return [filesController canStartAgainOptimized:YES];
    } else if (action == @selector(clearComplete:)) {
        return [filesController canClearComplete];
    } else if (action == @selector(revert:)) {
        return [filesController canRevert];
    } else if (action == @selector(stop:)) {
        return [filesController isStoppable];
    }

    return [menuItem isEnabled];
}

// This delegate method provides the rect on screen from which the panel will zoom.
- (NSRect)previewPanel:(QLPreviewPanel *)panel sourceFrameOnScreenForPreviewItem:(id<QLPreviewItem>)item {
    NSInteger index = [[filesController arrangedObjects] indexOfObject:item];
    if (index == NSNotFound) {
        return NSZeroRect;
    }

    NSRect iconRect = [tableView frameOfCellAtColumn:0 row:index];

    // check that the icon rect is visible on screen
    NSRect visibleRect = [tableView visibleRect];

    if (!NSIntersectsRect(visibleRect, iconRect)) {
        return NSZeroRect;
    }

    // convert icon rect to screen coordinates
    iconRect.origin = [tableView convertPoint:iconRect.origin toView:nil];
    iconRect = [tableView.window convertRectToScreen:iconRect];

    return iconRect;
}

@end
