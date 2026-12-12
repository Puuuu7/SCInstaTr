#import "SCIReelsUsage.h"
#import "../../Utils.h"
#import "../../InstagramHeaders.h"

static NSString *const kUsageLogKey  = @"reels_usage_log";   // { "yyyy-MM-dd": seconds }
static NSString *const kLimitExtraKey = @"reels_limit_extra"; // { "yyyy-MM-dd": extra seconds from "snooze" }

// State (main thread only)
static BOOL reelsVisible = NO;
static BOOL appActive = YES;
static NSTimer *tickTimer = nil;
static NSDate *lastTick = nil;
static NSTimeInterval pendingSeconds = 0;     // counted, but not saved to defaults yet
static CFAbsoluteTime suppressLimitUntil = 0; // after "Close", don't nag again for a few seconds
static BOOL limitScreenShown = NO;

static NSString *dayKeyForDate(NSDate *date) {
    static NSDateFormatter *formatter;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"yyyy-MM-dd";
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    });
    return [formatter stringFromDate:date];
}

static NSString *formatDuration(NSTimeInterval seconds) {
    NSInteger total = (NSInteger)llround(seconds);
    NSInteger h = total / 3600;
    NSInteger m = (total % 3600) / 60;
    NSInteger s = total % 60;

    if (h > 0) return [NSString stringWithFormat:@"%ld sa %ld dk", (long)h, (long)m];
    if (m > 0) return [NSString stringWithFormat:@"%ld dk %ld sn", (long)m, (long)s];
    return [NSString stringWithFormat:@"%ld sn", (long)s];
}

static NSTimeInterval storedSecondsForKey(NSString *key) {
    NSDictionary *log = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kUsageLogKey];
    return [log[key] doubleValue];
}

static NSTimeInterval extraSecondsToday(void) {
    NSDictionary *extra = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kLimitExtraKey];
    return [extra[dayKeyForDate([NSDate date])] doubleValue];
}

static void addExtraSecondsToday(NSTimeInterval seconds) {
    NSMutableDictionary *extra = [([[NSUserDefaults standardUserDefaults] dictionaryForKey:kLimitExtraKey] ?: @{}) mutableCopy];
    NSString *key = dayKeyForDate([NSDate date]);
    extra[key] = @([extra[key] doubleValue] + seconds);

    // Only today's extension matters, don't keep old ones around
    for (NSString *existing in [extra allKeys]) {
        if (![existing isEqualToString:key]) [extra removeObjectForKey:existing];
    }

    [[NSUserDefaults standardUserDefaults] setObject:extra forKey:kLimitExtraKey];
}

static void flushPending(void) {
    if (pendingSeconds <= 0) return;

    NSMutableDictionary *log = [([[NSUserDefaults standardUserDefaults] dictionaryForKey:kUsageLogKey] ?: @{}) mutableCopy];
    NSString *key = dayKeyForDate([NSDate date]);
    log[key] = @([log[key] doubleValue] + pendingSeconds);
    pendingSeconds = 0;

    // Keep the last 30 days only
    if (log.count > 30) {
        NSArray *sortedKeys = [[log allKeys] sortedArrayUsingSelector:@selector(compare:)];
        for (NSUInteger i = 0; i < sortedKeys.count - 30; i++) {
            [log removeObjectForKey:sortedKeys[i]];
        }
    }

    [[NSUserDefaults standardUserDefaults] setObject:log forKey:kUsageLogKey];
}

static NSTimeInterval secondsTodayTotal(void) {
    return storedSecondsForKey(dayKeyForDate([NSDate date])) + pendingSeconds;
}


// MARK: - Limit screen

@interface SCIReelsLimitViewController : UIViewController
@end

@implementation SCIReelsLimitViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor systemBackgroundColor];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"hourglass"]];
    icon.tintColor = [UIColor systemOrangeColor];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [icon.widthAnchor constraintEqualToConstant:64].active = YES;
    [icon.heightAnchor constraintEqualToConstant:64].active = YES;

    UILabel *title = [[UILabel alloc] init];
    title.text = @"Günlük Reels sınırına ulaşıldı";
    title.font = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 0;

    double limitMinutes = [SCIUtils getDoublePref:@"reels_time_limit_minutes"] + extraSecondsToday() / 60.0;
    UILabel *body = [[UILabel alloc] init];
    body.text = [NSString stringWithFormat:@"Bugün %@ Reels izledin (sınır: %d dk).\n\n\"Kapat\"a dokunup başka bir sekmeye geç. İzlemeye devam edersen bu ekran 15 saniye sonra geri gelir.", formatDuration(secondsTodayTotal()), (int)llround(limitMinutes)];
    body.font = [UIFont systemFontOfSize:16];
    body.textColor = [UIColor secondaryLabelColor];
    body.textAlignment = NSTextAlignmentCenter;
    body.numberOfLines = 0;

    UIButtonConfiguration *snoozeConfig = [UIButtonConfiguration filledButtonConfiguration];
    snoozeConfig.title = @"5 dakika daha ertele";
    snoozeConfig.baseBackgroundColor = [SCIUtils SCIColor_Primary];
    UIButton *snooze = [UIButton buttonWithConfiguration:snoozeConfig primaryAction:nil];
    [snooze addTarget:self action:@selector(snoozeTapped) forControlEvents:UIControlEventTouchUpInside];

    UIButtonConfiguration *closeConfig = [UIButtonConfiguration plainButtonConfiguration];
    closeConfig.title = @"Kapat";
    UIButton *close = [UIButton buttonWithConfiguration:closeConfig primaryAction:nil];
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, title, body, snooze, close]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 16;
    [stack setCustomSpacing:28 afterView:body];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:32],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-32],
    ]];
}

