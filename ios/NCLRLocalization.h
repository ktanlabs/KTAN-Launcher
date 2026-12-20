#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Posted on the main thread after the interface language changes. Pages
/// rebuild themselves on this notification, so no restart is needed.
FOUNDATION_EXPORT NSString *const NCLRLanguageDidChangeNotification;
/// The NSUserDefaults key that stores the selected language.
FOUNDATION_EXPORT NSString *const NCLRLanguagePreferenceKey;
/// The language used when nothing (or an unsupported value) is saved.
FOUNDATION_EXPORT NSString *const NCLRDefaultLanguage;

/// Supported interface languages, default first: tr-TR, en-US.
NSArray<NSString *> *NCLRSupportedLanguages(void);
/// The selected language, restored from NSUserDefaults on first use.
NSString *NCLRCurrentLanguage(void);
/// The name of a language in the current interface language.
NSString *NCLRLanguageDisplayName(NSString *language);
/// Stores and applies a language. Posts NCLRLanguageDidChangeNotification
/// when the language actually changes.
void NCLRSetLanguage(NSString *language);

/// Looks up a key in the current language table. Falls back to the default
/// language table, then to the key itself, so a missing entry never crashes
/// or shows an empty label.
NSString *NCLRT(NSString *key);
/// Formats a translated pattern with the given arguments (like
/// [NSString stringWithFormat:]): NCLRTFormat(@"download.count", count).
NSString *NCLRTFormat(NSString *key, ...) NS_FORMAT_FUNCTION(1, 2);

NS_ASSUME_NONNULL_END
