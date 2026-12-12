#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Profile Analyzer: who does not follow you back, new followers, people who left.
//
// Runs only when the user taps the button. It reads your own follower and following lists
// through Instagram's own mobile API (the same call the app makes when you open those lists),
// page by page with long pauses, and stops for good at the first sign of rate limiting.
// Snapshots stay on the device, inside Instagram's own storage.
@interface SCIProfileAnalyzer : NSObject

// Asks for confirmation, runs the analysis and shows the report.
+ (void)startAnalysisFromCurrentController;

// Shows the report of the latest stored analysis without contacting Instagram.
+ (void)openLastReport;

// Deletes all stored snapshots.
+ (void)deleteStoredSnapshots;

@end

@interface SCIProfileReportViewController : UITableViewController
- (instancetype)initWithCurrent:(NSDictionary *)current previous:(nullable NSDictionary *)previous;
@end

NS_ASSUME_NONNULL_END
