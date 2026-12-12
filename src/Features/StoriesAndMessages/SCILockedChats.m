#import "SCILockedChats.h"
#import "../SCIRuntimeHelpers.h"
#import "../../Utils.h"
#import <LocalAuthentication/LocalAuthentication.h>

static NSString * const kEntriesKey = @"locked_chats";
static const NSInteger kRowCoverTag = 0x5C1C0;
static const NSTimeInterval kGraceAfterLeaving = 45.0;

// MARK: - Overlay shown over a locked thread

@interface SCIChatLockOverlay : UIView
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, weak) UIViewController *controller;
@property (nonatomic, strong, nullable) LAContext *context;
@property (nonatomic, copy) void (^onUnlock)(void);
@property (nonatomic, copy) void (^onBack)(void);
@end

@implementation SCIChatLockOverlay

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        // Fully opaque: the conversation must not shine through
        self.backgroundColor = [UIColor systemBackgroundColor];

        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.fill"]];
        icon.tintColor = [UIColor secondaryLabelColor];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        [icon.widthAnchor constraintEqualToConstant:44].active = YES;
        [icon.heightAnchor constraintEqualToConstant:44].active = YES;

        UILabel *label = [[UILabel alloc] init];
        label.text = @"Bu sohbet kilitli";
        label.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
        label.textColor = [UIColor labelColor];
        label.textAlignment = NSTextAlignmentCenter;

        __weak typeof(self) weakSelf = self;

        UIButtonConfiguration *unlockConfig = [UIButtonConfiguration filledButtonConfiguration];
        unlockConfig.title = @"Kilidi aç";
        UIButton *unlock = [UIButton buttonWithConfiguration:unlockConfig primaryAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            if (weakSelf.onUnlock) weakSelf.onUnlock();
        }]];

        UIButtonConfiguration *backConfig = [UIButtonConfiguration plainButtonConfiguration];
        backConfig.title = @"Geri dön";
        UIButton *back = [UIButton buttonWithConfiguration:backConfig primaryAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            if (weakSelf.onBack) weakSelf.onBack();
        }]];

        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label, unlock, back]];
        stack.axis = UILayoutConstraintAxisVertical;
        stack.alignment = UIStackViewAlignmentCenter;
        stack.spacing = 14;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:stack];

        [NSLayoutConstraint activateConstraints:@[
            [stack.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [stack.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:-30]
        ]];
    }
    return self;
}

@end


// MARK: - Gesture recognizer used to reach the lock menus

@interface SCISecretLongPress : UILongPressGestureRecognizer
@property (nonatomic) BOOL forThread;
@end

@implementation SCISecretLongPress
@end


// MARK: - State

static NSMutableDictionary<NSString *, NSDate *> *unlockedUntil;
static NSMutableDictionary<NSString *, SCIChatLockOverlay *> *overlays;
static NSSet<NSString *> *lockedSetCache;
static BOOL revealed = NO;
static __weak UIViewController *weakInbox;

// MARK: - Helpers

static void SCICollectTopLabels(UIView *view, CGFloat maxY, NSMutableArray<UILabel *> *out, NSInteger depth) {
    if (!view || depth > 14 || view.hidden) return;

    if ([view isKindOfClass:[UILabel class]]) {
        UILabel *label = (UILabel *)view;
        if (label.text.length > 0 && label.alpha > 0.05) {
            CGRect frame = [label convertRect:label.bounds toView:nil];
            if (frame.origin.y < maxY && frame.origin.y >= 0) {
                [out addObject:label];
            }
        }
    }

    for (UIView *child in view.subviews) {
        SCICollectTopLabels(child, maxY, out, depth + 1);
    }
}

@implementation SCILockedChats

+ (void)ensureState {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        unlockedUntil = [NSMutableDictionary dictionary];
        overlays = [NSMutableDictionary dictionary];

        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

        [center addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
            // Leaving the app locks everything again
            [unlockedUntil removeAllObjects];
            revealed = NO;
        }];

        [center addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
            if (![SCIUtils getBoolPref:@"chat_lock"]) return;

            UIViewController *root = SCIActiveWindow().rootViewController;
            UIViewController *thread = SCIFindViewController(root, NSClassFromString(@"IGDirectThreadViewController"));

            if (thread && thread.isViewLoaded && thread.view.window) {
                [self gateThreadController:thread];
            }
        }];
    });
}

// MARK: - Stored list

