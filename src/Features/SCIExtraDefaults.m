#import <Foundation/Foundation.h>

// Default values for the settings added on top of SCInsta.
// Registered when the tweak loads; registerDefaults: only adds to the registration domain,
// so this does not clash with the defaults SCInsta registers at app launch.
__attribute__((constructor)) static void SCIRegisterExtraDefaults(void) {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{
        @"vault_require_auth": @(YES),
        @"chat_lock": @(YES),
        @"reels_time_limit_minutes": @(30)
    }];
}
