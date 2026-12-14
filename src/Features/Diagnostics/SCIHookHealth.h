#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Instagram version the tweak was last checked against
extern NSString * const SCITestedInstagramVersion;

typedef NS_ENUM(NSInteger, SCIHookStatus) {
    SCIHookStatusOK,            // class and method found, hook is active
    SCIHookStatusRenamed,       // plain name missing, but a Swift module name exists: hook is inactive, fixable
    SCIHookStatusMissingMethod, // class found, method gone
    SCIHookStatusMissingClass,  // class not found under any known name
};

@interface SCIHookCheck : NSObject
@property (nonatomic, copy, readonly) NSString *file;
@property (nonatomic, copy, readonly) NSString *className;
@property (nonatomic, copy, readonly, nullable) NSString *selectorName; // nil: plain class lookup
@property (nonatomic, readonly) BOOL classMethod;
@property (nonatomic, readonly) BOOL manual;                            // installed by hand in a %ctor
@property (nonatomic, readonly) SCIHookStatus status;
@property (nonatomic, copy, readonly, nullable) NSString *resolvedName; // runtime name actually found
@property (nonatomic, copy, readonly) NSString *displayName;            // -[Class selector]
@property (nonatomic, copy, readonly) NSString *statusText;
@end

@interface SCIHookHealthReport : NSObject
@property (nonatomic, copy, readonly) NSArray<SCIHookCheck *> *checks;
@property (nonatomic, readonly) NSUInteger okCount;
@property (nonatomic, readonly) NSUInteger renamedCount;
@property (nonatomic, readonly) NSUInteger missingCount; // method + class
@property (nonatomic, readonly) NSUInteger problemCount; // renamed + missing
@property (nonatomic, copy, readonly) NSString *instagramVersion;
@property (nonatomic, copy, readonly) NSDate *date;
- (NSString *)plainTextReport;
@end

@interface SCIHookHealth : NSObject

// Runs every check from the manifest plus manually recorded hooks. Cheap (a few hundred runtime lookups).
+ (SCIHookHealthReport *)runChecks;

// For hooks installed by hand with MSHookMessageEx in a %ctor (the manifest cannot see the selector)
+ (void)recordManualHookInFile:(NSString *)file
                     className:(NSString *)className
                      selector:(NSString *)selector
                     installed:(BOOL)installed;

// Tries the plain name, then known and guessed Swift module names
+ (nullable Class)resolveClassNamed:(NSString *)name resolvedName:(NSString * _Nullable * _Nullable)resolvedName;

// Shows a one-time toast when the Instagram version changed and hooks are failing
+ (void)notifyIfNeededAfterLaunch;

@end

NS_ASSUME_NONNULL_END
