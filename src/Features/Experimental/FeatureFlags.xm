#import <substrate.h>
#import <objc/runtime.h>

#import "../../Utils.h"
#import "../../InstagramHeaders.h"
#import "SCIFeatureFlags.h"
#import "../Diagnostics/SCIHookHealth.h"

// Installs the Feature Flags overrides. Everything here is optional and defensive:
//  - nothing is hooked unless the master switch was on at launch,
//  - every hook is checked (class, selector, argument count, return type) before it is installed,
//  - a missing class or a different signature simply means that part is skipped.
//
// Experiments: MetaLocalExperiment answers "which group am I in?" through groupName / peekGroupName.
// Returning "test" turns a feature on, nil turns it off.
// Parameters: IGMobileConfigContextManager answers numeric config questions by 64-bit id.

// MARK: - Experiments

static IMP orig_groupName = NULL;
static IMP orig_peekGroupName = NULL;
static Ivar experimentNameIvar = NULL;

static NSString *sciExperimentName(id object) {
    if (!experimentNameIvar) return nil;

    id value = object_getIvar(object, experimentNameIvar);
    return [value isKindOfClass:[NSString class]] ? value : nil;
}

static id new_groupName(id self, SEL _cmd) {
    id original = orig_groupName ? ((id (*)(id, SEL))orig_groupName)(self, _cmd) : nil;

    if (!SCIFlagsExperimentsHot) return original;
    return [SCIFeatureFlags resolveGroupForExperimentNamed:sciExperimentName(self) original:original];
}

static id new_peekGroupName(id self, SEL _cmd) {
    id original = orig_peekGroupName ? ((id (*)(id, SEL))orig_peekGroupName)(self, _cmd) : nil;

    if (!SCIFlagsExperimentsHot) return original;
    return [SCIFeatureFlags resolveGroupForExperimentNamed:sciExperimentName(self) original:original];
}

// MARK: - Parameters (bool)

static BOOL (*orig_getBool)(id, SEL, unsigned long long);
static BOOL new_getBool(id self, SEL _cmd, unsigned long long param) {
    BOOL value = orig_getBool(self, _cmd, param);
    if (!SCIFlagsParamsHot) return value;

    [SCIFeatureFlags recordParam:param type:@"bool" defaultValue:(value ? @"true" : @"false")];

    NSNumber *override = [SCIFeatureFlags boolOverrideForParam:param];
    return override ? override.boolValue : value;
}

static BOOL (*orig_getBoolDefault)(id, SEL, unsigned long long, BOOL);
static BOOL new_getBoolDefault(id self, SEL _cmd, unsigned long long param, BOOL fallback) {
    BOOL value = orig_getBoolDefault(self, _cmd, param, fallback);
    if (!SCIFlagsParamsHot) return value;

    [SCIFeatureFlags recordParam:param type:@"bool" defaultValue:(value ? @"true" : @"false")];

    NSNumber *override = [SCIFeatureFlags boolOverrideForParam:param];
    return override ? override.boolValue : value;
}

// MARK: - Parameters (integer)

static long long (*orig_getInt64)(id, SEL, unsigned long long);
static long long new_getInt64(id self, SEL _cmd, unsigned long long param) {
    long long value = orig_getInt64(self, _cmd, param);
    if (!SCIFlagsParamsHot) return value;

    [SCIFeatureFlags recordParam:param type:@"int" defaultValue:[NSString stringWithFormat:@"%lld", value]];

    NSNumber *override = [SCIFeatureFlags intOverrideForParam:param];
    return override ? override.longLongValue : value;
}

static long long (*orig_getInt64Default)(id, SEL, unsigned long long, long long);
static long long new_getInt64Default(id self, SEL _cmd, unsigned long long param, long long fallback) {
    long long value = orig_getInt64Default(self, _cmd, param, fallback);
    if (!SCIFlagsParamsHot) return value;

    [SCIFeatureFlags recordParam:param type:@"int" defaultValue:[NSString stringWithFormat:@"%lld", value]];

    NSNumber *override = [SCIFeatureFlags intOverrideForParam:param];
    return override ? override.longLongValue : value;
}

// MARK: - Installation