+ (NSArray<NSDictionary<NSString *, NSString *> *> *)entries {
    NSArray *stored = [[NSUserDefaults standardUserDefaults] arrayForKey:kEntriesKey];
    NSMutableArray *valid = [NSMutableArray array];

    for (id item in stored) {
        if ([item isKindOfClass:[NSDictionary class]] && [item[@"id"] isKindOfClass:[NSString class]]) {
            [valid addObject:item];
        }
    }

    return valid;
}

+ (void)saveEntries:(NSArray *)entries {
    [[NSUserDefaults standardUserDefaults] setObject:entries forKey:kEntriesKey];

    @synchronized (self) {
        lockedSetCache = nil;
    }
}

+ (BOOL)isLockedIdentifier:(NSString *)identifier {
    if (identifier.length == 0) return NO;

    @synchronized (self) {
        if (!lockedSetCache) {
            NSMutableSet *set = [NSMutableSet set];
            for (NSDictionary *entry in [self entries]) {
                [set addObject:entry[@"id"]];
            }
            lockedSetCache = set;
        }

        return [lockedSetCache containsObject:identifier];
    }
}

+ (void)addIdentifier:(NSString *)identifier name:(NSString *)name {
    if (identifier.length == 0 || [self isLockedIdentifier:identifier]) return;

    NSMutableArray *entries = [[self entries] mutableCopy];
    [entries addObject:@{@"id": identifier, @"name": name ?: @""}];
    [self saveEntries:entries];
}

+ (void)removeIdentifier:(NSString *)identifier {
    NSMutableArray *entries = [NSMutableArray array];
    for (NSDictionary *entry in [self entries]) {
        if (![entry[@"id"] isEqualToString:identifier]) {
            [entries addObject:entry];
        }
    }
    [self saveEntries:entries];
}

// The inbox shows the real name, so the stored label is refreshed whenever it differs
+ (void)noteName:(NSString *)name forIdentifier:(NSString *)identifier {
    if (name.length == 0 || identifier.length == 0) return;

    NSArray *entries = [self entries];
    NSMutableArray *updated = nil;

    for (NSUInteger index = 0; index < entries.count; index++) {
        NSDictionary *entry = entries[index];
        if (![entry[@"id"] isEqualToString:identifier]) continue;
        if ([entry[@"name"] isEqualToString:name]) return;

        updated = [entries mutableCopy];
        updated[index] = @{@"id": identifier, @"name": name};
        break;
    }

    if (updated) [self saveEntries:updated];
}

// MARK: - Identifiers and names

+ (NSString *)identifierForThreadObject:(id)object {
    if (!object) return nil;

    for (NSString *key in @[@"threadId", @"threadKey"]) {
        id value = SCIReadValue(object, key);
        if (!value) continue;

        NSString *direct = SCIStringFromIdentifier(value);
        if (direct) return direct;

        // A wrapper object (thread key): look for an id inside it
        for (NSString *inner in @[@"threadId", @"serverId", @"id"]) {
            NSString *nested = SCIStringFromIdentifier(SCIReadValue(value, inner));
            if (nested) return nested;
        }
    }

    return nil;
}

+ (NSString *)displayNameForThreadController:(UIViewController *)controller {
    NSString *title = controller.navigationItem.title ?: controller.title;
    if (title.length > 0) return title;

    UIWindow *window = controller.view.window ?: SCIActiveWindow();
    if (!window) return nil;

    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    SCICollectTopLabels(window, 160, labels, 0);

    UILabel *best = nil;
    for (UILabel *label in labels) {
        if (!best || label.font.pointSize > best.font.pointSize) {
            best = label;
        }
    }

    return best.text;
}

// MARK: - Authentication

+ (id)authenticateWithReason:(NSString *)reason completion:(void (^)(BOOL))completion {
    LAContext *context = [[LAContext alloc] init];
    NSError *policyError;

    if (![context canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&policyError]) {
        NSLog(@"[SCInsta] Chat lock: authentication unavailable: %@", policyError);
        [SCIUtils showErrorHUDWithDescription:@"Sohbet kilidi için cihazda Face ID veya şifre ayarlı olmalı"];
        completion(NO);
        return nil;
    }

    [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication
            localizedReason:reason
                      reply:^(BOOL success, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(success);
        });
    }];

    return context;
}

// MARK: - Thread screen

+ (void)removeOverlayForIdentifier:(NSString *)identifier {
    SCIChatLockOverlay *overlay = overlays[identifier];
    [overlay removeFromSuperview];
    [overlays removeObjectForKey:identifier];
}

