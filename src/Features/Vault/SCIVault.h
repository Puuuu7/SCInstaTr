#import <UIKit/UIKit.h>
#import <QuickLook/QuickLook.h>

NS_ASSUME_NONNULL_BEGIN

// Media Vault: a private folder inside Instagram's own sandbox (Documents/SCInstaVault),
// optionally gated behind Face ID / Touch ID / device passcode.
@interface SCIVault : NSObject

+ (NSURL *)directory;

// Moves a downloaded file into the vault. Returns the new location (nil on failure).
+ (nullable NSURL *)addFileAtURL:(NSURL *)sourceURL error:(NSError * _Nullable * _Nullable)error;

// Newest first
+ (NSArray<NSURL *> *)items;
+ (BOOL)removeItemAtURL:(NSURL *)url;
+ (void)removeAll;

+ (BOOL)isVideoURL:(NSURL *)url;

// Runs `granted` on the main queue after the user authenticates (or immediately if auth is disabled).
+ (void)authenticateThen:(void (^)(void))granted;

// Authenticates, then pushes the vault onto the current settings navigation stack.
+ (void)openFromCurrentController;

@end

@interface SCIVaultViewController : UIViewController <UICollectionViewDataSource, UICollectionViewDelegate, QLPreviewControllerDataSource>
@end

NS_ASSUME_NONNULL_END
