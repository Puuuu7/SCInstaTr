#import "SCIClassAlias.h"

#import <os/lock.h>

// Note: this file is force-included with SCIClassAlias.h too, so the real functions are called
// as (objc_getClass)(...) and (NSClassFromString)(...), which function-like macros do not expand.

// MARK: - Known Swift names

// Classes Instagram moved into Swift modules after 418 (seen up to 457), from comparing with
// Sparkle (efibalogh/sparkle-ig, GPL-3), which is tested on 457. "Module.Class" names are also
// tried in their mangled form (_TtC<len>Module<len>Class), which resolves without the Swift runtime.
static NSDictionary<NSString *, NSArray<NSString *> *> *SCIKnownSwiftNames(void) {
    static NSDictionary *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @{
            @"IGBadgedNavigationButton": @[@"IGProfileNavigation.IGBadgedNavigationButton"],
            @"IGChainingFeedViewController": @[@"IGPostChainingFeed.IGChainingFeedViewController"],
            @"IGContextualFeedViewController": @[@"IGContextualFeedViewController.IGContextualFeedViewController"],
            @"IGCreationTextToolView": @[@"IGStoryPostCaptureTextControls.IGCreationTextToolView"],
            @"IGDirectComposer": @[@"IGDirectComposer.IGDirectComposer"],
            @"IGDirectInboxHeaderSectionController": @[@"IGDirectInboxViewControllerSwift.IGDirectInboxHeaderSectionController"],
            @"IGDirectInboxListAdapterDataSource": @[@"IGDirectInboxListAdapterDataSource.IGDirectInboxListAdapterDataSource"],
            @"IGDirectInboxNavigationHeaderView": @[@"IGDirectInboxNavigationHeaderView.IGDirectInboxNavigationHeaderView"],
            @"IGDirectInboxViewController": @[@"IGDirectInboxViewController.IGDirectInboxViewController"],
            @"IGDirectMediaPickerViewController": @[@"IGDirectMediaPicker.IGDirectMediaPickerViewController"],
            @"IGDirectMediaViewerViewController": @[@"IGDirectMediaViewerKitSwift.IGDirectMediaViewerViewController"],
            @"IGDirectNotesTrayRowCell": @[@"IGDirectNotesTrayUISwift.IGDirectNotesTrayRowCell"],
            @"IGDirectThreadViewListAdapterDataSource": @[@"IGDirectThreadViewListAdapterDataSource.IGDirectThreadViewListAdapterDataSource"],
            @"IGDirectThreadViewMetaAISummaryFeatureController": @[@"IGDirectThreadViewMetaAISummaryFeatureController.IGDirectThreadViewMetaAISummaryFeatureController"],
            @"IGDirectVisualMessageReplayService": @[@"IGDirectVisualMessageServiceKit.IGDirectVisualMessageReplayService"],
            @"IGDirectVisualMessageViewerSession": @[@"IGDirectVisualMessageViewerSession.IGDirectVisualMessageViewerSession"],
            @"IGExploreListKitDataSource": @[@"IGExploreViewControllerSwift.IGExploreListKitDataSource"],
            @"IGFeedItemPagePhotoCell": @[@"IGFeedItemPageCell.IGFeedItemPagePhotoCell"],
            @"IGFollowController": @[@"IGFollowing.IGFollowController"],
            @"IGInFeedStoriesTrayModel": @[@"IGInFeedStories.IGInFeedStoriesTrayModel"],
            @"IGMainStoryTrayDataSource": @[@"IGMainStoryTrayDataSource.IGMainStoryTrayDataSource"],
            @"IGProfileHeaderView": @[@"IGProfileHeader.IGProfileHeaderView"],
            @"IGRecentSearchStore": @[@"IGRecentSearchStore.IGRecentSearchStore"],
            @"IGSearchEntityRouter": @[@"IGSearchEntityRouter.IGSearchEntityRouter"],
            @"IGSearchListKitDataSource": @[@"IGGenericSearch.IGSearchListKitDataSource"],
            @"IGSearchResultViewModel": @[@"IGSearchViewModels.IGSearchResultViewModel"],
            @"IGStoryAdsManager": @[@"IGStoryAdsManager.IGStoryAdsManager"],
            @"IGStoryAdsOptInTextView": @[@"IGStoryAdsUI.IGStoryAdsOptInTextView"],
            @"IGStoryColorPickingControls": @[@"IGStoryPostCaptureDrawingControls.IGStoryColorPickingControls"],
            @"IGStoryCreationDrawingViewController": @[@"IGStoryPostCaptureDrawing.IGStoryCreationDrawingViewController"],
            @"IGStoryFullscreenDefaultFooterView": @[@"IGStoryDefaultFooter.IGStoryFullscreenDefaultFooterView"],
            @"IGSuggestionsUnitViewModel": @[@"IGSuggestionsUnit.IGSuggestionsUnitViewModel"],
            @"IGSundialFeedDataSource": @[@"IGSundialFeed.IGSundialFeedDataSource", @"IGSundialFeedDataSource.IGSundialFeedDataSource"],
            @"IGSundialViewerVerticalUFI": @[@"IGSundialViewerVerticalUFI.IGSundialViewerVerticalUFI"],
            @"IGVideoPlayerOverlayContainerView": @[@"IGModernFeedVideoOverlays.IGVideoPlayerOverlayContainerView"],
        };
    });
    return names;
}