+ (void)promptForOverlay:(SCIChatLockOverlay *)overlay {
    // Already waiting for the system prompt
    if (!overlay || overlay.context) return;

    NSString *identifier = overlay.identifier;

    id context = [self authenticateWithReason:@"Kilitli sohbetin kilidini aç" completion:^(BOOL success) {
        overlay.context = nil;

        if (success) {
            unlockedUntil[identifier] = [NSDate distantFuture];
            [self removeOverlayForIdentifier:identifier];
        }
    }];

    // The completion may already have run (authentication unavailable)
    if (context && overlays[identifier] == overlay) {
        overlay.context = context;
    }
}

+ (void)leaveThreadForOverlay:(SCIChatLockOverlay *)overlay {
    if (!overlay) return;

    UIViewController *controller = overlay.controller;

    [overlay.context invalidate];
    overlay.context = nil;
    [self removeOverlayForIdentifier:overlay.identifier];

    if (!controller) return;

    UINavigationController *navigation = controller.navigationController;
    NSUInteger index = navigation ? [navigation.viewControllers indexOfObject:controller] : NSNotFound;

    if (navigation && index != NSNotFound && index > 0) {
        [navigation popToViewController:navigation.viewControllers[index - 1] animated:YES];
    }
    else {
        [controller dismissViewControllerAnimated:YES completion:nil];
    }
}

+ (void)gateThreadController:(UIViewController *)controller {
    [self ensureState];

    if (![SCIUtils getBoolPref:@"chat_lock"]) return;

    NSString *identifier = [self identifierForThreadObject:controller];
    if (![self isLockedIdentifier:identifier]) return;

    NSDate *until = unlockedUntil[identifier];
    if (until && until.timeIntervalSinceNow > 0) return;

    if (overlays[identifier]) return;

    UIView *host = controller.view.window ?: SCIActiveWindow() ?: controller.view;
    if (!host) return;

    SCIChatLockOverlay *overlay = [[SCIChatLockOverlay alloc] initWithFrame:host.bounds];
    overlay.identifier = identifier;
    overlay.controller = controller;

    __weak SCIChatLockOverlay *weakOverlay = overlay;
    overlay.onUnlock = ^{ [self promptForOverlay:weakOverlay]; };
    overlay.onBack = ^{ [self leaveThreadForOverlay:weakOverlay]; };

    [host addSubview:overlay];
    overlays[identifier] = overlay;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self promptForOverlay:overlays[identifier]];
    });
}

+ (void)threadControllerDidDisappear:(UIViewController *)controller {
    [self ensureState];

    NSString *identifier = [self identifierForThreadObject:controller];
    if (identifier.length == 0) return;

    SCIChatLockOverlay *overlay = overlays[identifier];
    if (overlay && overlay.controller == controller) {
        [overlay.context invalidate];
        overlay.context = nil;
        [self removeOverlayForIdentifier:identifier];
    }

    // Short grace period so that going back and forth does not ask again every time
    if (unlockedUntil[identifier]) {
        unlockedUntil[identifier] = [NSDate dateWithTimeIntervalSinceNow:kGraceAfterLeaving];
    }
}

// MARK: - Secret gesture (the only way in: no buttons, no settings rows)

+ (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}

+ (void)installSecretGestureOnView:(UIView *)view forThread:(BOOL)forThread {
    if (!view) return;

    for (UIGestureRecognizer *existing in view.gestureRecognizers) {
        if ([existing isKindOfClass:[SCISecretLongPress class]]) return;
    }

    // Three fingers held for a little over a second: not used by iOS or Instagram
    SCISecretLongPress *press = [[SCISecretLongPress alloc] initWithTarget:self action:@selector(secretGestureFired:)];
    press.forThread = forThread;
    press.numberOfTouchesRequired = 3;
    press.minimumPressDuration = 1.2;
    press.allowableMovement = 60;
    press.cancelsTouchesInView = NO;
    press.delegate = (id<UIGestureRecognizerDelegate>)self;

    [view addGestureRecognizer:press];
}

+ (void)secretGestureFired:(SCISecretLongPress *)press {
    if (press.state != UIGestureRecognizerStateBegan) return;

    [self ensureState];

    // A tiny tick so that you know it registered, nothing visible
    UIImpactFeedbackGenerator *feedback = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [feedback impactOccurred];

    if (press.forThread) {
        [self presentThreadMenu];
    }
    else {
        [self presentManager];
    }
}

