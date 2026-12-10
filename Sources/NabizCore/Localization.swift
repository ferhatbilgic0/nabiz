import Foundation

/// Minimal two-language helper (Turkish / English). Turkish is used when it is
/// the user's first preferred language, English otherwise.
public enum L {
    public static let isTurkish: Bool = Locale.preferredLanguages.first?.hasPrefix("tr") ?? false
    public static func t(_ tr: String, _ en: String) -> String { isTurkish ? tr : en }
}
