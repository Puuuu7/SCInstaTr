#import "SCIFeatureFlags.h"
#import "../../Utils.h"
#import <sys/mman.h>
#import <sys/stat.h>
#import <fcntl.h>

static NSString * const kExperimentOverridesKey = @"ff_experiment_overrides";   // { lowercased name : 1 | 2 }
static NSString * const kParamOverridesKey = @"ff_param_overrides";             // { "<id>" : { "t": "bool"|"int", "v": number } }
static NSString * const kUnstableLaunchesKey = @"ff_unstable_launches";
static const NSInteger kUnstableLaunchLimit = 3;

@implementation SCIFlagExperiment
@end

@implementation SCIFlagParam
@end

// MARK: - State

static NSObject *stateLock;

// Source of truth (persisted) and immutable snapshots for the hot paths
static NSMutableDictionary<NSString *, NSNumber *> *experimentStore;
static NSMutableDictionary<NSString *, NSDictionary *> *paramStore;
static NSDictionary<NSString *, NSNumber *> *experimentSnapshot;
static NSDictionary<NSNumber *, NSDictionary *> *paramSnapshot;

// Read without a lock on the hot paths: a stale value for a moment is harmless
static volatile BOOL hasExperimentOverrides = NO;
static volatile BOOL hasParamOverrides = NO;
static volatile BOOL isObserving = NO;

volatile BOOL SCIFlagsExperimentsHot = NO;
volatile BOOL SCIFlagsParamsHot = NO;

static NSMutableDictionary<NSString *, SCIFlagExperiment *> *seenExperiments;
static NSMutableDictionary<NSNumber *, SCIFlagParam *> *seenParams;

@implementation SCIFeatureFlags

+ (void)ensureLoaded {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        stateLock = [[NSObject alloc] init];
        seenExperiments = [NSMutableDictionary dictionary];
        seenParams = [NSMutableDictionary dictionary];

        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

        NSDictionary *storedExperiments = [defaults dictionaryForKey:kExperimentOverridesKey];
        experimentStore = storedExperiments ? [storedExperiments mutableCopy] : [NSMutableDictionary dictionary];

        NSDictionary *storedParams = [defaults dictionaryForKey:kParamOverridesKey];
        paramStore = storedParams ? [storedParams mutableCopy] : [NSMutableDictionary dictionary];

        [self refreshSnapshots];
    });
}

+ (void)refreshSnapshots {
    @synchronized (stateLock) {
        NSMutableDictionary<NSNumber *, NSDictionary *> *byID = [NSMutableDictionary dictionary];

        [paramStore enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSDictionary *value, BOOL *stop) {
            unsigned long long paramID = strtoull(key.UTF8String, NULL, 10);
            byID[@(paramID)] = value;
        }];

        experimentSnapshot = [experimentStore copy];
        paramSnapshot = byID;

        hasExperimentOverrides = experimentStore.count > 0;
        hasParamOverrides = paramStore.count > 0;
    }

    [self updateHotFlags];
}

+ (void)updateHotFlags {
    SCIFlagsExperimentsHot = hasExperimentOverrides || isObserving;
    SCIFlagsParamsHot = hasParamOverrides || isObserving;
}

// Call with the lock held
+ (void)persist {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    if (experimentStore.count > 0) [defaults setObject:experimentStore forKey:kExperimentOverridesKey];
    else [defaults removeObjectForKey:kExperimentOverridesKey];

    if (paramStore.count > 0) [defaults setObject:paramStore forKey:kParamOverridesKey];
    else [defaults removeObjectForKey:kParamOverridesKey];
}