// Inside a thread: lock it, or remove its lock
+ (void)presentThreadMenu {
    UIViewController *root = SCIActiveWindow().rootViewController;
    UIViewController *thread = SCIFindViewController(topMostController(), NSClassFromString(@"IGDirectThreadViewController"))
                            ?: SCIFindViewController(root, NSClassFromString(@"IGDirectThreadViewController"));

    if (!thread || !thread.isViewLoaded || !thread.view.window) {
        NSLog(@"[SCInsta] Chat lock: no visible thread for the gesture");
        return;
    }

    NSString *identifier = [self identifierForThreadObject:thread];
    if (identifier.length == 0) {
        NSLog(@"[SCInsta] Chat lock: thread id could not be read");
        return;
    }

    NSString *name = [self displayNameForThreadController:thread] ?: @"Sohbet";
    BOOL locked = [self isLockedIdentifier:identifier];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Sohbet kilidi"
                                                                   message:(locked ? @"Bu sohbet kilitli." : @"Bu sohbeti açmak için Face ID / şifre istensin mi?")
                                                            preferredStyle:UIAlertControllerStyleAlert];

    if (locked) {
        [alert addAction:[UIAlertAction actionWithTitle:@"Kilidi kaldır" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            [self authenticateWithReason:@"Sohbet kilidini kaldır" completion:^(BOOL success) {
                if (success) [self removeIdentifier:identifier];
            }];
        }]];
    }
    else {
        [alert addAction:[UIAlertAction actionWithTitle:@"Kilitle" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self addIdentifier:identifier name:name];

            // You are already inside, so no prompt until you leave
            unlockedUntil[identifier] = [NSDate distantFuture];
        }]];
    }

    [alert addAction:[UIAlertAction actionWithTitle:@"Kilitli sohbetleri yönet" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self presentManager];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];

    [topMostController() presentViewController:alert animated:YES completion:nil];
}

// MARK: - Inbox list

+ (void)inboxDidAppear:(UIViewController *)inbox {
    weakInbox = inbox;
}

+ (BOOL)isConcealedViewModel:(id)viewModel {
    if (revealed) return NO;
    if (![SCIUtils getBoolPref:@"chat_lock"]) return NO;

    return [self isLockedIdentifier:[self identifierForThreadObject:viewModel]];
}

+ (BOOL)shouldCollapseViewModel:(id)viewModel {
    if (![SCIUtils getBoolPref:@"chat_lock_hide_rows"]) return NO;

    return [self isConcealedViewModel:viewModel];
}

+ (void)applyToInboxCell:(id)cellObject viewModel:(id)viewModel {
    if (![cellObject isKindOfClass:[UICollectionViewCell class]]) return;
    UICollectionViewCell *cell = cellObject;

    // Cells are reused: undo what was applied before
    UIView *previous = [cell viewWithTag:kRowCoverTag];
    if (previous) {
        [previous removeFromSuperview];
        cell.contentView.hidden = NO;
    }

    if (![self isConcealedViewModel:viewModel]) return;

    NSString *identifier = [self identifierForThreadObject:viewModel];
    [self noteName:SCIStringFromIdentifier(SCIReadValue(viewModel, @"nameText")) forIdentifier:identifier];

    if ([SCIUtils getBoolPref:@"chat_lock_hide_rows"]) {
        UIView *marker = [[UIView alloc] initWithFrame:CGRectZero];
        marker.tag = kRowCoverTag;
        marker.hidden = YES;
        [cell addSubview:marker];

        cell.contentView.hidden = YES;
        return;
    }

    UIVisualEffectView *cover = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterial]];
    cover.tag = kRowCoverTag;
    cover.frame = cell.bounds;
    cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    UILabel *label = [[UILabel alloc] init];
    label.text = @"  Kilitli sohbet";
    label.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    label.textColor = [UIColor secondaryLabelColor];
    label.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.fill"]];
    icon.tintColor = [UIColor secondaryLabelColor];
    icon.translatesAutoresizingMaskIntoConstraints = NO;

    [cover.contentView addSubview:icon];
    [cover.contentView addSubview:label];

    [NSLayoutConstraint activateConstraints:@[
        [icon.leadingAnchor constraintEqualToAnchor:cover.contentView.leadingAnchor constant:20],
        [icon.centerYAnchor constraintEqualToAnchor:cover.contentView.centerYAnchor],
        [label.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:4],
        [label.centerYAnchor constraintEqualToAnchor:cover.contentView.centerYAnchor]
    ]];

    [cell addSubview:cover];
}