- (void)snoozeTapped {
    addExtraSecondsToday(5 * 60);
    suppressLimitUntil = 0;

    [self dismissViewControllerAnimated:YES completion:^{
        limitScreenShown = NO;
    }];
}

- (void)closeTapped {
    suppressLimitUntil = CFAbsoluteTimeGetCurrent() + 15.0;

    [self dismissViewControllerAnimated:YES completion:^{
        limitScreenShown = NO;
    }];
}

@end

static void presentLimitScreen(void) {
    limitScreenShown = YES;
    flushPending();

    SCIReelsLimitViewController *limitVC = [[SCIReelsLimitViewController alloc] init];
    limitVC.modalPresentationStyle = UIModalPresentationFullScreen;
    limitVC.modalInPresentation = YES;

    // Covering the reels screen fully makes Instagram treat it as "left", which pauses playback
    [topMostController() presentViewController:limitVC animated:YES completion:nil];
}


// MARK: - Timer

static void checkLimit(void) {
    if (![SCIUtils getBoolPref:@"reels_time_limit"]) return;
    if (limitScreenShown) return;
    if (CFAbsoluteTimeGetCurrent() < suppressLimitUntil) return;

    double limitSeconds = [SCIUtils getDoublePref:@"reels_time_limit_minutes"] * 60.0 + extraSecondsToday();

    if (secondsTodayTotal() >= limitSeconds) {
        NSLog(@"[SCInsta] Reels limit reached, showing limit screen");
        presentLimitScreen();
    }
}

static void tick(void) {
    NSDate *now = [NSDate date];
    NSTimeInterval delta = lastTick ? [now timeIntervalSinceDate:lastTick] : 0;
    lastTick = now;

    // Guard against clock changes / stalled run loops
    if (delta < 0) delta = 0;
    if (delta > 3) delta = 3;

    pendingSeconds += delta;
    if (pendingSeconds >= 5) flushPending();

    checkLimit();
}

static void startTimer(void) {
    if (tickTimer) return;

    lastTick = [NSDate date];
    tickTimer = [NSTimer timerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) { tick(); }];
    [[NSRunLoop mainRunLoop] addTimer:tickTimer forMode:NSRunLoopCommonModes];
}

static void stopTimer(void) {
    [tickTimer invalidate];
    tickTimer = nil;
    lastTick = nil;

    flushPending();
}


// MARK: - Public API

@implementation SCIReelsUsage

+ (void)installObserversIfNeeded {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        appActive = ([UIApplication sharedApplication].applicationState == UIApplicationStateActive);

        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

        [center addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
            appActive = NO;
            stopTimer();
        }];
        [center addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
            appActive = YES;
            if (reelsVisible) startTimer();
        }];
    });
}

+ (void)reelsDidAppear {
    [self installObserversIfNeeded];

    reelsVisible = YES;
    if (appActive) startTimer();
}

+ (void)reelsDidDisappear {
    reelsVisible = NO;
    stopTimer();
}

+ (NSTimeInterval)secondsToday {
    return secondsTodayTotal();
}

+ (NSString *)summaryText {
    NSMutableString *text = [NSMutableString string];
    NSCalendar *calendar = [NSCalendar currentCalendar];

    NSDateFormatter *weekdayFormatter = [[NSDateFormatter alloc] init];
    weekdayFormatter.dateFormat = @"EEE d MMM";

    NSTimeInterval weekTotal = 0;

    for (NSInteger offset = 0; offset < 7; offset++) {
        NSDate *date = [calendar dateByAddingUnit:NSCalendarUnitDay value:-offset toDate:[NSDate date] options:0];
        NSTimeInterval seconds = storedSecondsForKey(dayKeyForDate(date)) + (offset == 0 ? pendingSeconds : 0);
        weekTotal += seconds;

        NSString *label = offset == 0 ? @"Bugün" : [weekdayFormatter stringFromDate:date];
        [text appendFormat:@"%@: %@\n", label, seconds > 0 ? formatDuration(seconds) : @"–"];
    }

    [text appendFormat:@"\nSon 7 gün: %@", formatDuration(weekTotal)];
    return text;
}

+ (void)reset {
    pendingSeconds = 0;
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kUsageLogKey];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kLimitExtraKey];
}

+ (void)presentSummaryAlert {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reels kullanımı"
                                                                   message:[self summaryText]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Sıfırla" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [self reset];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleCancel handler:nil]];

    [topMostController() presentViewController:alert animated:YES completion:nil];
}

@end
