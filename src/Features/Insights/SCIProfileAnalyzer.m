#import "SCIProfileAnalyzer.h"
#import "../SCIRuntimeHelpers.h"
#import "../../Utils.h"
#import <sys/sysctl.h>

// MARK: - Limits (deliberately conservative)

static NSString * const kAPIBase = @"https://i.instagram.com/api/v1/";
static NSString * const kAppID = @"124024574287414";

static const NSInteger kPageSize = 100;
static const NSInteger kMaxPagesPerList = 100;            // 10,000 accounts per list
static const NSTimeInterval kMinPause = 2.0;              // seconds between two pages
static const NSTimeInterval kMaxPause = 4.5;
static const NSInteger kLongPauseEvery = 10;              // extra rest every 10 pages
static const NSTimeInterval kLongPause = 10.0;
static const NSTimeInterval kMinIntervalBetweenRuns = 15 * 60;
static const NSTimeInterval kBlockDuration = 24 * 60 * 60;
static const NSUInteger kSnapshotsToKeep = 6;

static NSString * const kLastRunKey = @"pa_last_run";
static NSString * const kBlockedUntilKey = @"pa_blocked_until";

// MARK: - Request helpers

static NSString *SCIAnalyzerUserAgent(void) {
    NSString *version = [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"] ?: @"400.0.0";

    char machine[64] = {0};
    size_t size = sizeof(machine);
    sysctlbyname("hw.machine", machine, &size, NULL, 0);
    NSString *device = machine[0] ? [NSString stringWithUTF8String:machine] : @"iPhone14,5";

    NSString *iosVersion = [[UIDevice currentDevice].systemVersion stringByReplacingOccurrencesOfString:@"." withString:@"_"];
    NSString *locale = [NSLocale currentLocale].localeIdentifier ?: @"en_US";
    NSString *language = [[NSLocale preferredLanguages] firstObject] ?: @"en";
    UIScreen *screen = [UIScreen mainScreen];

    return [NSString stringWithFormat:@"Instagram %@ (%@; iOS %@; %@; %@; scale=%.2f; %.0fx%.0f; 0)",
            version, device, iosVersion, locale, language,
            screen.scale, screen.nativeBounds.size.width, screen.nativeBounds.size.height];
}

// "Bearer IGT:2:..." of the logged-in session, the same header the app sends itself
static NSString *SCIAnalyzerAuthHeader(void) {
    id session = SCICurrentUserSession();
    id manager = SCIReadValue(session, @"authHeaderManager");
    id header = SCIReadValue(manager, @"authHeader");

    if ([header isKindOfClass:[NSString class]] && [(NSString *)header length] > 0) {
        return header;
    }
    return nil;
}

// The token ends with a base64 JSON blob that carries the account id (ds_user_id)
static NSString *SCIAnalyzerUserIDFromAuthHeader(NSString *header) {
    if (![header hasPrefix:@"Bearer IGT:"]) return nil;

    NSRange colon = [header rangeOfString:@":" options:NSBackwardsSearch];
    if (colon.location == NSNotFound || colon.location + 1 >= header.length) return nil;

    NSString *base64 = [header substringFromIndex:colon.location + 1];
    while (base64.length % 4 != 0) {
        base64 = [base64 stringByAppendingString:@"="];
    }

    NSData *data = [[NSData alloc] initWithBase64EncodedString:base64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
    if (!data) return nil;

    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![parsed isKindOfClass:[NSDictionary class]]) return nil;

    return SCIStringFromIdentifier(((NSDictionary *)parsed)[@"ds_user_id"]);
}

static NSString *SCIAnalyzerCurrentUserPK(NSString *authHeader) {
    id user = SCIReadValue(SCICurrentUserSession(), @"user");

    NSString *pk = SCIStringFromIdentifier(SCIReadValue(user, @"pk"));
    if (pk.length > 0) return pk;

    return SCIAnalyzerUserIDFromAuthHeader(authHeader);
}

static NSString *SCIAnalyzerDirectory(void) {
    NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [documents stringByAppendingPathComponent:@"SCInstaAnalyzer"];
}


// MARK: - Snapshots

@interface SCIAnalyzerStore : NSObject
+ (NSArray<NSString *> *)snapshotPaths;                         // oldest first
+ (nullable NSDictionary *)loadPath:(NSString *)path;
+ (BOOL)saveSnapshot:(NSDictionary *)snapshot;
+ (nullable NSDictionary *)latestSnapshotForUserPK:(NSString *)pk excludingPath:(NSString * _Nullable * _Nullable)excluded;
@end

@implementation SCIAnalyzerStore

+ (NSArray<NSString *> *)snapshotPaths {
    NSString *directory = SCIAnalyzerDirectory();
    NSArray<NSString *> *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:directory error:nil] ?: @[];

    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (NSString *name in [names sortedArrayUsingSelector:@selector(compare:)]) {
        if ([name hasPrefix:@"snapshot-"] && [name hasSuffix:@".json"]) {
            [paths addObject:[directory stringByAppendingPathComponent:name]];
        }
    }
    return paths;
}

