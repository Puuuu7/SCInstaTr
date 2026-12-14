#import "SCIHookHealth.h"
#import "SCIHookManifest.h"
#import "../../Utils.h"
#import "../../Tweak.h"

#import <objc/runtime.h>

NSString * const SCITestedInstagramVersion = @"418.2.0";

static NSString * const kSCIHookHealthLastVersionKey = @"hook_health_last_ig_version";

// MARK: - Known Swift names

// Classes Instagram moved into Swift modules in versions after 418 (seen up to 457).
// With the plain ObjC name, objc_getClass returns nil and Logos silently skips the hook.
static NSDictionary<NSString *, NSArray<NSString *> *> *SCIKnownSwiftNames(void) {
    static NSDictionary *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @{
            @"IGBadgedNavigationButton": @[@"IGProfileNavigation.IGBadgedNavigationButton", @"_TtC19IGProfileNavigation24IGBadgedNavigationButton"],
            @"IGMainStoryTrayDataSource": @[@"IGMainStoryTrayDataSource.IGMainStoryTrayDataSource"],
            @"IGDirectNotesTrayRowCell": @[@"IGDirectNotesTrayUISwift.IGDirectNotesTrayRowCell"],
            @"IGDirectInboxViewController": @[@"IGDirectInboxViewController.IGDirectInboxViewController"],
            @"IGDirectComposer": @[@"IGDirectComposer.IGDirectComposer"],
            @"IGVideoPlayerOverlayContainerView": @[@"IGModernFeedVideoOverlays.IGVideoPlayerOverlayContainerView"],
            @"IGSundialViewerVerticalUFI": @[@"IGSundialViewerVerticalUFI.IGSundialViewerVerticalUFI"],
            @"IGSundialFeedDataSource": @[@"_TtC13IGSundialFeed23IGSundialFeedDataSource", @"IGSundialFeedDataSource.IGSundialFeedDataSource"],
            @"IGSuggestionsUnitViewModel": @[@"IGSuggestionsUnit.IGSuggestionsUnitViewModel"],
            @"IGStoryFullscreenDefaultFooterView": @[@"IGStoryDefaultFooter.IGStoryFullscreenDefaultFooterView"],
            @"IGStoryAdsOptInTextView": @[@"IGStoryAdsUI.IGStoryAdsOptInTextView"],
            @"IGStoryAdsManager": @[@"IGStoryAdsManager.IGStoryAdsManager"],
            @"IGSearchListKitDataSource": @[@"IGGenericSearch.IGSearchListKitDataSource"],
            @"IGSearchEntityRouter": @[@"IGSearchEntityRouter.IGSearchEntityRouter"],
            @"IGRecentSearchStore": @[@"IGRecentSearchStore.IGRecentSearchStore"],
            @"IGProfileHeaderView": @[@"IGProfileHeader.IGProfileHeaderView"],
            @"IGFollowController": @[@"IGFollowing.IGFollowController", @"_TtC11IGFollowing18IGFollowController"],
            @"IGExploreListKitDataSource": @[@"IGExploreViewControllerSwift.IGExploreListKitDataSource"],
            @"IGDirectVisualMessageViewerSession": @[@"IGDirectVisualMessageViewerSession.IGDirectVisualMessageViewerSession"],
            @"IGDirectVisualMessageReplayService": @[@"IGDirectVisualMessageServiceKit.IGDirectVisualMessageReplayService"],
            @"IGDirectThreadViewMetaAISummaryFeatureController": @[@"IGDirectThreadViewMetaAISummaryFeatureController.IGDirectThreadViewMetaAISummaryFeatureController"],
            @"IGDirectThreadViewListAdapterDataSource": @[@"IGDirectThreadViewListAdapterDataSource.IGDirectThreadViewListAdapterDataSource"],
            @"IGDirectMediaViewerViewController": @[@"IGDirectMediaViewerKitSwift.IGDirectMediaViewerViewController"],
            @"IGDirectMediaPickerViewController": @[@"IGDirectMediaPicker.IGDirectMediaPickerViewController"],
            @"IGDirectInboxNavigationHeaderView": @[@"IGDirectInboxNavigationHeaderView.IGDirectInboxNavigationHeaderView"],
            @"IGDirectInboxListAdapterDataSource": @[@"IGDirectInboxListAdapterDataSource.IGDirectInboxListAdapterDataSource"],
            @"IGDirectInboxHeaderSectionController": @[@"IGDirectInboxViewControllerSwift.IGDirectInboxHeaderSectionController"],
            @"IGCreationTextToolView": @[@"IGStoryPostCaptureTextControls.IGCreationTextToolView"],
            @"IGContextualFeedViewController": @[@"IGContextualFeedViewController.IGContextualFeedViewController"],
            @"IGChainingFeedViewController": @[@"IGPostChainingFeed.IGChainingFeedViewController"],
            @"IGFeedItemPagePhotoCell": @[@"IGFeedItemPageCell.IGFeedItemPagePhotoCell"],
            @"IGInFeedStoriesTrayModel": @[@"IGInFeedStories.IGInFeedStoriesTrayModel"],
            @"IGSearchResultViewModel": @[@"IGSearchViewModels.IGSearchResultViewModel"],
            @"IGStoryColorPickingControls": @[@"IGStoryPostCaptureDrawingControls.IGStoryColorPickingControls"],
            @"IGStoryCreationDrawingViewController": @[@"IGStoryPostCaptureDrawing.IGStoryCreationDrawingViewController"],
        };
    });
    return names;
}

