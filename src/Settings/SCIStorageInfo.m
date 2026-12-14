#import "SCIStorageInfo.h"
#import "../Utils.h"
#import "../Features/Vault/SCIVault.h"

static unsigned long long sizeOfPath(NSString *path) {
    NSFileManager *fileManager = [NSFileManager defaultManager];

    BOOL isDirectory = NO;
    if (![fileManager fileExistsAtPath:path isDirectory:&isDirectory]) return 0;

    if (!isDirectory) {
        return [[fileManager attributesOfItemAtPath:path error:nil] fileSize];
    }

    unsigned long long total = 0;
    NSDirectoryEnumerator *enumerator = [fileManager enumeratorAtPath:path];

    for (__unused NSString *relativePath in enumerator) {
        NSDictionary *attributes = enumerator.fileAttributes;
        if ([attributes.fileType isEqualToString:NSFileTypeRegular]) {
            total += attributes.fileSize;
        }
    }

    return total;
}

static NSString *formatBytes(unsigned long long bytes) {
    return [NSByteCountFormatter stringFromByteCount:(long long)bytes countStyle:NSByteCountFormatterCountStyleFile];
}

@implementation SCIStorageInfo

+ (void)presentSummaryAlert {
    NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *library = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject;

    unsigned long long vaultBytes = sizeOfPath([SCIVault directory].path);
    unsigned long long logBytes = sizeOfPath([documents stringByAppendingPathComponent:@"SCInstaDeletedMessages.json"]);
    unsigned long long cacheBytes = sizeOfPath([library stringByAppendingPathComponent:@"Caches"]) + sizeOfPath(NSTemporaryDirectory());

    NSString *message = [NSString stringWithFormat:@"Kasa: %@ (%lu dosya)\nSilinen mesaj günlüğü: %@\nÖnbellek ve geçici dosyalar: %@",
                         formatBytes(vaultBytes), (unsigned long)[SCIVault items].count, formatBytes(logBytes), formatBytes(cacheBytes)];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Depolama kullanımı"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Önbelleği temizle" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [SCIUtils cleanCache];
        [SCIUtils showSuccessHUDWithDescription:@"Önbellek temizlendi"];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleCancel handler:nil]];

    [topMostController() presentViewController:alert animated:YES completion:nil];
}

@end
