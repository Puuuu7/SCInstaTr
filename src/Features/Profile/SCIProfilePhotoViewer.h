#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Full-screen viewer for a profile picture.
//
// Opens at once with the small picture the app already has, then swaps in the high-resolution
// version when the account lookup returns (one call, only because the person pressed the picture).
// Pinch / double-tap to zoom, share, or keep a copy in the Media Vault.

@interface SCIProfilePhotoViewer : UIViewController <UIScrollViewDelegate>

+ (void)presentWithThumbnailURL:(NSURL *)thumbnailURL userPK:(nullable NSString *)userPK username:(nullable NSString *)username;

@end

NS_ASSUME_NONNULL_END
