#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Feature Flags: a local override layer for Instagram's experiment system.
//
// Instagram decides which features you see with server-driven "experiments" (MetaLocalExperiment)
// and numeric config parameters (IGMobileConfigContextManager). This lets you
//  - see which ones the app asks for while you use it,
//  - force an experiment on/off (by name) or a parameter to a value (by id), only on this device.
// Nothing is sent to Instagram; the app simply receives a different answer when it asks locally.
//
// Safety net: three launches in a row that never reach a stable state wipe all overrides
// and switch the feature off again.

// Fast checks for the hooks: NO means "just return the original answer"
extern volatile BOOL SCIFlagsExperimentsHot;
extern volatile BOOL SCIFlagsParamsHot;

typedef NS_ENUM(NSInteger, SCIFlagOverride) {
    SCIFlagOverrideDefault = 0,
    SCIFlagOverrideOn = 1,
    SCIFlagOverrideOff = 2,
};

@interface SCIFlagExperiment : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy, nullable) NSString *group;
@property (nonatomic) NSUInteger hits;
@end

@interface SCIFlagParam : NSObject
@property (nonatomic) unsigned long long paramID;
@property (nonatomic, copy) NSString *type;          // "bool" or "int"
@property (nonatomic, copy) NSString *defaultValue;
@property (nonatomic) NSUInteger hits;
@end

@interface SCIFeatureFlags : NSObject

+ (BOOL)isEnabled;

// Called once at startup. Returns YES when the crash-loop guard fired (feature was switched off).
+ (BOOL)handleLaunch;
+ (void)markLaunchStable;

// Recording of what the app asks for (off by default, for this session only)
+ (BOOL)observing;
+ (void)setObserving:(BOOL)observing;

// Used by the hooks
+ (nullable id)resolveGroupForExperimentNamed:(nullable NSString *)name original:(nullable id)original;
+ (nullable NSNumber *)boolOverrideForParam:(unsigned long long)paramID;
+ (nullable NSNumber *)intOverrideForParam:(unsigned long long)paramID;
+ (void)recordParam:(unsigned long long)paramID type:(NSString *)type defaultValue:(NSString *)defaultValue;

// Experiment overrides (matched as a case-insensitive part of the experiment name)
+ (SCIFlagOverride)overrideForExperiment:(NSString *)name;
+ (void)setOverride:(SCIFlagOverride)override forExperiment:(NSString *)name;
+ (NSDictionary<NSString *, NSNumber *> *)experimentOverrides;

// Parameter overrides. `type` is "bool" or "int"; a nil value removes the override.
// Stored value dictionaries look like { "t": "bool", "v": @YES }.
+ (void)setParamOverrideType:(nullable NSString *)type value:(nullable NSNumber *)value forParam:(unsigned long long)paramID;
+ (nullable NSDictionary *)paramOverrideForParam:(unsigned long long)paramID;
+ (NSDictionary<NSString *, NSDictionary *> *)paramOverrides;      // keyed by decimal id string

+ (void)resetAll;

// What was seen while observing
+ (NSArray<SCIFlagExperiment *> *)observedExperiments;
+ (NSArray<SCIFlagParam *> *)observedParams;

// Experiment-like names found in Instagram's own binaries (background scan)
+ (void)scanNamesWithCompletion:(void (^)(NSArray<NSString *> *names))completion;

@end

@interface SCIFeatureFlagsViewController : UITableViewController
+ (void)present;
@end

NS_ASSUME_NONNULL_END
