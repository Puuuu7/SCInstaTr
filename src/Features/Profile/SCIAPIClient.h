#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Minimal client for the few mobile-API calls that the profile features make
// (follow status of one profile, the HD picture of one profile).
//
// It signs requests with the same bearer token the app already uses for its own calls,
// is only ever called as a direct result of opening a profile or tapping a picture,
// and shuts itself off for 24 hours if Instagram answers with a rate limit
// (the same switch the Profile Analyzer uses).

@interface SCIAPIClient : NSObject

+ (nullable NSString *)currentUserPK;

// YES while a rate-limit pause is active
+ (BOOL)isPaused;

// GET <path> on the mobile API. The completion runs on the main queue.
// `status` is the HTTP status (0 when there was no response), `json` is the parsed body if it was a dictionary.
+ (void)getPath:(NSString *)path completion:(void (^)(NSInteger status, NSDictionary * _Nullable json))completion;

@end

NS_ASSUME_NONNULL_END
