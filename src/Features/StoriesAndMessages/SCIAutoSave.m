#import "SCIAutoSave.h"
#import "../Vault/SCIVault.h"
#import "../SCIRuntimeHelpers.h"
#import "../../Utils.h"

static NSString * const kDoneKeysDefaults = @"autosave_done_keys";
static const NSUInteger kMaxDoneKeys = 600;
static const NSInteger kStableTicksNeeded = 2;   // ~2 seconds on screen before saving
static const NSInteger kIdleTicksBeforeStop = 4;
static const NSInteger kMaxAttempts = 3;

@interface SCIAutoSave ()
@end

@implementation SCIAutoSave

// MARK: - State

static NSHashTable<UIView *> *trackedStoryViews;
static __weak UIViewController *directViewer;
static NSTimer *watchTimer;
static NSInteger idleTicks = 0;

static NSMutableOrderedSet<NSString *> *doneKeys;          // persisted
static NSMutableSet<NSString *> *inflightKeys;
static NSMutableDictionary<NSString *, NSNumber *> *stableTicks;
static NSMutableDictionary<NSString *, NSNumber *> *attempts;

+ (void)ensureState {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        trackedStoryViews = [NSHashTable weakObjectsHashTable];
        inflightKeys = [NSMutableSet set];
        stableTicks = [NSMutableDictionary dictionary];
        attempts = [NSMutableDictionary dictionary];

        NSArray *stored = [[NSUserDefaults standardUserDefaults] arrayForKey:kDoneKeysDefaults];
        doneKeys = [NSMutableOrderedSet orderedSetWithArray:([stored isKindOfClass:[NSArray class]] ? stored : @[])];
    });
}

+ (void)persistDoneKeys {
    while (doneKeys.count > kMaxDoneKeys) {
        [doneKeys removeObjectAtIndex:0];
    }
    [[NSUserDefaults standardUserDefaults] setObject:doneKeys.array forKey:kDoneKeysDefaults];
}

+ (void)resetHistory {
    [self ensureState];

    @synchronized (self) {
        [doneKeys removeAllObjects];
        [attempts removeAllObjects];
        [self persistDoneKeys];
    }
}

// MARK: - Public entry points

+ (void)trackStoryView:(UIView *)view {
    if (![SCIUtils getBoolPref:@"autosave_stories"]) return;
    if (!view) return;

    [self ensureState];
    [trackedStoryViews addObject:view];
    [self startTimerIfNeeded];
}

+ (void)directViewerDidAppear:(UIViewController *)viewer {
    if (![SCIUtils getBoolPref:@"autosave_view_once"]) return;

    [self ensureState];
    directViewer = viewer;
    [self startTimerIfNeeded];
}

+ (void)directViewerDidDisappear:(UIViewController *)viewer {
    if (directViewer == viewer) {
        directViewer = nil;
    }
}

// MARK: - Timer

+ (void)startTimerIfNeeded {
    if (watchTimer) return;

    idleTicks = 0;
    watchTimer = [NSTimer timerWithTimeInterval:1.0 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:watchTimer forMode:NSRunLoopCommonModes];
}

+ (void)stopTimer {
    [watchTimer invalidate];
    watchTimer = nil;
    [stableTicks removeAllObjects];
}

+ (void)tick:(NSTimer *)timer {
    // Both options off: nothing to watch
    BOOL storiesOn = [SCIUtils getBoolPref:@"autosave_stories"];
    BOOL directOn = [SCIUtils getBoolPref:@"autosave_view_once"];
    if (!storiesOn && !directOn) {
        [self stopTimer];
        return;
    }

    // Only while the app is in the foreground
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive) {
        return;
    }

    NSMutableSet<NSString *> *seenThisTick = [NSMutableSet set];
    BOOL foundVisible = NO;

    if (storiesOn) {
        for (UIView *view in trackedStoryViews.allObjects) {
            if (![self viewIsOnScreen:view]) continue;

            NSURL *url = nil;
            BOOL isVideo = NO;
            [self mediaURLForStoryView:view url:&url isVideo:&isVideo];
            if (!url) continue;

            foundVisible = YES;
            [self noteVisibleURL:url isVideo:isVideo seen:seenThisTick];
        }
    }

    UIViewController *viewer = directViewer;
    if (directOn && viewer && viewer.isViewLoaded && viewer.view.window) {
        NSURL *url = nil;
        BOOL isVideo = NO;
        [self mediaURLForDirectViewer:viewer url:&url isVideo:&isVideo];

        if (url) {
            foundVisible = YES;
            [self noteVisibleURL:url isVideo:isVideo seen:seenThisTick];
        }
    }

    // Reset the counter of everything that was not visible in this tick
    for (NSString *key in stableTicks.allKeys) {
        if (![seenThisTick containsObject:key]) {
            [stableTicks removeObjectForKey:key];
        }
    }

    idleTicks = foundVisible ? 0 : idleTicks + 1;
    if (idleTicks >= kIdleTicksBeforeStop) {
        [self stopTimer];
    }
}

+ (void)noteVisibleURL:(NSURL *)url isVideo:(BOOL)isVideo seen:(NSMutableSet<NSString *> *)seen {
    NSString *key = [self keyForURL:url];
    if (key.length == 0) return;

    [seen addObject:key];

    @synchronized (self) {
        if ([doneKeys containsObject:key] || [inflightKeys containsObject:key]) return;
        if (attempts[key].integerValue >= kMaxAttempts) return;
    }

    NSInteger ticks = stableTicks[key].integerValue + 1;
    stableTicks[key] = @(ticks);

    if (ticks >= kStableTicksNeeded) {
        [self saveURL:url key:key isVideo:isVideo];
    }
}

