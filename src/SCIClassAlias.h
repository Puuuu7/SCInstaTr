// Prefix header, force-included into every source file by the Makefile (-include).
//
// Newer Instagram versions moved many classes into Swift modules, e.g. IGDirectComposer became
// IGDirectComposer.IGDirectComposer (runtime name _TtC16IGDirectComposer16IGDirectComposer).
// Logos hooks and our own lookups ask for the old ObjC name and silently get nil.
//
// The macros below route every objc_getClass / NSClassFromString call in *our* code (including
// the code Logos generates for %hook and %c) through a resolver that tries the old name first,
// then known and guessed Swift names. Instagram's own lookups are not affected.
// Settings > Hata ayıklama > "Swift sınıf eşlemesini kapat" turns the fallback off.

#ifndef SCI_CLASS_ALIAS_H
#define SCI_CLASS_ALIAS_H

#ifdef __OBJC__

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

#ifdef __cplusplus
extern "C" {
#endif

// objc_getClass with the Swift-name fallback
Class _Nullable SCIGetClassAliased(const char * _Nullable name);

// NSClassFromString with the Swift-name fallback
Class _Nullable SCIClassFromStringAliased(NSString * _Nullable name);

// Finds a class by its old name or any known / guessed Swift name, regardless of the setting.
// resolvedName receives the runtime name that matched.
Class _Nullable SCIResolveClassAnyName(NSString * _Nonnull name, NSString * _Nullable * _Nullable resolvedName);

// NO when the user turned the fallback off (read once per launch)
BOOL SCIClassAliasesEnabled(void);

#ifdef __cplusplus
}
#endif

// Function-like macros: a parenthesized name, (objc_getClass)(...), still reaches the real function
#define objc_getClass(name) SCIGetClassAliased(name)
#define NSClassFromString(name) SCIClassFromStringAliased(name)

#endif // __OBJC__

#endif // SCI_CLASS_ALIAS_H
