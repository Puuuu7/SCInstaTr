#import "SCIRuntimeHelpers.h"
#import <objc/runtime.h>
#import <objc/message.h>

id SCIReadIvar(id object, NSString *name) {
    if (!object || name.length == 0) return nil;

    NSArray<NSString *> *candidates = @[name, [@"_" stringByAppendingString:name]];

    for (NSString *candidate in candidates) {
        Ivar ivar = class_getInstanceVariable([object class], candidate.UTF8String);
        if (!ivar) continue;

        const char *encoding = ivar_getTypeEncoding(ivar);
        // Only object-typed ivars are safe to read as id
        if (!encoding || encoding[0] != '@') continue;

        @try {
            return object_getIvar(object, ivar);
        } @catch (__unused NSException *exception) {
            return nil;
        }
    }

    return nil;
}

id SCIReadValue(id object, NSString *name) {
    if (!object || name.length == 0) return nil;

    SEL selector = NSSelectorFromString(name);
    if ([object respondsToSelector:selector]) {
        NSMethodSignature *signature = [object methodSignatureForSelector:selector];

        // Object-returning getters without arguments only
        if (signature && signature.numberOfArguments == 2 && signature.methodReturnType[0] == '@') {
            @try {
                return ((id (*)(id, SEL))objc_msgSend)(object, selector);
            } @catch (__unused NSException *exception) {
                return nil;
            }
        }
    }

    return SCIReadIvar(object, name);
}

NSString *SCIStringFromIdentifier(id value) {
    if ([value isKindOfClass:[NSString class]]) {
        return [(NSString *)value length] > 0 ? value : nil;
    }
    if ([value isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)value stringValue];
    }
    return nil;
}

UIWindow *SCIActiveWindow(void) {
    UIApplication *application = [UIApplication sharedApplication];

    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        if (scene.activationState != UISceneActivationStateForegroundActive) continue;

        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow) return window;
        }
    }

    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;

        UIWindow *first = ((UIWindowScene *)scene).windows.firstObject;
        if (first) return first;
    }

    return application.keyWindow;
}

UIView *SCIFindSubview(UIView *root, Class cls, NSInteger maxDepth) {
    if (!root || !cls || maxDepth < 0) return nil;
    if ([root isKindOfClass:cls]) return root;

    for (UIView *child in root.subviews) {
        UIView *found = SCIFindSubview(child, cls, maxDepth - 1);
        if (found) return found;
    }

    return nil;
}

UIViewController *SCIFindViewController(UIViewController *root, Class cls) {
    if (!root || !cls) return nil;
    if ([root isKindOfClass:cls]) return root;

    NSMutableArray<UIViewController *> *queue = [NSMutableArray arrayWithObject:root];
    NSInteger visited = 0;

    while (queue.count > 0 && visited < 80) {
        UIViewController *current = queue.firstObject;
        [queue removeObjectAtIndex:0];
        visited++;

        if ([current isKindOfClass:cls]) return current;

        [queue addObjectsFromArray:current.childViewControllers];

        if ([current isKindOfClass:[UINavigationController class]]) {
            UIViewController *visible = ((UINavigationController *)current).visibleViewController;
            if (visible) [queue addObject:visible];
        }
        if (current.presentedViewController) {
            [queue addObject:current.presentedViewController];
        }
    }

    return nil;
}

id SCICurrentUserSession(void) {
    UIApplication *application = [UIApplication sharedApplication];
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];

    UIWindow *active = SCIActiveWindow();
    if (active) [windows addObject:active];

    for (UIWindow *window in application.windows) {
        if (window) [windows addObject:window];
    }
    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window) [windows addObject:window];
        }
    }

    for (UIWindow *window in windows) {
        id session = SCIReadValue(window, @"userSession");
        if (session) return session;
    }

    return nil;
}
