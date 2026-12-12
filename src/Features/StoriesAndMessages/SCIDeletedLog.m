#import "SCIDeletedLog.h"
#import "../../Utils.h"
#import "../../InstagramHeaders.h"

#define SCI_CACHE_MAX 1500
#define SCI_LOG_MAX 300

static NSMutableDictionary<NSString *, NSDictionary *> *messageCache;
static NSMutableArray<NSString *> *messageCacheOrder;
static NSMutableArray<NSDictionary *> *logEntries; // loaded lazily
static NSObject *lock;

static NSString *logFilePath(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:@"SCInstaDeletedMessages.json"];
}

// Must be called inside @synchronized(lock)
static void loadLogIfNeeded(void) {
    if (logEntries) return;

    logEntries = [NSMutableArray array];

    NSData *data = [NSData dataWithContentsOfFile:logFilePath()];
    if (!data) return;

    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([parsed isKindOfClass:[NSArray class]]) {
        for (id entry in (NSArray *)parsed) {
            if ([entry isKindOfClass:[NSDictionary class]]) [logEntries addObject:entry];
        }
    }
}

// Must be called inside @synchronized(lock)
static void saveLog(void) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:logEntries options:0 error:nil];
    if (!data) return;

    // Readable after the first unlock, because unsends can arrive while the phone is locked
    [data writeToFile:logFilePath() options:NSDataWritingAtomic | NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication error:nil];
}


@implementation SCIDeletedLog

+ (void)initialize {
    if (self == [SCIDeletedLog class]) {
        lock = [[NSObject alloc] init];
        messageCache = [NSMutableDictionary dictionary];
        messageCacheOrder = [NSMutableArray array];
    }
}

+ (void)rememberMessageWithId:(NSString *)messageId text:(NSString *)text senderPk:(NSString *)senderPk threadId:(NSString *)threadId {
    if (!messageId.length) return;

    NSMutableDictionary *snapshot = [NSMutableDictionary dictionary];
    if (text.length) snapshot[@"text"] = text;
    if (senderPk.length) snapshot[@"sender"] = senderPk;
    if (threadId.length) snapshot[@"thread"] = threadId;

    @synchronized (lock) {
        if (!messageCache[messageId]) {
            [messageCacheOrder addObject:messageId];
        }
        messageCache[messageId] = snapshot;

        while (messageCacheOrder.count > SCI_CACHE_MAX) {
            [messageCache removeObjectForKey:messageCacheOrder.firstObject];
            [messageCacheOrder removeObjectAtIndex:0];
        }
    }
}

+ (void)noteUnsendOfMessageId:(NSString *)messageId threadId:(NSString *)threadId {
    if (!messageId.length) return;

    BOOL hadText = NO;

    @synchronized (lock) {
        loadLogIfNeeded();

        // Instagram can report the same removal more than once
        for (NSDictionary *existing in logEntries) {
            if ([existing[@"id"] isEqualToString:messageId]) return;
        }

        NSDictionary *snapshot = messageCache[messageId];
        hadText = [snapshot[@"text"] length] > 0;

        NSMutableDictionary *entry = [NSMutableDictionary dictionary];
        entry[@"id"] = messageId;
        entry[@"deletedAt"] = @([[NSDate date] timeIntervalSince1970]);
        if (snapshot[@"text"]) entry[@"text"] = snapshot[@"text"];
        if (snapshot[@"sender"]) entry[@"sender"] = snapshot[@"sender"];

        NSString *thread = snapshot[@"thread"] ?: threadId;
        if (thread.length) entry[@"thread"] = thread;

        [logEntries insertObject:entry atIndex:0];
        while (logEntries.count > SCI_LOG_MAX) [logEntries removeLastObject];

        saveLog();
    }

    NSLog(@"[SCInsta] Deleted message log: unsent message recorded (%@ text)", hadText ? @"with" : @"without");
}

+ (NSArray<NSDictionary *> *)entries {
    @synchronized (lock) {
        loadLogIfNeeded();
        return [logEntries copy];
    }
}

+ (void)clear {
    @synchronized (lock) {
        loadLogIfNeeded();
        [logEntries removeAllObjects];
        saveLog();
    }
}

@end


// MARK: - Log screen

@implementation SCIDeletedLogViewController {
    NSArray<NSDictionary *> *_entries;
    UILabel *_emptyLabel;
}

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"Silinen mesajlar";

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.numberOfLines = 0;
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.textColor = [UIColor secondaryLabelColor];
    _emptyLabel.text = @"Henüz kayıt yok.\n\nMesajlar yalnızca \"Silinen mesajları günlüğe kaydet\" açıkken ve Instagram çalışırken geldiyse kaydedilir.";
    self.tableView.backgroundView = _emptyLabel;

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Temizle"
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(clearTapped)];
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)reload {
    _entries = [SCIDeletedLog entries];
    _emptyLabel.hidden = _entries.count > 0;
    self.navigationItem.rightBarButtonItem.enabled = _entries.count > 0;
    [self.tableView reloadData];
}

- (void)clearTapped {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Silinen mesaj günlüğü temizlensin mi?"
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"İptal" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Temizle" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [SCIDeletedLog clear];
        [self reload];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _entries.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *entry = _entries[indexPath.row];

    static NSDateFormatter *formatter;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateStyle = NSDateFormatterMediumStyle;
        formatter.timeStyle = NSDateFormatterShortStyle;
    });

    NSString *text = entry[@"text"];
    NSDate *deletedAt = [NSDate dateWithTimeIntervalSince1970:[entry[@"deletedAt"] doubleValue]];

    NSMutableString *subtitle = [NSMutableString stringWithFormat:@"Silindi: %@", [formatter stringFromDate:deletedAt]];
    if ([entry[@"sender"] length]) [subtitle appendFormat:@" · gönderen ID %@", entry[@"sender"]];

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    UIListContentConfiguration *config = cell.defaultContentConfiguration;
    config.text = text.length ? text : @"(metin olmayan mesaj veya silinmeden önce görülemedi)";
    config.textProperties.numberOfLines = 0;
    config.textProperties.color = text.length ? [UIColor labelColor] : [UIColor secondaryLabelColor];
    config.secondaryText = subtitle;
    config.secondaryTextProperties.color = [UIColor secondaryLabelColor];
    cell.contentConfiguration = config;

    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *text = _entries[indexPath.row][@"text"];
    if (text.length) {
        [UIPasteboard generalPasteboard].string = text;
        [SCIUtils showSuccessHUDWithDescription:@"Panoya kopyalandı"];
    }

    [tableView deselectRowAtIndexPath:indexPath animated:YES];
}

@end