// MARK: - Visibility

+ (BOOL)viewIsOnScreen:(UIView *)view {
    if (!view || !view.window || view.hidden || view.alpha < 0.05) return NO;

    CGRect inWindow = [view convertRect:view.bounds toView:nil];
    CGFloat total = inWindow.size.width * inWindow.size.height;
    if (total < 1) return NO;

    CGRect visible = CGRectIntersection(inWindow, view.window.bounds);
    if (CGRectIsNull(visible)) return NO;

    // Neighbouring (prefetched) pages are mostly off screen
    return (visible.size.width * visible.size.height) / total > 0.6;
}

// MARK: - Finding the media

+ (NSURL *)photoURLFromObject:(id)object {
    if (!object) return nil;

    // IGPhoto
    if ([object respondsToSelector:@selector(imageURLForWidth:)]) {
        @try {
            return ((NSURL *(*)(id, SEL, double))objc_msgSend)(object, @selector(imageURLForWidth:), 100000.0);
        } @catch (__unused NSException *exception) {
            return nil;
        }
    }

    // IGMedia (or something wrapping a photo)
    for (NSString *name in @[@"photo", @"rawPhoto"]) {
        id photo = SCIReadValue(object, name);
        if (photo && photo != object) {
            NSURL *url = [self photoURLFromObject:photo];
            if (url) return url;
        }
    }

    return nil;
}

+ (NSURL *)videoURLFromObject:(id)object {
    if (!object) return nil;

    // IGVideo
    if ([object respondsToSelector:@selector(sortedVideoURLsBySize)] || [object respondsToSelector:@selector(allVideoURLs)]) {
        return [SCIUtils getVideoUrl:object];
    }

    // IGMedia (or something wrapping a video)
    for (NSString *name in @[@"video", @"rawVideo"]) {
        id video = SCIReadValue(object, name);
        if (video && video != object) {
            NSURL *url = [self videoURLFromObject:video];
            if (url) return url;
        }
    }

    return nil;
}

+ (void)mediaURLForStoryView:(UIView *)view url:(NSURL **)outURL isVideo:(BOOL *)outIsVideo {
    id media = SCIReadValue(view, @"item");

    // Legacy story video view: the current item lives on the caption delegate
    if (!media) {
        id captionDelegate = SCIReadValue(view, @"captionDelegate");
        media = SCIReadValue(captionDelegate, @"currentStoryItem");
    }
    if (!media) return;

    BOOL videoView = [NSStringFromClass([view class]) containsString:@"Video"];

    NSURL *url = videoView ? [self videoURLFromObject:media] : [self photoURLFromObject:media];

    if (url) {
        *outURL = url;
        *outIsVideo = videoView;
    }
}

+ (void)mediaURLForDirectViewer:(UIViewController *)viewer url:(NSURL **)outURL isVideo:(BOOL *)outIsVideo {
    id dataSource = SCIReadIvar(viewer, @"_dataSource");
    id message = SCIReadIvar(dataSource, @"_currentMessage");
    if (!message) return;

    NSURL *videoURL = [self videoURLFromObject:SCIReadValue(message, @"rawVideo")];
    if (!videoURL) videoURL = [self videoURLFromObject:SCIReadValue(message, @"video")];
    if (videoURL) {
        *outURL = videoURL;
        *outIsVideo = YES;
        return;
    }

    for (NSString *name in @[@"rawPhoto", @"photo", @"rawImage"]) {
        NSURL *photoURL = [self photoURLFromObject:SCIReadValue(message, name)];
        if (photoURL) {
            *outURL = photoURL;
            *outIsVideo = NO;
            return;
        }
    }
}

// MARK: - Saving

// The query string of CDN links changes between requests; host + path identifies the file
+ (NSString *)keyForURL:(NSURL *)url {
    if (!url.host || !url.path) return nil;
    return [url.host stringByAppendingString:url.path];
}

+ (void)saveURL:(NSURL *)url key:(NSString *)key isVideo:(BOOL)isVideo {
    @synchronized (self) {
        [inflightKeys addObject:key];
        attempts[key] = @(attempts[key].integerValue + 1);
    }

    NSString *extension = url.pathExtension.length ? url.pathExtension : (isVideo ? @"mp4" : @"jpg");

    NSURLSessionDownloadTask *task = [[NSURLSession sharedSession] downloadTaskWithURL:url
                                                                      completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        BOOL success = NO;

        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 200;

        if (location && !error && status == 200) {
            NSString *name = [NSString stringWithFormat:@"autosave-%@.%@", [[NSUUID UUID] UUIDString], extension];
            NSURL *staged = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];

            NSError *moveError;
            if ([[NSFileManager defaultManager] moveItemAtURL:location toURL:staged error:&moveError]) {
                NSError *vaultError;
                NSURL *saved = [SCIVault addFileAtURL:staged error:&vaultError];
                success = (saved != nil);

                if (!success) {
                    NSLog(@"[SCInsta] Auto-save: vault error: %@", vaultError);
                }
            }
        }
        else {
            NSLog(@"[SCInsta] Auto-save: download failed (status %ld): %@", (long)status, error);
        }

        @synchronized (self) {
            [inflightKeys removeObject:key];

            if (success) {
                [doneKeys addObject:key];
                [self persistDoneKeys];
            }
        }
    }];
    [task resume];
}

@end
