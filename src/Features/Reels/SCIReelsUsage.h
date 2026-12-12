#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Tracks how long the Reels tab is on screen (only while the app is active), keeps
// a per-day log in NSUserDefaults, and shows a blocking screen once the daily limit is hit.
@interface SCIReelsUsage : NSObject

// Called from the IGSundialFeedViewController hooks
+ (void)reelsDidAppear;
+ (void)reelsDidDisappear;

+ (NSTimeInterval)secondsToday;
+ (NSString *)summaryText;
+ (void)reset;

// Alert listing today + the last 7 days, with a "Reset" action
+ (void)presentSummaryAlert;

@end

NS_ASSUME_NONNULL_END