+ (NSDictionary *)loadPath:(NSString *)path {
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return nil;

    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [parsed isKindOfClass:[NSDictionary class]] ? parsed : nil;
}

+ (BOOL)saveSnapshot:(NSDictionary *)snapshot {
    NSString *directory = SCIAnalyzerDirectory();
    NSFileManager *manager = [NSFileManager defaultManager];

    [manager createDirectoryAtPath:directory
       withIntermediateDirectories:YES
                        attributes:@{NSFileProtectionKey: NSFileProtectionCompleteUntilFirstUserAuthentication}
                             error:nil];

    NSData *data = [NSJSONSerialization dataWithJSONObject:snapshot options:0 error:nil];
    if (!data) return NO;

    NSString *name = [NSString stringWithFormat:@"snapshot-%010lld.json", (long long)[snapshot[@"takenAt"] doubleValue]];
    NSString *path = [directory stringByAppendingPathComponent:name];

    BOOL written = [data writeToFile:path
                             options:NSDataWritingAtomic | NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication
                               error:nil];

    // Keep only the most recent snapshots
    NSArray<NSString *> *paths = [self snapshotPaths];
    if (paths.count > kSnapshotsToKeep) {
        for (NSString *old in [paths subarrayWithRange:NSMakeRange(0, paths.count - kSnapshotsToKeep)]) {
            [manager removeItemAtPath:old error:nil];
        }
    }

    return written;
}

// The newest snapshot of this account. `excluded` is skipped (used to find "the one before").
+ (NSDictionary *)latestSnapshotForUserPK:(NSString *)pk excludingPath:(NSString **)excluded {
    NSArray<NSString *> *paths = [[self snapshotPaths] reverseObjectEnumerator].allObjects;

    for (NSString *path in paths) {
        if (excluded && *excluded && [path isEqualToString:*excluded]) continue;

        NSDictionary *snapshot = [self loadPath:path];
        if ([snapshot[@"userPk"] isEqualToString:pk]) {
            if (excluded) *excluded = path;
            return snapshot;
        }
    }

    return nil;
}

@end


// MARK: - One analysis run

@interface SCIAnalyzerRun : NSObject
@property (nonatomic, copy) NSString *userPK;
@property (nonatomic, copy) NSString *authHeader;
@property (nonatomic) BOOL cancelled;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, copy) void (^progress)(NSString *text);
@property (nonatomic, copy) void (^finished)(NSDictionary * _Nullable snapshot, NSString * _Nullable error);
- (void)start;
@end

@implementation SCIAnalyzerRun {
    NSMutableDictionary<NSString *, NSDictionary *> *_followers;
    NSMutableDictionary<NSString *, NSDictionary *> *_following;
}

- (void)start {
    NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    configuration.timeoutIntervalForRequest = 25;
    self.session = [NSURLSession sessionWithConfiguration:configuration];

    _followers = [NSMutableDictionary dictionary];
    _following = [NSMutableDictionary dictionary];

    [self fetchList:@"followers" into:_followers maxID:nil page:0 attempt:0 completion:^(NSString *error) {
        if (error) { [self finishWithError:error]; return; }

        [self pauseThen:^{
            [self fetchList:@"following" into:self->_following maxID:nil page:0 attempt:0 completion:^(NSString *error2) {
                if (error2) { [self finishWithError:error2]; return; }

                NSDictionary *snapshot = @{
                    @"takenAt": @((long long)[[NSDate date] timeIntervalSince1970]),
                    @"userPk": self.userPK,
                    @"followers": self->_followers,
                    @"following": self->_following
                };
                [self finishWithSnapshot:snapshot];
            }];
        } extra:NO];
    }];
}

- (void)finishWithError:(NSString *)error {
    [self.session finishTasksAndInvalidate];
    dispatch_async(dispatch_get_main_queue(), ^{
        self.finished(nil, error);
    });
}