// MARK: - Check

@interface SCIHookCheck ()
@property (nonatomic, copy, readwrite) NSString *file;
@property (nonatomic, copy, readwrite) NSString *className;
@property (nonatomic, copy, readwrite, nullable) NSString *selectorName;
@property (nonatomic, readwrite) BOOL classMethod;
@property (nonatomic, readwrite) BOOL manual;
@property (nonatomic, readwrite) SCIHookStatus status;
@property (nonatomic, copy, readwrite, nullable) NSString *resolvedName;
@end

@implementation SCIHookCheck

- (NSString *)displayName {
    if (!self.selectorName) return self.className;
    return [NSString stringWithFormat:@"%@[%@ %@]", self.classMethod ? @"+" : @"-", self.className, self.selectorName];
}

- (NSString *)statusText {
    switch (self.status) {
        case SCIHookStatusOK:
            if (self.resolvedName && ![self.resolvedName isEqualToString:self.className]) {
                return [NSString stringWithFormat:@"Çalışıyor (Swift adıyla: %@)", self.resolvedName];
            }
            return self.selectorName ? @"Çalışıyor" : @"Sınıf bulundu";
        case SCIHookStatusRenamed:
            return [NSString stringWithFormat:@"Devre dışı: sınıf Swift'e taşınmış (%@)", self.resolvedName];
        case SCIHookStatusMissingMethod:
            return self.manual ? @"Kurulamadı: yöntem bu sürümde yok" : @"Devre dışı: yöntem bu sürümde yok";
        case SCIHookStatusMissingClass:
            return self.selectorName ? @"Devre dışı: sınıf bulunamadı" : @"Sınıf bulunamadı";
    }
    return @"";
}

@end

// MARK: - Report

@interface SCIHookHealthReport ()
@property (nonatomic, copy, readwrite) NSArray<SCIHookCheck *> *checks;
@property (nonatomic, copy, readwrite) NSString *instagramVersion;
@property (nonatomic, copy, readwrite) NSDate *date;
@end

@implementation SCIHookHealthReport

- (NSUInteger)countWhere:(BOOL (^)(SCIHookCheck *check))test {
    NSUInteger count = 0;
    for (SCIHookCheck *check in self.checks) {
        if (test(check)) count++;
    }
    return count;
}

- (NSUInteger)okCount {
    return [self countWhere:^BOOL(SCIHookCheck *c) { return c.status == SCIHookStatusOK; }];
}

- (NSUInteger)renamedCount {
    return [self countWhere:^BOOL(SCIHookCheck *c) { return c.status == SCIHookStatusRenamed; }];
}

