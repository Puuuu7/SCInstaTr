#import "../../Utils.h"
#import "../../InstagramHeaders.h"
#import "SCILockedChats.h"

// Chat lock hooks. The logic lives in SCILockedChats; everything is keyed on the thread id
// and silently does nothing when Instagram renames the classes used here.

// Opening a locked thread (from the inbox, search, notifications...) asks for authentication
%hook IGDirectThreadViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;

    [SCILockedChats installSecretGestureOnView:self.view forThread:YES];
    [SCILockedChats gateThreadController:self];
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;

    [SCILockedChats threadControllerDidDisappear:self];
}
%end

// Remembers the inbox so that the list can be refreshed after "show locked chats",
// and carries the hidden gesture that opens the manager
%hook IGDirectInboxViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;

    // Only forward-declared in the headers: reach UIViewController API through a cast
    [SCILockedChats installSecretGestureOnView:((UIViewController *)self).view forThread:NO];
    [SCILockedChats inboxDidAppear:(UIViewController *)self];
}
%end

// Blur or hide the rows of locked chats in the inbox list
%hook IGDirectInboxThreadSectionController
- (void)configureCell:(id)cell withViewModel:(id)viewModel {
    %orig;

    [SCILockedChats applyToInboxCell:cell viewModel:viewModel];
}
- (CGSize)sizeForViewModel:(id)viewModel {
    CGSize size = %orig;

    if ([SCILockedChats shouldCollapseViewModel:viewModel]) {
        size.height = 0.1;
    }

    return size;
}
%end
