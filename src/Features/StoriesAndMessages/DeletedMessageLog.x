#import <substrate.h>
#import <objc/runtime.h>

#import "../../Utils.h"
#import "../../InstagramHeaders.h"
#import "SCIDeletedLog.h"
#import "../Diagnostics/SCIHookHealth.h"

// Feeds SCIDeletedLog.
//
// Instagram applies direct-message changes through IGDirectCacheUpdatesApplicator. Each batch is an
// array of "cache updates" -> thread updates -> message update, and a message update carries ivars
// for inserted / replaced messages and for removed message keys. We read those *before* calling the
// original, so a message's text is already remembered by the time its removal shows up.
//
// All of this is private, undocumented API: every access is defensive (ivars by name, @try),
// and if a name does not exist in the running Instagram version the log simply stays empty.

// MARK: - Reflection helpers

static id sciIvar(id obj, const char *name) {
    if (!obj || !name) return nil;

    Ivar ivar = class_getInstanceVariable([obj class], name);
    if (!ivar) return nil;

    const char *type = ivar_getTypeEncoding(ivar);
    if (!type || type[0] != '@') return nil; // object ivars only

    @try {
        return object_getIvar(obj, ivar);
    } @catch (__unused id exception) {
        return nil;
    }
}

static NSString *sciStringIvar(id obj, const char *name) {
    id value = sciIvar(obj, name);
    return [value isKindOfClass:[NSString class]] ? value : nil;
}

static NSString *sciFirstStringIvar(id obj, const char *names[], int count) {
    for (int i = 0; i < count; i++) {
        NSString *value = sciStringIvar(obj, names[i]);
        if (value.length) return value;
    }
    return nil;
}

// Reads an integer-typed ivar, `fallback` if missing/not an integer
static long long sciIntegerIvar(id obj, const char *name, long long fallback) {
    if (!obj || !name) return fallback;

    Ivar ivar = class_getInstanceVariable([obj class], name);
    if (!ivar) return fallback;

    const char *type = ivar_getTypeEncoding(ivar);
    if (!type) return fallback;

    char *base = (char *)(__bridge void *)obj + ivar_getOffset(ivar);

    switch (type[0]) {
        case 'q': return *(long long *)base;
        case 'Q': return (long long)*(unsigned long long *)base;
        case 'l': return *(long *)base;
        case 'L': return (long long)*(unsigned long *)base;
        case 'i': return *(int *)base;
        case 'I': return *(unsigned int *)base;
        case 's': return *(short *)base;
        case 'c': return *(char *)base;
        case 'C': return *(unsigned char *)base;
        default:  return fallback;
    }
}


// MARK: - Message field extraction

static NSString *sciServerIdFromKey(id key) {
    static const char *names[] = { "_messageServerId", "_serverId" };
    return sciFirstStringIvar(key, names, 2);
}

static NSString *sciServerIdFromMessage(id message) {
    id metadata = sciIvar(message, "_metadata");
    if (!metadata) return nil;

    static const char *names[] = { "_serverId", "_messageServerId" };
    NSString *serverId = sciFirstStringIvar(metadata, names, 2);

    return serverId.length ? serverId : sciServerIdFromKey(sciIvar(metadata, "_key"));
}

static NSString *sciSenderFromMessage(id message) {
    return sciStringIvar(sciIvar(message, "_metadata"), "_senderPk");
}

static NSString *sciTextFromMessage(id message) {
    id content = sciIvar(message, "_content") ?: sciIvar(message, "_messageContent");
    if (!content) return nil;

    // Plain text messages keep their string in this ivar of the content enum-like object
    static const char *names[] = { "_text_string", "_text" };
    return sciFirstStringIvar(content, names, 2);
}


// MARK: - Update processing

static void sciRememberMessages(id messages, NSString *threadId) {
    if (![messages isKindOfClass:[NSArray class]]) return;

    for (id message in (NSArray *)messages) {
        NSString *messageId = sciServerIdFromMessage(message);
        if (!messageId.length) continue;

        [SCIDeletedLog rememberMessageWithId:messageId
                                        text:sciTextFromMessage(message)
                                    senderPk:sciSenderFromMessage(message)
                                    threadId:threadId];
    }
}

