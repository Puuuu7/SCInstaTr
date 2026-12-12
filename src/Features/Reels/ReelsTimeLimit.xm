#import "../../Utils.h"
#import "SCIReelsUsage.h"

// Counts the time the main Reels feed is visible (see SCIReelsUsage for the limit logic)
%hook IGSundialFeedViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;

    [SCIReelsUsage reelsDidAppear];
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;

    [SCIReelsUsage reelsDidDisappear];
}
%end