+ (NSString *)normalizedName:(NSString *)name {
    return [[name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
}

// MARK: - Switch and crash-loop guard

+ (BOOL)isEnabled {
    return [SCIUtils getBoolPref:@"ff_enabled"];
}

+ (BOOL)handleLaunch {
    [self ensureLoaded];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSInteger unstable = [defaults integerForKey:kUnstableLaunchesKey] + 1;

    if (unstable >= kUnstableLaunchLimit) {
        // Repeated launches that never became stable: remove everything and switch off
        [self resetAll];
        [defaults removeObjectForKey:kUnstableLaunchesKey];
        [defaults setBool:NO forKey:@"ff_enabled"];
        return YES;
    }

    [defaults setInteger:unstable forKey:kUnstableLaunchesKey];
    return NO;
}

+ (void)markLaunchStable {
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kUnstableLaunchesKey];
}

// MARK: - Observation

+ (BOOL)observing {
    return isObserving;
}

+ (void)setObserving:(BOOL)observing {
    [self ensureLoaded];

    isObserving = observing;
    [self updateHotFlags];
}

+ (void)recordExperiment:(NSString *)name group:(NSString *)group {
    if (name.length == 0) return;

    @synchronized (stateLock) {
        SCIFlagExperiment *entry = seenExperiments[name];
        if (!entry) {
            entry = [[SCIFlagExperiment alloc] init];
            entry.name = name;
            seenExperiments[name] = entry;
        }
        entry.group = group;
        entry.hits++;
    }
}

+ (void)recordParam:(unsigned long long)paramID type:(NSString *)type defaultValue:(NSString *)defaultValue {
    if (!isObserving) return;

    [self ensureLoaded];

    @synchronized (stateLock) {
        SCIFlagParam *entry = seenParams[@(paramID)];
        if (!entry) {
            entry = [[SCIFlagParam alloc] init];
            entry.paramID = paramID;
            entry.type = type;
            seenParams[@(paramID)] = entry;
        }
        entry.defaultValue = defaultValue ?: @"";
        entry.hits++;
    }
}

+ (NSArray<SCIFlagExperiment *> *)observedExperiments {
    [self ensureLoaded];

    NSArray *snapshot;
    @synchronized (stateLock) {
        snapshot = seenExperiments.allValues;
    }

    return [snapshot sortedArrayUsingComparator:^NSComparisonResult(SCIFlagExperiment *a, SCIFlagExperiment *b) {
        return [a.name caseInsensitiveCompare:b.name];
    }];
}

+ (NSArray<SCIFlagParam *> *)observedParams {
    [self ensureLoaded];

    NSArray *snapshot;
    @synchronized (stateLock) {
        snapshot = seenParams.allValues;
    }

    // Most frequently read first
    return [snapshot sortedArrayUsingComparator:^NSComparisonResult(SCIFlagParam *a, SCIFlagParam *b) {
        if (a.hits != b.hits) return a.hits > b.hits ? NSOrderedAscending : NSOrderedDescending;
        if (a.paramID != b.paramID) return a.paramID < b.paramID ? NSOrderedAscending : NSOrderedDescending;
        return NSOrderedSame;
    }];
}

// MARK: - Hook entry points

+ (id)resolveGroupForExperimentNamed:(NSString *)name original:(id)original {
    if (name.length == 0) return original;

    [self ensureLoaded];

    if (isObserving) {
        [self recordExperiment:name group:[original isKindOfClass:[NSString class]] ? original : nil];
    }

    if (!hasExperimentOverrides) return original;

    NSDictionary<NSString *, NSNumber *> *snapshot;
    @synchronized (stateLock) {
        snapshot = experimentSnapshot;
    }

    NSString *lowered = name.lowercaseString;

    for (NSString *key in snapshot) {
        if (![lowered containsString:key]) continue;

        SCIFlagOverride override = (SCIFlagOverride)snapshot[key].integerValue;
        if (override == SCIFlagOverrideOn) return @"test";
        if (override == SCIFlagOverrideOff) return nil;
    }

    return original;
}

+ (NSNumber *)overrideValueForParam:(unsigned long long)paramID type:(NSString *)type {
    if (!hasParamOverrides) return nil;

    [self ensureLoaded];

    NSDictionary<NSNumber *, NSDictionary *> *snapshot;
    @synchronized (stateLock) {
        snapshot = paramSnapshot;
    }

    NSDictionary *entry = snapshot[@(paramID)];
    if (![entry[@"t"] isEqual:type]) return nil;

    return [entry[@"v"] isKindOfClass:[NSNumber class]] ? entry[@"v"] : nil;
}

+ (NSNumber *)boolOverrideForParam:(unsigned long long)paramID {
    return [self overrideValueForParam:paramID type:@"bool"];
}

+ (NSNumber *)intOverrideForParam:(unsigned long long)paramID {
    return [self overrideValueForParam:paramID type:@"int"];
}

// MARK: - Overrides

+ (SCIFlagOverride)overrideForExperiment:(NSString *)name {
    [self ensureLoaded];

    NSString *key = [self normalizedName:name];
    if (key.length == 0) return SCIFlagOverrideDefault;

    @synchronized (stateLock) {
        return (SCIFlagOverride)experimentStore[key].integerValue;
    }
}

+ (void)setOverride:(SCIFlagOverride)override forExperiment:(NSString *)name {
    [self ensureLoaded];

    NSString *key = [self normalizedName:name];
    if (key.length == 0) return;

    @synchronized (stateLock) {
        if (override == SCIFlagOverrideDefault) [experimentStore removeObjectForKey:key];
        else experimentStore[key] = @(override);

        [self persist];
    }
    [self refreshSnapshots];
}

+ (NSDictionary<NSString *, NSNumber *> *)experimentOverrides {
    [self ensureLoaded];

    @synchronized (stateLock) {
        return [experimentStore copy];
    }
}

+ (void)setParamOverrideType:(NSString *)type value:(NSNumber *)value forParam:(unsigned long long)paramID {
    [self ensureLoaded];

    NSString *key = [NSString stringWithFormat:@"%llu", paramID];

    @synchronized (stateLock) {
        if (!type || !value) [paramStore removeObjectForKey:key];
        else paramStore[key] = @{@"t": type, @"v": value};

        [self persist];
    }
    [self refreshSnapshots];
}

+ (NSDictionary *)paramOverrideForParam:(unsigned long long)paramID {
    [self ensureLoaded];

    @synchronized (stateLock) {
        return paramStore[[NSString stringWithFormat:@"%llu", paramID]];
    }
}

+ (NSDictionary<NSString *, NSDictionary *> *)paramOverrides {
    [self ensureLoaded];

    @synchronized (stateLock) {
        return [paramStore copy];
    }
}

+ (void)resetAll {
    [self ensureLoaded];

    @synchronized (stateLock) {
        [experimentStore removeAllObjects];
        [paramStore removeAllObjects];
        [self persist];
    }
    [self refreshSnapshots];
}

// MARK: - Scan of the app binaries

+ (void)scanNamesWithCompletion:(void (^)(NSArray<NSString *> *))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSMutableSet<NSString *> *names = [NSMutableSet set];

        NSMutableArray<NSString *> *paths = [NSMutableArray array];
        NSString *executable = [[NSBundle mainBundle] executablePath];
        if (executable) [paths addObject:executable];

        NSString *shared = [[[NSBundle mainBundle] privateFrameworksPath] stringByAppendingPathComponent:@"FBSharedFramework.framework/FBSharedFramework"];
        if (shared && [[NSFileManager defaultManager] fileExistsAtPath:shared]) [paths addObject:shared];

        for (NSString *path in paths) {
            [self collectNamesInFile:path into:names];
        }

        NSArray<NSString *> *sorted = [names.allObjects sortedArrayUsingSelector:@selector(compare:)];

        dispatch_async(dispatch_get_main_queue(), ^{
            completion(sorted);
        });
    });
}

