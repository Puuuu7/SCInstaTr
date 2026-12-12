#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#import "SCISettingsBackup.h"
#import "TweakSettings.h"
#import "SCISetting.h"
#import "../Utils.h"
#import "../Tweak.h"

static NSString *const kBackupFormat = @"SCInsta-Settings";

// MARK: - Collect keys from the settings tree

static void collectKeysFromMenu(UIMenu *menu, NSMutableSet<NSString *> *keys) {
    for (id child in menu.children) {
        if ([child isKindOfClass:[UIMenu class]]) {
            collectKeysFromMenu(child, keys);
        }
        else if ([child isKindOfClass:[UICommand class]]) {
            NSString *key = ((UICommand *)child).propertyList[@"defaultsKey"];
            if ([key isKindOfClass:[NSString class]] && key.length) [keys addObject:key];
        }
    }
}

static void collectKeysFromSections(NSArray *sections, NSMutableSet<NSString *> *keys) {
    for (NSDictionary *section in sections) {
        for (SCISetting *row in section[@"rows"]) {
            if (![row isKindOfClass:[SCISetting class]]) continue;

            if (row.defaultsKey.length) [keys addObject:row.defaultsKey];
            if (row.baseMenu) collectKeysFromMenu(row.baseMenu, keys);
            if (row.navSections.count) collectKeysFromSections(row.navSections, keys);
        }
    }
}


// MARK: - Import handler (delegate must stay alive while the picker is open)

@interface SCISettingsImportDelegate : NSObject <UIDocumentPickerDelegate>
@end

static SCISettingsImportDelegate *activeImportDelegate;

@implementation SCISettingsImportDelegate

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;

    // Release this delegate only after the current call has returned
    dispatch_async(dispatch_get_main_queue(), ^{ activeImportDelegate = nil; });
    if (!url) return;

    // The picker was opened with asCopy:YES, so this is our own readable copy
    NSData *data = [NSData dataWithContentsOfURL:url];
    id root = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;

    NSDictionary *settings = [root isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)root)[@"settings"] : nil;
    BOOL validFormat = [root isKindOfClass:[NSDictionary class]] && [((NSDictionary *)root)[@"format"] isEqualToString:kBackupFormat];

    if (!validFormat || ![settings isKindOfClass:[NSDictionary class]]) {
        [SCIUtils showErrorHUDWithDescription:@"Bu bir SCInsta ayar yedeği değil"];
        return;
    }

    NSSet<NSString *> *knownKeys = [SCISettingsBackup knownSettingKeys];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSUInteger applied = 0;

    for (NSString *key in settings) {
        id value = settings[key];

        // Only touch settings that exist in this version of the tweak, and only plain values
        if (![knownKeys containsObject:key]) continue;
        if (![value isKindOfClass:[NSNumber class]] && ![value isKindOfClass:[NSString class]]) continue;

        [defaults setObject:value forKey:key];
        applied++;
    }

    NSLog(@"[SCInsta] Settings backup: restored %lu settings", (unsigned long)applied);

    // The picker is still animating away at this point, so wait a moment before presenting
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Ayarlar geri yüklendi"
                                                                       message:[NSString stringWithFormat:@"%lu ayar geri yüklendi. Hepsinin geçerli olması için Instagram'ı yeniden başlat.", (unsigned long)applied]
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Yeniden başlat" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            exit(0);
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Sonra" style:UIAlertActionStyleCancel handler:nil]];

        [topMostController() presentViewController:alert animated:YES completion:nil];
    });
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    dispatch_async(dispatch_get_main_queue(), ^{ activeImportDelegate = nil; });
}

@end


// MARK: - Public API

@implementation SCISettingsBackup

+ (NSSet<NSString *> *)knownSettingKeys {
    NSMutableSet<NSString *> *keys = [NSMutableSet set];
    collectKeysFromSections([SCITweakSettings sections], keys);
    return keys;
}

+ (void)exportSettings {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];

    for (NSString *key in [self knownSettingKeys]) {
        id value = [defaults objectForKey:key];
        if ([value isKindOfClass:[NSNumber class]] || [value isKindOfClass:[NSString class]]) {
            settings[key] = value;
        }
    }

    NSDictionary *root = @{
        @"format": kBackupFormat,
        @"tweakVersion": SCIVersionString ?: @"",
        @"instagramVersion": [SCIUtils IGVersionString] ?: @"",
        @"exportedAt": @([[NSDate date] timeIntervalSince1970]),
        @"settings": settings
    };

    NSError *jsonError;
    NSData *data = [NSJSONSerialization dataWithJSONObject:root options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:&jsonError];
    if (!data) {
        NSLog(@"[SCInsta] Settings backup: export failed: %@", jsonError);
        [SCIUtils showErrorHUDWithDescription:@"Yedek oluşturulamadı"];
        return;
    }

    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"yyyyMMdd-HHmmss";
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];

    NSString *fileName = [NSString stringWithFormat:@"SCInsta-settings-%@.json", [formatter stringFromDate:[NSDate date]]];
    NSURL *fileURL = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:fileName]];

    if (![data writeToURL:fileURL atomically:YES]) {
        [SCIUtils showErrorHUDWithDescription:@"Yedek dosyası yazılamadı"];
        return;
    }

    [SCIUtils showShareVC:fileURL];
}

+ (void)importSettings {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];

    activeImportDelegate = [[SCISettingsImportDelegate alloc] init];
    picker.delegate = activeImportDelegate;

    [topMostController() presentViewController:picker animated:YES completion:nil];
}

@end