- (void)finishWithSnapshot:(NSDictionary *)snapshot {
    [self.session finishTasksAndInvalidate];
    dispatch_async(dispatch_get_main_queue(), ^{
        self.finished(snapshot, nil);
    });
}

- (void)pauseThen:(void (^)(void))block extra:(BOOL)extra {
    double span = kMaxPause - kMinPause;
    NSTimeInterval delay = kMinPause + (arc4random_uniform(1000) / 1000.0) * span;
    if (extra) delay += kLongPause;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), block);
}

- (void)fetchList:(NSString *)kind
             into:(NSMutableDictionary<NSString *, NSDictionary *> *)target
            maxID:(NSString *)maxID
             page:(NSInteger)page
          attempt:(NSInteger)attempt
       completion:(void (^)(NSString *error))completion {

    if (self.cancelled) { completion(@"İptal edildi"); return; }

    if (page >= kMaxPagesPerList) {
        completion(@"Liste çok büyük, güvenlik için analiz durduruldu (üst sınır 10.000 hesap).");
        return;
    }

    NSURLComponents *components = [NSURLComponents componentsWithString:
                                   [NSString stringWithFormat:@"%@friendships/%@/%@/", kAPIBase, self.userPK, kind]];
    NSMutableArray<NSURLQueryItem *> *query = [NSMutableArray arrayWithArray:@[
        [NSURLQueryItem queryItemWithName:@"count" value:[@(kPageSize) stringValue]],
        [NSURLQueryItem queryItemWithName:@"search_surface" value:@"follow_list_page"]
    ]];
    if (maxID.length > 0) {
        [query addObject:[NSURLQueryItem queryItemWithName:@"max_id" value:maxID]];
    }
    components.queryItems = query;

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:components.URL];
    request.HTTPMethod = @"GET";
    [request setValue:SCIAnalyzerUserAgent() forHTTPHeaderField:@"User-Agent"];
    [request setValue:kAppID forHTTPHeaderField:@"X-IG-App-ID"];
    [request setValue:@"WIFI" forHTTPHeaderField:@"X-IG-Connection-Type"];
    [request setValue:self.authHeader forHTTPHeaderField:@"Authorization"];
    [request setValue:([[NSLocale preferredLanguages] firstObject] ?: @"en-US") forHTTPHeaderField:@"Accept-Language"];

    NSString *label = [kind isEqualToString:@"followers"] ? @"Takipçiler" : @"Takip edilenler";

    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.cancelled) { completion(@"İptal edildi"); return; }

            NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;

            NSDictionary *json = nil;
            if (data.length > 0) {
                id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                if ([parsed isKindOfClass:[NSDictionary class]]) json = parsed;
            }

            // Rate limiting / checkpoint: stop for good, no retries
            NSString *blockMessage = [SCIAnalyzerRun blockReasonForStatus:status json:json];
            if (blockMessage) {
                [[NSUserDefaults standardUserDefaults] setDouble:[[NSDate date] timeIntervalSince1970] + kBlockDuration forKey:kBlockedUntilKey];
                completion(blockMessage);
                return;
            }

            if (status == 401 || status == 403) {
                completion(@"Instagram oturumu doğrulanamadı. Uygulamadan çıkıp tekrar giriş yapmayı dene.");
                return;
            }

            BOOL transient = (error != nil) || status >= 500 || status == 0;
            if (transient) {
                if (attempt < 1) {
                    // One slow retry, then give up
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        [self fetchList:kind into:target maxID:maxID page:page attempt:attempt + 1 completion:completion];
                    });
                    return;
                }
                completion(@"Bağlantı sorunu nedeniyle analiz tamamlanamadı. Kayıt oluşturulmadı.");
                return;
            }

            NSArray *users = json[@"users"];
            if (status != 200 || ![users isKindOfClass:[NSArray class]]) {
                completion([NSString stringWithFormat:@"Instagram beklenmedik bir yanıt verdi (kod %ld). Bu sürümde çalışmıyor olabilir.", (long)status]);
                return;
            }

            for (id item in users) {
                if (![item isKindOfClass:[NSDictionary class]]) continue;

                NSDictionary *user = item;
                NSString *pk = SCIStringFromIdentifier(user[@"pk"]) ?: SCIStringFromIdentifier(user[@"pk_id"]) ?: SCIStringFromIdentifier(user[@"id"]);
                NSString *username = [user[@"username"] isKindOfClass:[NSString class]] ? user[@"username"] : nil;
                if (pk.length == 0 || username.length == 0) continue;

                NSString *fullName = [user[@"full_name"] isKindOfClass:[NSString class]] ? user[@"full_name"] : @"";
                target[pk] = @{@"u": username, @"n": fullName};
            }

            if (self.progress) {
                self.progress([NSString stringWithFormat:@"%@: %lu hesap alındı…", label, (unsigned long)target.count]);
            }

            NSString *next = SCIStringFromIdentifier(json[@"next_max_id"]);
            if (next.length == 0) {
                completion(nil);
                return;
            }

            BOOL longRest = ((page + 1) % kLongPauseEvery) == 0;
            [self pauseThen:^{
                [self fetchList:kind into:target maxID:next page:page + 1 attempt:0 completion:completion];
            } extra:longRest];
        });
    }] resume];
}