+ (void)reloadInbox {
    UIViewController *inbox = weakInbox;
    if (!inbox || !inbox.isViewLoaded) return;

    UICollectionView *collectionView = (UICollectionView *)SCIFindSubview(inbox.view, [UICollectionView class], 8);
    if (!collectionView) return;

    @try {
        [collectionView.collectionViewLayout invalidateLayout];
        [collectionView reloadData];
    } @catch (NSException *exception) {
        NSLog(@"[SCInsta] Chat lock: could not refresh the inbox: %@", exception);
    }
}

// MARK: - Settings actions

+ (void)presentManager {
    [self ensureState];

    void (^open)(void) = ^{
        UIViewController *top = topMostController();
        SCILockedChatsViewController *list = [[SCILockedChatsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];

        if (top.navigationController) {
            [top.navigationController pushViewController:list animated:YES];
        }
        else {
            [top presentViewController:[[UINavigationController alloc] initWithRootViewController:list] animated:YES completion:nil];
        }
    };

    if ([self entries].count == 0) {
        open();
        return;
    }

    [self authenticateWithReason:@"Kilitli sohbetleri yönet" completion:^(BOOL success) {
        if (success) open();
    }];
}

+ (void)revealForThisSession {
    [self ensureState];

    if ([self entries].count == 0) {
        [SCIUtils showErrorHUDWithDescription:@"Henüz kilitli sohbet yok"];
        return;
    }

    [self authenticateWithReason:@"Kilitli sohbetleri göster" completion:^(BOOL success) {
        if (!success) return;

        revealed = YES;
        [self reloadInbox];
        [SCIUtils showSuccessHUDWithDescription:@"Instagram'dan çıkana kadar gösteriliyor"];
    }];
}

@end


// MARK: - Manager screen

@interface SCILockedChatsViewController ()
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *items;
@end

@implementation SCILockedChatsViewController

// Sections: 0 = options, 1 = locked chats
- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"Kilitli sohbetler";
    self.items = [[SCILockedChats entries] mutableCopy];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 3;
    return MAX((NSInteger)self.items.count, 1);
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? @"Sohbetler" : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) {
        return self.items.count > 0 ? @"Kilidi kaldırmak için satırı sola kaydır." : @"Kilitli sohbet yok. Bir sohbetin içinde üç parmağınla yaklaşık bir saniye basılı tut.";
    }
    return nil;
}

- (void)switchChanged:(UISwitch *)sender {
    NSString *key = sender.tag == 0 ? @"chat_lock" : @"chat_lock_hide_rows";
    [[NSUserDefaults standardUserDefaults] setBool:sender.isOn forKey:key];

    if (sender.tag == 1) {
        [SCILockedChats reloadInbox];
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];

        if (indexPath.row < 2) {
            cell.textLabel.text = indexPath.row == 0 ? @"Sohbet kilidi açık" : @"Satırları listeden gizle";
            cell.selectionStyle = UITableViewCellSelectionStyleNone;

            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.tag = indexPath.row;
            toggle.on = [SCIUtils getBoolPref:(indexPath.row == 0 ? @"chat_lock" : @"chat_lock_hide_rows")];
            [toggle addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
        }
        else {
            cell.textLabel.text = @"Instagram'dan çıkana kadar göster";
            cell.textLabel.textColor = self.view.tintColor;
        }
        return cell;
    }

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    if (self.items.count == 0) {
        cell.textLabel.text = @"—";
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        return cell;
    }

    NSDictionary *entry = self.items[indexPath.row];
    NSString *name = entry[@"name"];
    NSString *identifier = entry[@"id"];

    cell.textLabel.text = name.length > 0 ? name : @"Sohbet";
    cell.detailTextLabel.text = [NSString stringWithFormat:@"Kimlik …%@", identifier.length > 6 ? [identifier substringFromIndex:identifier.length - 6] : identifier];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];

    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    if (indexPath.section == 0 && indexPath.row == 2) {
        [SCILockedChats revealForThisSession];
    }
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 1 && self.items.count > 0;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete || indexPath.section != 1) return;

    NSDictionary *entry = self.items[indexPath.row];
    [SCILockedChats removeIdentifier:entry[@"id"]];

    [self.items removeObjectAtIndex:indexPath.row];

    if (self.items.count == 0) {
        // The empty placeholder row takes its place
        [tableView reloadSections:[NSIndexSet indexSetWithIndex:1] withRowAnimation:UITableViewRowAnimationAutomatic];
    }
    else {
        [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    }
}

@end