// The method must exist, take the expected number of arguments (including self and _cmd)
// and return one of the expected types
static BOOL sciInstallUnrecorded(Class cls, NSString *selectorName, NSUInteger argumentCount, const char *returnTypes, IMP replacement, IMP *original) {
    if (!cls) return NO;

    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return NO;

    if (method_getNumberOfArguments(method) != argumentCount) {
        NSLog(@"[SCInsta] Feature flags: %@ has an unexpected signature, skipped", selectorName);
        return NO;
    }

    char *returnType = method_copyReturnType(method);
    BOOL matches = returnType && strchr(returnTypes, returnType[0]) != NULL;
    free(returnType);

    if (!matches) {
        NSLog(@"[SCInsta] Feature flags: %@ returns an unexpected type, skipped", selectorName);
        return NO;
    }

    MSHookMessageEx(cls, selector, replacement, original);
    return YES;
}

static BOOL sciInstall(Class cls, NSString *selectorName, NSUInteger argumentCount, const char *returnTypes, IMP replacement, IMP *original) {
    BOOL installed = sciInstallUnrecorded(cls, selectorName, argumentCount, returnTypes, replacement, original);
    if (cls) {
        [SCIHookHealth recordManualHookInFile:@"Experimental/FeatureFlags.xm"
                                    className:NSStringFromClass(cls)
                                     selector:selectorName
                                    installed:installed];
    }
    return installed;
}

static void sciShowSafeModeNotice(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Feature Flags kapatıldı"
                                                                       message:@"Uygulama üst üste kararsız açıldığı için tüm geçersiz kılmalar silindi ve Feature Flags kapatıldı. Tekrar denemek istersen ayarlardan açabilirsin."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleDefault handler:nil]];

        [topMostController() presentViewController:alert animated:YES completion:nil];
    });
}

%ctor {
    // Without the master switch nothing is touched at all, and the launch counter stays quiet
    if (![SCIFeatureFlags isEnabled]) return;

    if ([SCIFeatureFlags handleLaunch]) {
        NSLog(@"[SCInsta] Feature flags: crash-loop guard fired, overrides wiped");
        sciShowSafeModeNotice();
        return;
    }

    // Experiments
    Class experiment = NSClassFromString(@"MetaLocalExperiment");
    if (experiment) {
        Ivar nameIvar = class_getInstanceVariable(experiment, "_experimentName");
        if (nameIvar && ivar_getTypeEncoding(nameIvar)[0] == '@') {
            experimentNameIvar = nameIvar;
        }

        if (experimentNameIvar) {
            sciInstall(experiment, @"groupName", 2, "@", (IMP)new_groupName, &orig_groupName);
            sciInstall(experiment, @"peekGroupName", 2, "@", (IMP)new_peekGroupName, &orig_peekGroupName);
        }
        else {
            NSLog(@"[SCInsta] Feature flags: MetaLocalExperiment has no readable _experimentName");
        }
    }

    // Parameters
    Class config = NSClassFromString(@"IGMobileConfigContextManager");
    if (config) {
        sciInstall(config, @"getBool:", 3, "Bc", (IMP)new_getBool, (IMP *)&orig_getBool);
        sciInstall(config, @"getBool:withDefault:", 4, "Bc", (IMP)new_getBoolDefault, (IMP *)&orig_getBoolDefault);
        sciInstall(config, @"getInt64:", 3, "qQ", (IMP)new_getInt64, (IMP *)&orig_getInt64);
        sciInstall(config, @"getInt64:withDefault:", 4, "qQ", (IMP)new_getInt64Default, (IMP *)&orig_getInt64Default);
    }

    NSLog(@"[SCInsta] Feature flags: experiments %@, parameters %@",
          orig_groupName ? @"hooked" : @"not hooked",
          (orig_getBool || orig_getBoolDefault) ? @"hooked" : @"not hooked");

    // Launch counts as stable once the app has been running for a while,
    // or once it went to the background normally (so short sessions never add up to a "loop")
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [SCIFeatureFlags markLaunchStable];
    });

    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidEnterBackgroundNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        [SCIFeatureFlags markLaunchStable];
    }];
}
