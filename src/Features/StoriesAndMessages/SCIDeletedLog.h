#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Local log of messages that were unsent by the other person.
//
// How it works: every message that arrives while the log is enabled is remembered in a small
// in-memory cache (id -> text). When Instagram later reports that message id as removed, the cached
// text is copied into a persistent log. Only plain text messages carry readable content; photos,
// voice messages etc. are logged as "non-text message".
@interface SCIDeletedLog : NSObject

// Remember a message that was just received/updated (in-memory only)
+ (void)rememberMessageWithId:(NSString *)messageId
                         text:(nullable NSString *)text
                     senderPk:(nullable NSString *)senderPk
                     threadId:(nullable NSString *)threadId;

// Instagram says this message was removed -> persist it if we know about it
+ (void)noteUnsendOfMessageId:(NSString *)messageId threadId:(nullable NSString *)threadId;

// Newest first. Keys: id, text, sender, thread, deletedAt (NSNumber, unix time)
+ (NSArray<NSDictionary *> *)entries;
+ (void)clear;

@end

@interface SCIDeletedLogViewController : UITableViewController
@end

NS_ASSUME_NONNULL_END
