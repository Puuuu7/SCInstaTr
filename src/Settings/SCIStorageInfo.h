#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Shows how much space the vault, the deleted message log and the caches use, with a "clear cache" action.
@interface SCIStorageInfo : NSObject

+ (void)presentSummaryAlert;

@end

NS_ASSUME_NONNULL_END
