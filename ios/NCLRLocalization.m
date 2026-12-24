#import "NCLRLocalization.h"
#import <dispatch/dispatch.h>
#import <stdarg.h>

NSString *const NCLRLanguageDidChangeNotification = @"NCLRLanguageDidChangeNotification";
NSString *const NCLRLanguagePreferenceKey = @"NCLRLanguage";
NSString *const NCLRDefaultLanguage = @"tr-TR";
static NSString *const NCLREnglishLanguage = @"en-US";

NSArray<NSString *> *NCLRSupportedLanguages(void) {
    return @[NCLRDefaultLanguage, NCLREnglishLanguage];
}

static BOOL NCLRValidLanguage(id value) {
    return [value isKindOfClass:NSString.class] &&
        [NCLRSupportedLanguages() containsObject:value];
}

static NSDictionary<NSString *, NSString *> *NCLRLanguageTable(NSString *language) {
    static NSMutableDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *tables;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ tables = [NSMutableDictionary dictionary]; });
    @synchronized (tables) {
        NSDictionary<NSString *, NSString *> *cached = tables[language];
        if (cached) return cached;
        NSBundle *bundle = NSBundle.mainBundle;
        NSString *path = [bundle pathForResource:language ofType:@"json" inDirectory:@"Localization"];
        if (!path) path = [bundle pathForResource:language ofType:@"json"];
        NSData *data = path ? [NSData dataWithContentsOfFile:path] : nil;
        id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSMutableDictionary<NSString *, NSString *> *table = [NSMutableDictionary dictionary];
        if ([json isKindOfClass:NSDictionary.class]) {
            for (id key in (NSDictionary *)json) {
                id value = ((NSDictionary *)json)[key];
                if ([key isKindOfClass:NSString.class] && [value isKindOfClass:NSString.class]) {
                    table[key] = value;
                }
            }
        }
        tables[language] = [table copy];
        return tables[language];
    }
}

NSString *NCLRCurrentLanguage(void) {
    NSString *saved = [NSUserDefaults.standardUserDefaults stringForKey:NCLRLanguagePreferenceKey];
    return NCLRValidLanguage(saved) ? saved : NCLRDefaultLanguage;
}

NSString *NCLRLanguageDisplayName(NSString *language) {
    if ([language isEqualToString:NCLREnglishLanguage]) {
        return [NCLRCurrentLanguage() isEqualToString:NCLREnglishLanguage] ? @"English" : @"İngilizce";
    }
    return [NCLRCurrentLanguage() isEqualToString:NCLREnglishLanguage] ? @"Turkish" : @"Türkçe";
}

void NCLRSetLanguage(NSString *language) {
    NSString *value = NCLRValidLanguage(language) ? language : NCLRDefaultLanguage;
    NSString *previous = NCLRCurrentLanguage();
    [NSUserDefaults.standardUserDefaults setObject:value forKey:NCLRLanguagePreferenceKey];
    if (![previous isEqualToString:value]) {
        [[NSNotificationCenter defaultCenter]
            postNotificationName:NCLRLanguageDidChangeNotification object:nil];
    }
}

NSString *NCLRT(NSString *key) {
    if (key.length == 0) return @"";
    NSString *language = NCLRCurrentLanguage();
    NSString *value = NCLRLanguageTable(language)[key];
    if (value.length > 0) return value;
    // Fallback: the default language, then the key itself.
    if (![language isEqualToString:NCLRDefaultLanguage]) {
        value = NCLRLanguageTable(NCLRDefaultLanguage)[key];
        if (value.length > 0) return value;
    }
    return key;
}

NSString *NCLRTFormat(NSString *key, ...) {
    va_list arguments;
    va_start(arguments, key);
    NSString *format = NCLRT(key);
    NSString *text = [[NSString alloc] initWithFormat:format arguments:arguments];
    va_end(arguments);
    return text;
}