+ (NSString *)blockReasonForStatus:(NSInteger)status json:(NSDictionary *)json {
    // Successful pages never count as a limit
    BOOL failed = (status != 200) || [json[@"status"] isEqual:@"fail"];
    if (!failed) return nil;

    NSString *message = [json[@"message"] isKindOfClass:[NSString class]] ? [json[@"message"] lowercaseString] : @"";
    NSString *errorType = [json[@"error_type"] isKindOfClass:[NSString class]] ? [json[@"error_type"] lowercaseString] : @"";
    NSString *combined = [message stringByAppendingString:errorType];

    BOOL limited = (status == 429)
        || [combined containsString:@"checkpoint"]
        || [combined containsString:@"challenge"]
        || [combined containsString:@"feedback_required"]
        || [combined containsString:@"spam"]
        || [combined containsString:@"wait a few minutes"]
        || [combined containsString:@"rate"];

    if (!limited) return nil;

    return @"Instagram istekleri sınırladı. Hesabını korumak için analizi 24 saat boyunca kapattım. Instagram'ı normal kullanmaya devam edebilirsin.";
}

@end


// MARK: - Entry points

@implementation SCIProfileAnalyzer

+ (void)presentAlertTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleDefault handler:nil]];
    [topMostController() presentViewController:alert animated:YES completion:nil];
}

+ (void)showReport:(SCIProfileReportViewController *)report {
    UIViewController *top = topMostController();

    if (top.navigationController) {
        [top.navigationController pushViewController:report animated:YES];
    }
    else {
        [top presentViewController:[[UINavigationController alloc] initWithRootViewController:report] animated:YES completion:nil];
    }
}

+ (void)startAnalysisFromCurrentController {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];

    double blockedUntil = [defaults doubleForKey:kBlockedUntilKey];
    if (blockedUntil > now) {
        NSInteger hours = (NSInteger)ceil((blockedUntil - now) / 3600.0);
        [self presentAlertTitle:@"Analiz geçici olarak kapalı"
                        message:[NSString stringWithFormat:@"Instagram daha önce istekleri sınırladı. Hesabını korumak için yaklaşık %ld saat sonra tekrar dene.", (long)hours]];
        return;
    }

    double lastRun = [defaults doubleForKey:kLastRunKey];
    if (lastRun > 0 && now - lastRun < kMinIntervalBetweenRuns) {
        NSInteger minutes = (NSInteger)ceil((kMinIntervalBetweenRuns - (now - lastRun)) / 60.0);
        [self presentAlertTitle:@"Biraz bekle"
                        message:[NSString stringWithFormat:@"Son analizden bu yana az zaman geçti. Hesap güvenliği için en az 15 dakika ara gerekir; yaklaşık %ld dakika sonra tekrar dene.", (long)minutes]];
        return;
    }

    NSString *authHeader = SCIAnalyzerAuthHeader();
    NSString *pk = authHeader ? SCIAnalyzerCurrentUserPK(authHeader) : nil;
    if (!authHeader || pk.length == 0) {
        [self presentAlertTitle:@"Analiz yapılamıyor"
                        message:@"Instagram oturum bilgisi bu sürümde okunamadı."];
        return;
    }

    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Profil analizi"
                                                                     message:@"Takipçi ve takip ettiklerin listesi, Instagram uygulamasının kendi isteğiyle sayfa sayfa ve yavaş aralıklarla çekilir. Hesabın büyüklüğüne göre birkaç dakika sürer; bu sırada uygulamayı açık tut.\n\nHer ekstra istek Instagram'ın hesabını kısıtlama olasılığını biraz artırır. Sınır görülürse analiz kendini durdurur. Devam edilsin mi?"
                                                              preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:@"Vazgeç" style:UIAlertActionStyleCancel handler:nil]];
    [confirm addAction:[UIAlertAction actionWithTitle:@"Başlat" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self runAnalysisWithAuthHeader:authHeader userPK:pk];
    }]];
    [topMostController() presentViewController:confirm animated:YES completion:nil];
}