- (NSUInteger)missingCount {
    return [self countWhere:^BOOL(SCIHookCheck *c) {
        return c.status == SCIHookStatusMissingMethod || c.status == SCIHookStatusMissingClass;
    }];
}

- (NSUInteger)problemCount {
    return self.checks.count - self.okCount;
}

- (NSString *)plainTextReport {
    NSMutableString *text = [NSMutableString string];

    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateFormat = @"yyyy-MM-dd HH:mm";

    [text appendFormat:@"SCInstaTr hook sağlık raporu (%@)\n", [formatter stringFromDate:self.date]];
    [text appendFormat:@"SCInsta %@ | Instagram %@ (test edilen: %@)\n", SCIVersionString, self.instagramVersion, SCITestedInstagramVersion];
    [text appendFormat:@"Toplam %lu | çalışıyor %lu | Swift'e taşınmış %lu | bulunamadı %lu\n",
        (unsigned long)self.checks.count, (unsigned long)self.okCount,
        (unsigned long)self.renamedCount, (unsigned long)self.missingCount];

    NSString *lastFile = nil;
    for (SCIHookCheck *check in self.checks) {
        if (check.status == SCIHookStatusOK) continue;

        if (![check.file isEqualToString:lastFile]) {
            [text appendFormat:@"\n[%@]\n", check.file];
            lastFile = check.file;
        }
        [text appendFormat:@"  %@ -> %@\n", check.displayName, check.statusText];
    }

    if (self.problemCount == 0) {
        [text appendString:@"\nSorun bulunmadı.\n"];
    }

    return text;
}

@end

// MARK: - Health

@implementation SCIHookHealth

static NSMutableArray<SCIHookCheck *> *sciManualChecks;

+ (void)recordManualHookInFile:(NSString *)file
                     className:(NSString *)className
                      selector:(NSString *)selector
                     installed:(BOOL)installed {
    // Called from %ctor, before the main thread starts serving UI
    @synchronized (self) {
        if (!sciManualChecks) sciManualChecks = [NSMutableArray array];

        SCIHookCheck *check = [SCIHookCheck new];
        check.file = file;
        check.className = className;
        check.selectorName = selector;
        check.manual = YES;

        NSString *resolved = nil;
        Class cls = [self resolveClassNamed:className resolvedName:&resolved];
        check.resolvedName = resolved;

        if (installed) check.status = SCIHookStatusOK;
        else if (!cls) check.status = SCIHookStatusMissingClass;
        else if ([resolved isEqualToString:className]) check.status = SCIHookStatusMissingMethod;
        else check.status = SCIHookStatusRenamed;

        [sciManualChecks addObject:check];
    }
}

+ (nullable Class)resolveClassNamed:(NSString *)name resolvedName:(NSString * _Nullable * _Nullable)resolvedName {
    NSMutableArray<NSString *> *candidates = [NSMutableArray arrayWithObject:name];
    [candidates addObjectsFromArray:SCIKnownSwiftNames()[name] ?: @[]];

    // Common Instagram pattern: a Swift module named after its main class
    if (![name hasPrefix:@"_Tt"] && ![name containsString:@"."]) {
        [candidates addObject:[NSString stringWithFormat:@"%@.%@", name, name]];
        [candidates addObject:[NSString stringWithFormat:@"%@Swift.%@", name, name]];
    }

    for (NSString *candidate in candidates) {
        Class cls = objc_getClass(candidate.UTF8String);
        if (cls) {
            if (resolvedName) *resolvedName = candidate;
            return cls;
        }
    }

    if (resolvedName) *resolvedName = nil;
    return nil;
}

+ (BOOL)class:(Class)cls hasSelector:(SEL)selector classMethod:(BOOL)classMethod {
    if (!cls || !selector) return NO;
    return classMethod ? class_getClassMethod(cls, selector) != NULL : class_getInstanceMethod(cls, selector) != NULL;
}

