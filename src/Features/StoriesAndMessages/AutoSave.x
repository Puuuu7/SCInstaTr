#import "../../Utils.h"
#import "../../InstagramHeaders.h"
#import "SCIAutoSave.h"

// Auto-save: stories and view-once DM media that are actually viewed are copied into the media vault.
// The hooks only register the views; SCIAutoSave decides what is on screen and what gets saved.

%hook IGStoryPhotoView
- (void)didMoveToWindow {
    %orig;

    if (self.window) {
        [SCIAutoSave trackStoryView:self];
    }
}
%end

%hook IGStoryModernVideoView
- (void)didMoveToWindow {
    %orig;

    if (self.window) {
        [SCIAutoSave trackStoryView:self];
    }
}
%end

%hook IGStoryVideoView
- (void)didMoveToWindow {
    %orig;

    if (self.window) {
        [SCIAutoSave trackStoryView:self];
    }
}
%end

// View-once / replayable DM photos and videos
%hook IGDirectVisualMessageViewerController
- (void)viewDidAppear:(BOOL)animated {
    %orig;

    [SCIAutoSave directViewerDidAppear:self];
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;

    [SCIAutoSave directViewerDidDisappear:self];
}
%end