+ (void)runAnalysisWithAuthHeader:(NSString *)authHeader userPK:(NSString *)pk {
    [[NSUserDefaults standardUserDefaults] setDouble:[[NSDate date] timeIntervalSince1970] forKey:kLastRunKey];

    SCIAnalyzerRun *run = [[SCIAnalyzerRun alloc] init];
    run.userPK = pk;
    run.authHeader = authHeader;

    UIAlertController *progressAlert = [UIAlertController alertControllerWithTitle:@"Analiz sürüyor"
                                                                           message:@"Hazırlanıyor…"
                                                                    preferredStyle:UIAlertControllerStyleAlert];
    [progressAlert addAction:[UIAlertAction actionWithTitle:@"İptal" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        run.cancelled = YES;
    }]];

    __weak UIAlertController *weakAlert = progressAlert;
    run.progress = ^(NSString *text) {
        weakAlert.message = text;
    };

    run.finished = ^(NSDictionary *snapshot, NSString *error) {
        void (^present)(void) = ^{
            if (!snapshot) {
                if (![error isEqualToString:@"İptal edildi"]) {
                    [self presentAlertTitle:@"Analiz tamamlanamadı" message:error ?: @"Bilinmeyen hata"];
                }
                return;
            }

            // The previous snapshot of this account, taken before saving the new one
            NSString *previousPath = nil;
            NSDictionary *previous = [SCIAnalyzerStore latestSnapshotForUserPK:pk excludingPath:&previousPath];

            [SCIAnalyzerStore saveSnapshot:snapshot];

            [self showReport:[[SCIProfileReportViewController alloc] initWithCurrent:snapshot previous:previous]];
        };

        if (weakAlert.presentingViewController) {
            [weakAlert dismissViewControllerAnimated:YES completion:present];
        }
        else {
            present();
        }
    };

    [topMostController() presentViewController:progressAlert animated:YES completion:^{
        [run start];
    }];
}

+ (void)openLastReport {
    NSString *authHeader = SCIAnalyzerAuthHeader();
    NSString *pk = authHeader ? SCIAnalyzerCurrentUserPK(authHeader) : nil;

    NSString *currentPath = nil;
    NSDictionary *current = pk.length > 0 ? [SCIAnalyzerStore latestSnapshotForUserPK:pk excludingPath:&currentPath] : nil;

    if (!current) {
        [SCIUtils showErrorHUDWithDescription:@"Bu hesap için kayıtlı analiz yok"];
        return;
    }

    NSString *previousPath = currentPath;
    NSDictionary *previous = [SCIAnalyzerStore latestSnapshotForUserPK:pk excludingPath:&previousPath];

    [self showReport:[[SCIProfileReportViewController alloc] initWithCurrent:current previous:previous]];
}

+ (void)deleteStoredSnapshots {
    [[NSFileManager defaultManager] removeItemAtPath:SCIAnalyzerDirectory() error:nil];
    [SCIUtils showSuccessHUDWithDescription:@"Analiz kayıtları silindi"];
}

@end


// MARK: - Report screen

@interface SCIProfileReportViewController ()
@property (nonatomic, strong) NSArray<NSArray<NSDictionary *> *> *lists;   // 4 lists of {pk, u, n}
@property (nonatomic, strong) NSArray<NSString *> *descriptions;
@property (nonatomic) NSInteger selected;
@property (nonatomic, strong) UISegmentedControl *segmented;
@property (nonatomic, strong) UILabel *descriptionLabel;
@end

@implementation SCIProfileReportViewController

+ (NSArray<NSDictionary *> *)entriesFrom:(NSDictionary<NSString *, NSDictionary *> *)source
                          notIn:(NSDictionary<NSString *, NSDictionary *> *)other {
    NSMutableArray<NSDictionary *> *result = [NSMutableArray array];

    [source enumerateKeysAndObjectsUsingBlock:^(NSString *pk, NSDictionary *info, BOOL *stop) {
        if (other[pk]) return;

        [result addObject:@{@"pk": pk, @"u": info[@"u"] ?: @"", @"n": info[@"n"] ?: @""}];
    }];

    [result sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"u"] caseInsensitiveCompare:b[@"u"]];
    }];

    return result;
}

