#import <CoreLocation/CoreLocation.h>

#import "../../Utils.h"
#import "SCIFakeLocation.h"

// Hands the fake position to whoever asked CLLocationManager for updates
static void deliverFakeLocation(CLLocationManager *manager, CLLocation *fake) {
    id<CLLocationManagerDelegate> delegate = manager.delegate;

    if (![delegate respondsToSelector:@selector(locationManager:didUpdateLocations:)]) return;

    dispatch_async(dispatch_get_main_queue(), ^{
        [delegate locationManager:manager didUpdateLocations:@[fake]];
    });
}

%hook CLLocationManager
- (CLLocation *)location {
    CLLocation *fake = [SCIFakeLocation currentFakeLocation];

    return fake ?: %orig;
}

- (void)startUpdatingLocation {
    CLLocation *fake = [SCIFakeLocation currentFakeLocation];

    if (fake) {
        deliverFakeLocation(self, fake);
        return;
    }

    %orig;
}

- (void)requestLocation {
    CLLocation *fake = [SCIFakeLocation currentFakeLocation];

    if (fake) {
        deliverFakeLocation(self, fake);
        return;
    }

    %orig;
}
%end
