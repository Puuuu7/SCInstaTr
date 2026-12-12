#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Chat lock: chosen DM threads need Face ID / Touch ID / passcode to be opened,
// and can be blurred or hidden in the inbox list.
// Threads are remembered by their thread id; the name is only a label for the manager screen.
@interface SCILockedChats : NSObject

// [{ "id": <thread id>, "name": <display name> }]
+ (NSArray<NSDictionary<NSString *, NSString *> *> *)entries;
+ (BOOL)isLockedIdentifier:(nullable NSString *)identifier;
+ (void)addIdentifier:(NSString *)identifier name:(NSString *)name;
+ (void)removeIdentifier:(NSString *)identifier;

// Thread id of a thread view controller or an inbox view model (nil when it cannot be read).
+ (nullable NSString *)identifierForThreadObject:(nullable id)object;

// Authentication (always asked, independent from the vault setting)
+ (nullable id)authenticateWithReason:(NSString *)reason completion:(void (^)(BOOL success))completion;

// Thread screen
+ (void)gateThreadController:(UIViewController *)controller;
+ (void)threadControllerDidDisappear:(UIViewController *)controller;
// Hidden entry point: hold three fingers on the screen for about a second.
// In a thread it opens the lock menu, in the inbox it opens the manager.
+ (void)installSecretGestureOnView:(UIView *)view forThread:(BOOL)forThread;
+ (void)presentThreadMenu;

// Inbox list
+ (void)inboxDidAppear:(UIViewController *)inbox;
+ (void)applyToInboxCell:(id)cell viewModel:(id)viewModel;
+ (BOOL)shouldCollapseViewModel:(id)viewModel;
+ (void)reloadInbox;

// Manager (reached only through the gesture)
+ (void)presentManager;
+ (void)revealForThisSession;

@end

@interface SCILockedChatsViewController : UITableViewController
@end

NS_ASSUME_NONNULL_END