- (instancetype)initWithCurrent:(NSDictionary *)current previous:(NSDictionary *)previous {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        NSDictionary *followers = current[@"followers"] ?: @{};
        NSDictionary *following = current[@"following"] ?: @{};

        NSArray *notFollowingBack = [SCIProfileReportViewController entriesFrom:following notIn:followers];
        NSArray *iDoNotFollow = [SCIProfileReportViewController entriesFrom:followers notIn:following];

        NSArray *gained = @[];
        NSArray *lost = @[];
        NSString *sinceText = @"Karşılaştırma için önceki bir analiz gerekir; bir sonraki analizde dolar.";

        if (previous) {
            NSDictionary *oldFollowers = previous[@"followers"] ?: @{};
            gained = [SCIProfileReportViewController entriesFrom:followers notIn:oldFollowers];
            lost = [SCIProfileReportViewController entriesFrom:oldFollowers notIn:followers];

            NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
            formatter.dateFormat = @"dd.MM.yyyy HH:mm";
            sinceText = [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:[previous[@"takenAt"] doubleValue]]];
        }

        _lists = @[notFollowingBack, iDoNotFollow, gained, lost];

        _descriptions = @[
            [NSString stringWithFormat:@"Sen takip ediyorsun, o seni takip etmiyor (%lu)", (unsigned long)notFollowingBack.count],
            [NSString stringWithFormat:@"O seni takip ediyor, sen onu etmiyorsun (%lu)", (unsigned long)iDoNotFollow.count],
            previous ? [NSString stringWithFormat:@"%@ tarihinden beri yeni takipçiler (%lu)", sinceText, (unsigned long)gained.count] : sinceText,
            previous ? [NSString stringWithFormat:@"%@ tarihinden beri takibi bırakanlar (%lu). Hesabını kapatan veya engelleyenler de burada görünebilir.", sinceText, (unsigned long)lost.count] : sinceText
        ];

        NSString *footerInfo = [NSString stringWithFormat:@"%lu takipçi · %lu takip", (unsigned long)followers.count, (unsigned long)following.count];
        self.title = footerInfo;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.segmented = [[UISegmentedControl alloc] initWithItems:@[@"Takip etmiyor", @"Etmediklerim", @"Yeni", @"Ayrılan"]];
    self.segmented.selectedSegmentIndex = 0;
    [self.segmented addTarget:self action:@selector(segmentChanged:) forControlEvents:UIControlEventValueChanged];
    self.segmented.frame = CGRectMake(16, 12, self.view.bounds.size.width - 32, 32);
    self.segmented.autoresizingMask = UIViewAutoresizingFlexibleWidth;

    self.descriptionLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 52, self.view.bounds.size.width - 40, 54)];
    self.descriptionLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.descriptionLabel.numberOfLines = 3;
    self.descriptionLabel.font = [UIFont systemFontOfSize:13];
    self.descriptionLabel.textColor = [UIColor secondaryLabelColor];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 112)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:self.segmented];
    [header addSubview:self.descriptionLabel];
    self.tableView.tableHeaderView = header;

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"square.and.arrow.up"]
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(shareList)];

    [self refresh];
}

- (void)segmentChanged:(UISegmentedControl *)sender {
    self.selected = sender.selectedSegmentIndex;
    [self refresh];
}

- (void)refresh {
    self.descriptionLabel.text = self.descriptions[self.selected];
    [self.tableView reloadData];
}

- (void)shareList {
    NSArray<NSDictionary *> *list = self.lists[self.selected];
    if (list.count == 0) return;

    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSDictionary *entry in list) {
        [lines addObject:[@"@" stringByAppendingString:entry[@"u"]]];
    }

    [SCIUtils showShareVC:[lines componentsJoinedByString:@"\n"]];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.lists[self.selected].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"user"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"user"];
    }

    NSDictionary *entry = self.lists[self.selected][indexPath.row];
    cell.textLabel.text = [@"@" stringByAppendingString:entry[@"u"]];
    cell.detailTextLabel.text = entry[@"n"];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];

    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    NSString *username = self.lists[self.selected][indexPath.row][@"u"];
    NSString *encoded = [username stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSURL *url = [NSURL URLWithString:[@"instagram://user?username=" stringByAppendingString:encoded ?: @""]];

    if (url) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
    }
}

@end
