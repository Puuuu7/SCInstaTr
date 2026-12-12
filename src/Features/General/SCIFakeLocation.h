#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

// Lets Instagram see coordinates you choose instead of the real GPS position.
@interface SCIFakeLocation : NSObject

// nil unless "fake_location" is on and a valid latitude/longitude is saved
+ (nullable CLLocation *)currentFakeLocation;

// Alert with latitude / longitude text fields
+ (void)presentEditor;

@end

NS_ASSUME_NONNULL_END