// "Module.Class" -> "_TtC6Module5Class" (top-level, non-generic classes only)
static NSString *SCIMangledName(NSString *dotted) {
    NSArray<NSString *> *parts = [dotted componentsSeparatedByString:@"."];
    if (parts.count != 2 || parts[0].length == 0 || parts[1].length == 0) return nil;

    return [NSString stringWithFormat:@"_TtC%lu%@%lu%@",
            (unsigned long)parts[0].length, parts[0], (unsigned long)parts[1].length, parts[1]];
}

static NSArray<NSString *> *SCICandidateNames(NSString *name) {
    NSMutableArray<NSString *> *dotted = [NSMutableArray array];
    [dotted addObjectsFromArray:SCIKnownSwiftNames()[name] ?: @[]];

    // Common Instagram pattern: a Swift module named after its main class
    if (![name hasPrefix:@"_Tt"] && ![name containsString:@"."]) {
        [dotted addObject:[NSString stringWithFormat:@"%@.%@", name, name]];
        [dotted addObject:[NSString stringWithFormat:@"%@Swift.%@", name, name]];
    }

    NSMutableArray<NSString *> *candidates = [NSMutableArray array];
    for (NSString *candidate in dotted) {
        if ([candidates containsObject:candidate]) continue;

        // Mangled first: it is in the class table as soon as the image is loaded
        NSString *mangled = SCIMangledName(candidate);
        if (mangled) [candidates addObject:mangled];
        [candidates addObject:candidate];
    }
    return candidates;
}

// MARK: - Resolver

static os_unfair_lock sciAliasLock = OS_UNFAIR_LOCK_INIT;
static NSMutableDictionary<NSString *, NSString *> *sciAliasCache; // old name -> runtime name that matched

Class SCIResolveClassAnyName(NSString *name, NSString **resolvedName) {
    if (resolvedName) *resolvedName = nil;
    if (name.length == 0) return nil;

    Class cls = (objc_getClass)(name.UTF8String);
    if (cls) {
        if (resolvedName) *resolvedName = name;
        return cls;
    }

    os_unfair_lock_lock(&sciAliasLock);
    NSString *cached = sciAliasCache[name];
    os_unfair_lock_unlock(&sciAliasLock);

    if (cached) {
        cls = (objc_getClass)(cached.UTF8String);
        if (cls) {
            if (resolvedName) *resolvedName = cached;
            return cls;
        }
    }

    // Misses are not cached: a class can become available later in the launch
    for (NSString *candidate in SCICandidateNames(name)) {
        cls = (objc_getClass)(candidate.UTF8String);
        if (!cls) continue;

        os_unfair_lock_lock(&sciAliasLock);
        if (!sciAliasCache) sciAliasCache = [NSMutableDictionary dictionary];
        sciAliasCache[name] = candidate;
        os_unfair_lock_unlock(&sciAliasLock);

        if (resolvedName) *resolvedName = candidate;
        return cls;
    }

    return nil;
}

BOOL SCIClassAliasesEnabled(void) {
    static BOOL enabled;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        enabled = ![[NSUserDefaults standardUserDefaults] boolForKey:@"disable_swift_class_aliases"];
    });
    return enabled;
}

Class SCIGetClassAliased(const char *name) {
    if (!name) return nil;

    Class cls = (objc_getClass)(name);
    if (cls || !SCIClassAliasesEnabled()) return cls;

    @autoreleasepool {
        return SCIResolveClassAnyName(@(name), NULL);
    }
}

Class SCIClassFromStringAliased(NSString *name) {
    if (!name) return nil;

    Class cls = (NSClassFromString)(name);
    if (cls || !SCIClassAliasesEnabled()) return cls;

    return SCIResolveClassAnyName(name, NULL);
}
