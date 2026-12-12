#import "SCIAPIClient.h"
#import "../SCIRuntimeHelpers.h"
#import <sys/sysctl.h>

static NSString * const kAPIBase = @"https://i.instagram.com/api/v1/";
static NSString * const kAppID = @"124024574287414";
static NSString * const kBlockedUntilKey = @"pa_blocked_until";      // shared with the Profile Analyzer
static const NSTimeInterval kBlockDuration = 24 * 60 * 60;
static const NSTimeInterval kMinGap = 1.0;                           // at least one second between two calls

static NSString *SCIClientUserAgent(void) {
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

static NSString *SCIClientAuthHeader(void) {
    id session = SCICurrentUserSession();
    id manager = SCIReadValue(session, @"authHeaderManager");
    id header = SCIReadValue(manager, @"authHeader");

    if ([header isKindOfClass:[NSString class]] && [(NSString *)header length] > 0) {
        return header;
    }
    return nil;
}

static BOOL SCIClientIsLimit(NSInteger status, NSDictionary *json) {
    BOOL failed = (status != 200) || [json[@"status"] isEqual:@"fail"];
    if (!failed) return NO;

    NSString *message = [json[@"message"] isKindOfClass:[NSString class]] ? [json[@"message"] lowercaseString] : @"";
    NSString *errorType = [json[@"error_type"] isKindOfClass:[NSString class]] ? [json[@"error_type"] lowercaseString] : @"";
    NSString *combined = [message stringByAppendingString:errorType];

    return (status == 429)
        || [combined containsString:@"checkpoint"]
        || [combined containsString:@"challenge"]
        || [combined containsString:@"feedback_required"]
        || [combined containsString:@"spam"]
        || [combined containsString:@"wait a few minutes"]
        || [combined containsString:@"rate"];
}

@implementation SCIAPIClient

+ (NSString *)currentUserPK {
    id user = SCIReadValue(SCICurrentUserSession(), @"user");

    NSString *pk = SCIStringFromIdentifier(SCIReadValue(user, @"pk"));
    if (pk.length > 0) return pk;

    // The token ends with a base64 JSON blob that carries the account id (ds_user_id)
    NSString *header = SCIClientAuthHeader();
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

+ (BOOL)isPaused {
    double blockedUntil = [[NSUserDefaults standardUserDefaults] doubleForKey:kBlockedUntilKey];
    return blockedUntil > [[NSDate date] timeIntervalSince1970];
}

+ (NSURLSession *)session {
    static NSURLSession *session;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        configuration.timeoutIntervalForRequest = 20;
        configuration.HTTPShouldSetCookies = NO;
        session = [NSURLSession sessionWithConfiguration:configuration];
    });
    return session;
}

// Keeps two calls at least kMinGap apart, however fast the person flicks through profiles
+ (NSTimeInterval)reserveSlot {
    static NSObject *lock;
    static NSTimeInterval nextFree;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ lock = [[NSObject alloc] init]; });

    @synchronized (lock) {
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        NSTimeInterval start = MAX(now, nextFree);
        nextFree = start + kMinGap;
        return start - now;
    }
}

+ (void)getPath:(NSString *)path completion:(void (^)(NSInteger, NSDictionary *))completion {
    NSString *authHeader = SCIClientAuthHeader();

    if (!authHeader || [self isPaused]) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(0, nil); });
        return;
    }

    NSURL *url = [NSURL URLWithString:[kAPIBase stringByAppendingString:path]];
    if (!url) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(0, nil); });
        return;
    }

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"GET";
    [request setValue:SCIClientUserAgent() forHTTPHeaderField:@"User-Agent"];
    [request setValue:kAppID forHTTPHeaderField:@"X-IG-App-ID"];
    [request setValue:@"WIFI" forHTTPHeaderField:@"X-IG-Connection-Type"];
    [request setValue:authHeader forHTTPHeaderField:@"Authorization"];
    [request setValue:([[NSLocale preferredLanguages] firstObject] ?: @"en-US") forHTTPHeaderField:@"Accept-Language"];

    NSTimeInterval delay = [self reserveSlot];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [[[self session] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;

            NSDictionary *json = nil;
            if (data.length > 0) {
                id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                if ([parsed isKindOfClass:[NSDictionary class]]) json = parsed;
            }

            if (SCIClientIsLimit(status, json)) {
                [[NSUserDefaults standardUserDefaults] setDouble:[[NSDate date] timeIntervalSince1970] + kBlockDuration forKey:kBlockedUntilKey];
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                completion(status, json);
            });
        }] resume];
    });
}

@end
