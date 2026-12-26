import Foundation

/// Supported languages for translation
struct SupportedLanguage: Identifiable {
    let code: String
    let name: String
    let flag: String
    
    var id: String { code }
}

enum LanguageList {
    /// Target languages offered by the translation settings.
    static let supported: [SupportedLanguage] = [
        SupportedLanguage(code: "zh-Hant", name: "繁體中文", flag: "🇹🇼"),
        SupportedLanguage(code: "zh-Hans", name: "簡體中文", flag: "🇨🇳"),
        SupportedLanguage(code: "en", name: "English", flag: "🇺🇸"),
        SupportedLanguage(code: "ja", name: "日本語", flag: "🇯🇵"),
        SupportedLanguage(code: "ko", name: "한국어", flag: "🇰🇷"),
        SupportedLanguage(code: "fr", name: "Français", flag: "🇫🇷"),
        SupportedLanguage(code: "de", name: "Deutsch", flag: "🇩🇪"),
        SupportedLanguage(code: "es", name: "Español", flag: "🇪🇸"),
        SupportedLanguage(code: "it", name: "Italiano", flag: "🇮🇹"),
        SupportedLanguage(code: "pt", name: "Português", flag: "🇧🇷"),
        SupportedLanguage(code: "ru", name: "Русский", flag: "🇷🇺"),
        SupportedLanguage(code: "ar", name: "العربية", flag: "🇸🇦"),
        SupportedLanguage(code: "th", name: "ไทย", flag: "🇹🇭"),
        SupportedLanguage(code: "vi", name: "Tiếng Việt", flag: "🇻🇳"),
        SupportedLanguage(code: "id", name: "Bahasa Indonesia", flag: "🇮🇩"),
        SupportedLanguage(code: "tr", name: "Türkçe", flag: "🇹🇷"),
        SupportedLanguage(code: "pl", name: "Polski", flag: "🇵🇱"),
        SupportedLanguage(code: "uk", name: "Українська", flag: "🇺🇦"),
        SupportedLanguage(code: "hi", name: "हिन्दी", flag: "🇮🇳"),
    ]
    
    /// Get display name for a language code
    static func nameFor(code: String) -> String {
        supported.first(where: { $0.code == code })?.name ?? code
    }
    
    /// Get flag emoji for a language code
    static func flagFor(code: String) -> String {
        supported.first(where: { $0.code == code })?.flag ?? "🌐"
    }
}
