#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Export / import every SCInsta setting as a small JSON file.
@interface SCISettingsBackup : NSObject

// Writes the settings to a temporary JSON file and opens the share sheet (Save to Files, AirDrop, ...)
+ (void)exportSettings;

// Opens the Files picker, then applies the chosen backup
+ (void)importSettings;

// All user-defaults keys that appear in the settings UI (switches, steppers and menus)
+ (NSSet<NSString *> *)knownSettingKeys;

@end

NS_ASSUME_NONNULL_END