+ (SCIHookCheck *)checkForEntry:(SCIHookManifestEntry)entry {
    SCIHookCheck *check = [SCIHookCheck new];
    check.file = @(entry.file);
    check.className = @(entry.cls);
    check.selectorName = entry.selector ? @(entry.selector) : nil;
    check.classMethod = (entry.flags & SCIHookManifestFlagClassMethod) != 0;

    NSString *resolved = nil;
    Class cls = [self resolveClassNamed:check.className resolvedName:&resolved];
    check.resolvedName = resolved;

    if (!cls) {
        check.status = SCIHookStatusMissingClass;
        return check;
    }

    // Logos looks a hook's class up by its plain name only, unless the hook resolves it in code
    BOOL plainName = [resolved isEqualToString:check.className];
    BOOL resolvedInCode = (entry.flags & SCIHookManifestFlagCustomInit) != 0;

    if (!check.selectorName) {
        // Plain lookups in our code use only the name written there
        check.status = plainName ? SCIHookStatusOK : SCIHookStatusRenamed;
        return check;
    }

    if (![self class:cls hasSelector:NSSelectorFromString(check.selectorName) classMethod:check.classMethod]) {
        check.status = SCIHookStatusMissingMethod;
        return check;
    }

    check.status = (plainName || resolvedInCode) ? SCIHookStatusOK : SCIHookStatusRenamed;
    return check;
}

+ (SCIHookHealthReport *)runChecks {
    NSMutableArray<SCIHookCheck *> *checks = [NSMutableArray array];

    NSArray<SCIHookCheck *> *manual;
    @synchronized (self) {
        manual = [sciManualChecks copy] ?: @[];
    }

    // A manual hook already covers the plain class lookup in the same file: don't count it twice
    NSMutableSet<NSString *> *manualKeys = [NSMutableSet set];
    for (SCIHookCheck *check in manual) {
        [manualKeys addObject:[NSString stringWithFormat:@"%@|%@", check.file, check.className]];
    }

    for (NSUInteger i = 0; i < SCIHookManifestCount; i++) {
        SCIHookManifestEntry entry = SCIHookManifest[i];
        if (!entry.selector && [manualKeys containsObject:[NSString stringWithFormat:@"%s|%s", entry.file, entry.cls]]) continue;

        [checks addObject:[self checkForEntry:entry]];
    }

    [checks addObjectsFromArray:manual];

    [checks sortUsingComparator:^NSComparisonResult(SCIHookCheck *a, SCIHookCheck *b) {
        NSComparisonResult byFile = [a.file compare:b.file];
        if (byFile != NSOrderedSame) return byFile;
        return [a.displayName compare:b.displayName];
    }];

    SCIHookHealthReport *report = [SCIHookHealthReport new];
    report.checks = checks;
    report.instagramVersion = [SCIUtils IGVersionString] ?: @"?";
    report.date = [NSDate date];
    return report;
}

+ (void)notifyIfNeededAfterLaunch {
    NSString *version = [SCIUtils IGVersionString] ?: @"";
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    if ([[defaults stringForKey:kSCIHookHealthLastVersionKey] isEqualToString:version]) return;

    SCIHookHealthReport *report = [self runChecks];
    NSLog(@"[SCInsta] Hook health on Instagram %@: %lu ok, %lu renamed, %lu missing",
          version, (unsigned long)report.okCount, (unsigned long)report.renamedCount, (unsigned long)report.missingCount);

    if (report.problemCount == 0) {
        [defaults setObject:version forKey:kSCIHookHealthLastVersionKey];
        return;
    }

    // The toast only shows over Instagram's root screen (not over settings or the first-run sheet):
    // try again on the next launch instead of marking this version as seen
    if (![topMostController() isKindOfClass:NSClassFromString(@"IGRootViewController")]) return;
    [defaults setObject:version forKey:kSCIHookHealthLastVersionKey];

    [SCIUtils showToastForDuration:6.0
                             title:[NSString stringWithFormat:@"SCInsta: %lu hook bu Instagram sürümünde çalışmıyor", (unsigned long)report.problemCount]
                          subtitle:@"Ayrıntılar: SCInsta Ayarları › Tanılama"];
}

@end
