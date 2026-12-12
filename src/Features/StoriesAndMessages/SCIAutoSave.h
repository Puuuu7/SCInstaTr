#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Saves stories and view-once DM media that the user actually looks at into the media vault.
// Nothing is requested from Instagram's servers beyond the media file the app is already showing.
@interface SCIAutoSave : NSObject

// Called when a story media view appears on screen. Starts the watcher if needed.
+ (void)trackStoryView:(UIView *)view;

// Called while the view-once DM viewer is visible.
+ (void)directViewerDidAppear:(UIViewController *)viewer;
+ (void)directViewerDidDisappear:(UIViewController *)viewer;

// Forgets which media were already saved (they may be saved again when viewed).
+ (void)resetHistory;

@end

NS_ASSUME_NONNULL_END
