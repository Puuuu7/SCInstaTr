#import "../../InstagramHeaders.h"
#import "../../Settings/SCISettingsViewController.h"
#import "../Diagnostics/SCIHookHealth.h"

// Show SCInsta tweak settings by holding on the settings/more icon under profile for ~1 second.
// Around Instagram 432 this button moved into Swift (IGProfileNavigation.IGBadgedNavigationButton),
// so the class is resolved at load time instead of by its old ObjC name (see %ctor below).
%group ProfileMoreButton
%hook IGBadgedNavigationButton
- (void)didMoveToWindow {
    %orig;

    // %init(Group, Cls = expr) types self as id: go through UIView for property access
    if ([((UIView *)self).accessibilityIdentifier isEqualToString:@"profile-more-button"]) {
        [self addLongPressGestureRecognizer];
    }

    return;
}

%new - (void)addLongPressGestureRecognizer {
    if ([((UIView *)self).gestureRecognizers count] == 0) {
        NSLog(@"[SCInsta] Adding tweak settings long press gesture recognizer");

        UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
        [self addGestureRecognizer:longPress];
    }
}
%new - (void)handleLongPress:(UILongPressGestureRecognizer *)sender {
    if (sender.state != UIGestureRecognizerStateBegan) return;
    
    NSLog(@"[SCInsta] Tweak settings gesture activated");

    [SCIUtils showSettingsVC:[self window]];
}
%end
%end

// Quick access to tweak settings by holding on home tab button
%hook IGTabBarButton
- (void)didMoveToSuperview {
    %orig;

    // Only work on home/feed tab
    if (![self.accessibilityIdentifier isEqualToString:@"mainfeed-tab"]) return;
    
    if ([SCIUtils getBoolPref:@"settings_shortcut"]) {
        UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
        longPress.minimumPressDuration = 0.3;
        
        // Take precidence over existing gesture recognizers
        for (UIGestureRecognizer *existing in self.gestureRecognizers) {
            [existing requireGestureRecognizerToFail:longPress];
        }
        
        [self addGestureRecognizer:longPress];
    }
}
%new - (void)handleLongPress:(UILongPressGestureRecognizer *)sender {
    if (sender.state != UIGestureRecognizerStateBegan) return;

    [SCIUtils showSettingsVC:[self window]];
}
%end

// The Swift class may not be registered yet when the tweak loads: retry a few times
static void SCIInstallProfileMoreButtonHook(NSInteger attempt) {
    NSString *resolved = nil;
    Class button = [SCIHookHealth resolveClassNamed:@"IGBadgedNavigationButton" resolvedName:&resolved];

    if (button) {
        NSLog(@"[SCInsta] Settings long press attached to %@ (attempt %ld)", resolved, (long)attempt);
        %init(ProfileMoreButton, IGBadgedNavigationButton = button);
        return;
    }

    if (attempt >= 6) {
        NSLog(@"[SCInsta] Profile more button class not found; use the home tab shortcut to open settings");
        return;
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.75 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SCIInstallProfileMoreButtonHook(attempt + 1);
    });
}

%ctor {
    SCIInstallProfileMoreButtonHook(1);
    %init;
}
