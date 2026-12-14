#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// C linkage: these are also called from .xm (Objective-C++) files
#ifdef __cplusplus
extern "C" {
#endif

// Small defensive helpers for reading Instagram's private objects.
// Everything here returns nil instead of throwing when a selector or ivar does not exist.

// Reads a property (via a getter selector) or, failing that, an instance variable.
id _Nullable SCIReadValue(id _Nullable object, NSString *name);

// Reads an instance variable directly (name without the leading underscore is also tried).
id _Nullable SCIReadIvar(id _Nullable object, NSString *name);

// Turns NSString / NSNumber identifiers into a stable string. Anything else gives nil,
// so pointer-based descriptions never end up stored as identifiers.
NSString * _Nullable SCIStringFromIdentifier(id _Nullable value);

// The foreground window of the app.
UIWindow * _Nullable SCIActiveWindow(void);

// Depth-first search for the first view of a class in a view hierarchy.
UIView * _Nullable SCIFindSubview(UIView *root, Class cls, NSInteger maxDepth);

// Finds a view controller of a class near the top of the presented hierarchy.
UIViewController * _Nullable SCIFindViewController(UIViewController * _Nullable root, Class cls);

// IGUserSession of the logged-in account (read from the app windows).
id _Nullable SCICurrentUserSession(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
