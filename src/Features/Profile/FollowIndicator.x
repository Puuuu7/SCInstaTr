#import <objc/runtime.h>

#import "../../InstagramHeaders.h"
#import "../../Utils.h"
#import "../SCIRuntimeHelpers.h"
#import "SCIAPIClient.h"

// Follow indicator: a small line on somebody else's profile that says whether they follow you.
//
// The answer comes from one call to friendships/show/<pk>/ (the call the app itself makes for the
// follow button), made when a profile screen appears, remembered for 15 minutes per account and
// never repeated while a request is already running. Nothing happens on your own profile, or while
// the rate-limit pause of the Profile Analyzer is active.

typedef NS_ENUM(NSInteger, SCIFollowState) {
    SCIFollowStateFollowsYou = 1,
    SCIFollowStateDoesNotFollowYou = 2,
    SCIFollowStateRequestedYou = 3,       // they asked to follow you and you have not answered yet
};

static const NSInteger kBadgeTag = 0x5CF011;
static const NSTimeInterval kCacheLifetime = 15 * 60;
static const NSInteger kMaxRenderRetries = 3;

static const char kRenderedPKKey;
static const char kFallbackShownKey;

static NSMutableDictionary<NSString *, NSDictionary *> *stateCache;       // pk -> { s: state, t: time }
static NSMutableSet<NSString *> *inFlight;

static void sciEnsureStorage(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        stateCache = [NSMutableDictionary dictionary];
        inFlight = [NSMutableSet set];
    });
}

static NSString *sciBadgeText(SCIFollowState state) {
    switch (state) {
        case SCIFollowStateFollowsYou: return @"Seni takip ediyor";
        case SCIFollowStateRequestedYou: return @"Sana takip isteği gönderdi";
        default: return @"Seni takip etmiyor";
    }
}

static UIColor *sciBadgeColor(SCIFollowState state) {
    switch (state) {
        case SCIFollowStateFollowsYou: return [UIColor colorWithRed:0.30 green:0.75 blue:0.40 alpha:1.0];
        case SCIFollowStateRequestedYou: return [UIColor colorWithRed:0.95 green:0.65 blue:0.20 alpha:1.0];
        default: return [UIColor colorWithRed:0.85 green:0.30 blue:0.30 alpha:1.0];
    }
}

// The row that holds the post / follower / following counts
static UIView *sciFindStatContainer(UIView *root) {
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    NSUInteger inspected = 0;

    while (queue.count > 0 && inspected < 3000) {
        UIView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        inspected++;

        if ([NSStringFromClass([view class]) containsString:@"StatButtonContainerView"]) {
            return view;
        }

        [queue addObjectsFromArray:view.subviews];
    }

    return nil;
}

static BOOL sciRenderBadge(UIViewController *controller, SCIFollowState state) {
    if (!controller.isViewLoaded) return NO;

    UIView *container = sciFindStatContainer(controller.view);
    if (!container) return NO;

    [[container viewWithTag:kBadgeTag] removeFromSuperview];

    UILabel *badge = [[UILabel alloc] init];
    badge.tag = kBadgeTag;
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.text = sciBadgeText(state);
    badge.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    badge.textColor = sciBadgeColor(state);
    badge.userInteractionEnabled = NO;
    [container addSubview:badge];

    // Flush with the leading edge (also right-to-left), just above the bottom of the row
    [NSLayoutConstraint activateConstraints:@[
        [badge.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [badge.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-8],
    ]];

    return YES;
}

// The profile header is sometimes rebuilt a moment after the screen appears, so try again a few times
static void sciRenderWithRetries(__weak UIViewController *weakController, SCIFollowState state, NSInteger attempt) {
    UIViewController *controller = weakController;
    if (!controller || !controller.view.window) return;

    if (sciRenderBadge(controller, state)) return;

    if (attempt < kMaxRenderRetries) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            sciRenderWithRetries(weakController, state, attempt + 1);
        });
        return;
    }

    // The row could not be found in this Instagram version: say it once with a short message instead
    if (objc_getAssociatedObject(controller, &kFallbackShownKey)) return;
    objc_setAssociatedObject(controller, &kFallbackShownKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (state == SCIFollowStateFollowsYou) {
        [SCIUtils showSuccessHUDWithDescription:sciBadgeText(state)];
    }
    else {
        [SCIUtils showErrorHUDWithDescription:sciBadgeText(state)];
    }
}

static void sciShowState(UIViewController *controller, SCIFollowState state) {
    __weak UIViewController *weakController = controller;
    sciRenderWithRetries(weakController, state, 0);
}

%hook IGProfileViewController

- (void)viewDidAppear:(BOOL)animated {
    %orig;

    if (![SCIUtils getBoolPref:@"follow_indicator"]) return;
    if ([SCIAPIClient isPaused]) return;

    sciEnsureStorage();

    id user = SCIReadValue(self, @"user");
    NSString *profilePK = SCIStringFromIdentifier(SCIReadValue(user, @"pk"));
    NSString *myPK = [SCIAPIClient currentUserPK];

    if (profilePK.length == 0 || myPK.length == 0 || [profilePK isEqualToString:myPK]) return;

    objc_setAssociatedObject(self, &kRenderedPKKey, profilePK, OBJC_ASSOCIATION_COPY_NONATOMIC);

    // Fresh answer on hand: just draw it
    NSDictionary *cached = stateCache[profilePK];
    if (cached && [[NSDate date] timeIntervalSince1970] - [cached[@"t"] doubleValue] < kCacheLifetime) {
        sciShowState((UIViewController *)self, (SCIFollowState)[cached[@"s"] integerValue]);
        return;
    }

    if ([inFlight containsObject:profilePK]) return;
    [inFlight addObject:profilePK];

    __weak UIViewController *weakSelf = (UIViewController *)self;

    NSString *path = [NSString stringWithFormat:@"friendships/show/%@/", profilePK];
    [SCIAPIClient getPath:path completion:^(NSInteger status, NSDictionary *json) {
        [inFlight removeObject:profilePK];

        if (status != 200 || ![json isKindOfClass:[NSDictionary class]] || json[@"followed_by"] == nil) return;

        SCIFollowState state = SCIFollowStateDoesNotFollowYou;
        if ([json[@"followed_by"] boolValue]) state = SCIFollowStateFollowsYou;
        else if ([json[@"incoming_request"] boolValue]) state = SCIFollowStateRequestedYou;

        stateCache[profilePK] = @{@"s": @(state), @"t": @([[NSDate date] timeIntervalSince1970])};

        // Only draw if this screen is still the profile that was asked about
        UIViewController *controller = weakSelf;
        NSString *shown = controller ? objc_getAssociatedObject(controller, &kRenderedPKKey) : nil;
        if (controller && [shown isEqualToString:profilePK]) {
            sciShowState(controller, state);
        }
    }];
}

%end
