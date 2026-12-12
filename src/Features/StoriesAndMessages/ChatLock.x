#import "../../Utils.h"
#import "../../InstagramHeaders.h"
#import "SCILockedChats.h"

// Chat lock hooks. The logic lives in SCILockedChats; everything is keyed on the thread id
// and silently does nothing when Instagram renames the classes used here.

// Opening a locked thread (from the inbox, search, notifications...) asks for authentication
%hook IGDirectThreadViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;

    [SCILockedChats gateThreadController:self];
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;

    [SCILockedChats threadControllerDidDisappear:self];
}
%end

// Remembers the inbox so that the list can be refreshed after "show locked chats"
%hook IGDirectInboxViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;

    [SCILockedChats inboxDidAppear:self];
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
