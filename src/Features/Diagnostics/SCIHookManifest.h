#import <Foundation/Foundation.h>

// Filled by tools/gen_hook_manifest.py from Logos output (SCIHookManifest.m)

typedef NS_OPTIONS(uint8_t, SCIHookManifestFlags) {
    SCIHookManifestFlagClassMethod = 1 << 0, // +method hook
    SCIHookManifestFlagCustomInit  = 1 << 1, // class resolved in code via %init(Group, Cls = expr)
};

typedef struct {
    const char *file;     // source file, relative to src/ (without "Features/")
    const char *cls;      // class name as written in the hook
    const char *selector; // NULL for a plain class lookup (objc_getClass / NSClassFromString / %c)
    uint8_t flags;
} SCIHookManifestEntry;

extern const SCIHookManifestEntry SCIHookManifest[];
extern const NSUInteger SCIHookManifestCount;