static void sciProcessMessageUpdate(id messageUpdate, NSString *threadId) {
    // New and edited messages first, so their text is cached before any removal in the same batch
    sciRememberMessages(sciIvar(messageUpdate, "_insertMessages"), threadId);
    sciRememberMessages(sciIvar(messageUpdate, "_replaceMessages_messages"), threadId);

    id keys = sciIvar(messageUpdate, "_removeMessages_messageKeys");
    if (![keys isKindOfClass:[NSArray class]] || ![(NSArray *)keys count]) return;

    // 0 = the other person unsent it, 2 = "delete for you". Unknown values: log anyway (best effort)
    long long reason = sciIntegerIvar(messageUpdate, "_removeMessages_reason", -1);
    if (reason == 2) return;

    for (id key in (NSArray *)keys) {
        NSString *messageId = sciServerIdFromKey(key);
        if (messageId.length) {
            [SCIDeletedLog noteUnsendOfMessageId:messageId threadId:threadId];
        }
    }
}

static void sciProcessCacheUpdate(id cacheUpdate) {
    NSString *threadId = sciStringIvar(cacheUpdate, "_threadId");

    // Either a list of thread updates or a single one, depending on the update type
    NSMutableArray *threadUpdates = [NSMutableArray array];

    id list = sciIvar(cacheUpdate, "_threadUpdates");
    if ([list isKindOfClass:[NSArray class]]) {
        [threadUpdates addObjectsFromArray:list];
    }
    else {
        @try {
            id viaKVC = [cacheUpdate valueForKey:@"threadUpdates"];
            if ([viaKVC isKindOfClass:[NSArray class]]) [threadUpdates addObjectsFromArray:viaKVC];
        } @catch (__unused id exception) {}
    }

    id single = sciIvar(cacheUpdate, "_threadUpdate");
    if (single && ![threadUpdates containsObject:single]) [threadUpdates addObject:single];

    for (id threadUpdate in threadUpdates) {
        id messageUpdate = sciIvar(threadUpdate, "_messageUpdate");
        if (messageUpdate) sciProcessMessageUpdate(messageUpdate, threadId);
    }
}

static void sciProcessUpdates(id updates) {
    if (![SCIUtils getBoolPref:@"deleted_msg_log"]) return;
    if (![updates isKindOfClass:[NSArray class]]) return;

    for (id cacheUpdate in (NSArray *)updates) {
        @try {
            sciProcessCacheUpdate(cacheUpdate);
        } @catch (__unused id exception) {}
    }
}


// MARK: - Hooks (the selector differs between Instagram versions, so install whichever exists)

static void (*orig_applyThree)(id, SEL, id, id, id);
static void new_applyThree(id self, SEL _cmd, id updates, id completion, id userAccess) {
    sciProcessUpdates(updates);
    orig_applyThree(self, _cmd, updates, completion, userAccess);
}

static void (*orig_applyTwo)(id, SEL, id, id);
static void new_applyTwo(id self, SEL _cmd, id updates, id completion) {
    sciProcessUpdates(updates);
    orig_applyTwo(self, _cmd, updates, completion);
}

static void (*orig_applyOne)(id, SEL, id);
static void new_applyOne(id self, SEL _cmd, id updates) {
    sciProcessUpdates(updates);
    orig_applyOne(self, _cmd, updates);
}

static BOOL sciHook(Class cls, NSString *selectorName, IMP replacement, IMP *original) {
    SEL selector = NSSelectorFromString(selectorName);

    if (!cls || !class_getInstanceMethod(cls, selector)) return NO;

    MSHookMessageEx(cls, selector, replacement, original);
    return YES;
}

%ctor {
    Class applicator = NSClassFromString(@"IGDirectCacheUpdatesApplicator");

    BOOL hooked =
        sciHook(applicator, @"_applyThreadUpdates:completion:userAccess:", (IMP)new_applyThree, (IMP *)&orig_applyThree)
        || sciHook(applicator, @"_applyThreadUpdates:completion:", (IMP)new_applyTwo, (IMP *)&orig_applyTwo)
        || sciHook(applicator, @"_applyThreadUpdates:", (IMP)new_applyOne, (IMP *)&orig_applyOne);

    NSLog(@"[SCInsta] Deleted message log: %@", hooked ? @"hook installed" : @"IGDirectCacheUpdatesApplicator not found in this Instagram version");

    // Any of the three variants is enough
    [SCIHookHealth recordManualHookInFile:@"StoriesAndMessages/DeletedMessageLog.x"
                                className:@"IGDirectCacheUpdatesApplicator"
                                 selector:@"_applyThreadUpdates:(completion:)(userAccess:)"
                                installed:hooked];
}