static inline BOOL SCIIsNameByte(char c) {
    return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_' || c == '.';
}

+ (void)collectNamesInFile:(NSString *)path into:(NSMutableSet<NSString *> *)names {
    int descriptor = open(path.UTF8String, O_RDONLY);
    if (descriptor < 0) return;

    struct stat info;
    if (fstat(descriptor, &info) != 0 || info.st_size <= 0) {
        close(descriptor);
        return;
    }

    size_t size = (size_t)info.st_size;
    const char *base = mmap(NULL, size, PROT_READ, MAP_PRIVATE, descriptor, 0);
    close(descriptor);
    if (base == MAP_FAILED) return;

    // Names that Meta uses for experiments and gating
    static const char *prefixes[] = {
        "ig_ios_", "ig_android_", "ig_direct_", "ig_feed_", "ig_reels_", "ig_stories_",
        "ig_explore_", "ig_camera_", "ig_growth_", "ig_privacy_", "fbios_", "fb_ios_"
    };
    const size_t prefixCount = sizeof(prefixes) / sizeof(prefixes[0]);

    for (size_t index = 0; index < size; index++) {
        char first = base[index];
        if (first != 'i' && first != 'f') continue;

        // Only at the start of a word
        if (index > 0 && SCIIsNameByte(base[index - 1])) continue;

        size_t matched = 0;
        size_t remaining = size - index;

        for (size_t p = 0; p < prefixCount; p++) {
            size_t length = strlen(prefixes[p]);
            if (remaining >= length && memcmp(base + index, prefixes[p], length) == 0) {
                matched = length;
                break;
            }
        }
        if (matched == 0) continue;

        size_t end = index + matched;
        while (end < size && SCIIsNameByte(base[end])) end++;

        size_t length = end - index;
        if (length >= 16 && length <= 160) {
            NSString *name = [[NSString alloc] initWithBytes:base + index length:length encoding:NSASCIIStringEncoding];
            if (name) [names addObject:name];
        }

        index = end;
    }

    munmap((void *)base, size);
}

@end
