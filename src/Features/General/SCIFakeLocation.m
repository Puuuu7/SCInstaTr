#import "SCIFakeLocation.h"
#import "../../Utils.h"
#import "../../InstagramHeaders.h"

static NSString *const kLatKey = @"fake_location_lat";
static NSString *const kLonKey = @"fake_location_lon";

// Accepts "41.0082" and "41,0082"; rejects anything that is not a plain number in range
static BOOL parseCoordinate(NSString *text, double min, double max, double *result) {
    NSString *clean = [[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] stringByReplacingOccurrencesOfString:@"," withString:@"."];
    if (!clean.length) return NO;

    const char *cString = clean.UTF8String;
    char *end = NULL;
    double value = strtod(cString, &end);

    if (end == cString || *end != '\0') return NO;
    if (value < min || value > max) return NO;

    *result = value;
    return YES;
}

@implementation SCIFakeLocation

+ (CLLocation *)currentFakeLocation {
    if (![SCIUtils getBoolPref:@"fake_location"]) return nil;

    double latitude, longitude;
    if (!parseCoordinate([SCIUtils getStringPref:kLatKey], -90, 90, &latitude)) return nil;
    if (!parseCoordinate([SCIUtils getStringPref:kLonKey], -180, 180, &longitude)) return nil;

    return [[CLLocation alloc] initWithCoordinate:CLLocationCoordinate2DMake(latitude, longitude)
                                         altitude:35
                               horizontalAccuracy:10
                                 verticalAccuracy:15
                                        timestamp:[NSDate date]];
}

+ (void)presentEditor {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Koordinatları ayarla"
                                                                   message:@"Örnek: İstanbul için 41.0082 ve 28.9784. Eksi işareti için sayı klavyesindeki tuşları kullan."
                                                            preferredStyle:UIAlertControllerStyleAlert];

    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Enlem (-90 ile 90)";
        field.text = [SCIUtils getStringPref:kLatKey];
        field.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Boylam (-180 ile 180)";
        field.text = [SCIUtils getStringPref:kLonKey];
        field.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    }];

    [alert addAction:[UIAlertAction actionWithTitle:@"İptal" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Kaydet" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        double latitude, longitude;
        BOOL valid = parseCoordinate(alert.textFields[0].text, -90, 90, &latitude)
                  && parseCoordinate(alert.textFields[1].text, -180, 180, &longitude);

        if (!valid) {
            [SCIUtils showErrorHUDWithDescription:@"Geçersiz koordinat"];
            return;
        }

        // Stored as plain strings with a dot as decimal separator
        [[NSUserDefaults standardUserDefaults] setObject:[NSString stringWithFormat:@"%.6f", latitude] forKey:kLatKey];
        [[NSUserDefaults standardUserDefaults] setObject:[NSString stringWithFormat:@"%.6f", longitude] forKey:kLonKey];

        [SCIUtils showSuccessHUDWithDescription:@"Koordinatlar kaydedildi"];
    }]];

    [topMostController() presentViewController:alert animated:YES completion:nil];
}

@end
