import Foundation
import Observation

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    var id: String { rawValue }

    var resolved: ResolvedLanguage {
        switch self {
        case .simplifiedChinese: return .simplifiedChinese
        case .english: return .english
        }
    }

    /// Default selection when the user has not picked a language yet: Chinese systems
    /// start in Simplified Chinese, every other system language starts in English.
    static func defaultForSystem(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        guard let system = preferredLanguages.first?.lowercased() else { return .english }
        return system.hasPrefix("zh") ? .simplifiedChinese : .english
    }
}

enum ResolvedLanguage: String, Sendable {
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    var locale: Locale { Locale(identifier: rawValue) }
}

indirect enum LocalizedText: Sendable, Equatable {
    case literal(String)
    case key(String, [String: LocalizedText])
    case joined([LocalizedText], separator: String)
    case projectName(String)

    static func text(_ key: String, _ values: [String: String] = [:]) -> LocalizedText {
        .key(key, values.mapValues { .literal($0) })
    }

    static func join(_ parts: [LocalizedText], separator: String = "\n") -> LocalizedText {
        .joined(parts, separator: separator)
    }
}

enum L10n {
    static let preferenceKey = "appLanguage"

    private final class BundleCache: @unchecked Sendable {
        private let lock = NSLock()
        private var bundles: [String: Bundle] = [:]

        func bundle(root: Bundle, language: ResolvedLanguage) -> Bundle {
            let key = root.bundlePath + "|" + language.rawValue
            lock.lock()
            defer { lock.unlock() }
            if let cached = bundles[key] { return cached }
            let url = root.url(forResource: language.rawValue, withExtension: "lproj")
            let resolved = url.flatMap(Bundle.init(url:)) ?? root
            bundles[key] = resolved
            return resolved
        }
    }

    private static let bundleCache = BundleCache()

    nonisolated static func resolve(preference: AppLanguage) -> ResolvedLanguage {
        preference.resolved
    }

    nonisolated static func currentLanguage(
        defaults: UserDefaults = .standard,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> ResolvedLanguage {
        let stored = defaults.string(forKey: preferenceKey).flatMap(AppLanguage.init(rawValue:))
        let preference = stored ?? AppLanguage.defaultForSystem(preferredLanguages: preferredLanguages)
        return resolve(preference: preference)
    }

    nonisolated static func rawString(
        _ key: String,
        language: ResolvedLanguage,
        bundle root: Bundle = .main
    ) -> String {
        let bundle = bundleCache.bundle(root: root, language: language)
        let value = bundle.localizedString(forKey: key, value: nil, table: "Localizable")
        if value != key || language == .english { return value }

        let fallbackBundle = bundleCache.bundle(root: root, language: .english)
        let fallback = fallbackBundle.localizedString(forKey: key, value: nil, table: "Localizable")
        return fallback != key ? fallback : value
    }

    nonisolated static func text(
        _ key: String,
        _ values: [String: String] = [:],
        language: ResolvedLanguage? = nil,
        bundle: Bundle = .main,
        defaults: UserDefaults = .standard
    ) -> String {
        let resolved = language ?? currentLanguage(defaults: defaults)
        let template = rawString(key, language: resolved, bundle: bundle)
        guard !values.isEmpty else { return template }
        return render(template, values: values)
    }

    nonisolated static func resolve(
        _ content: LocalizedText,
        language: ResolvedLanguage? = nil,
        bundle: Bundle = .main,
        defaults: UserDefaults = .standard
    ) -> String {
        let resolved = language ?? currentLanguage(defaults: defaults)
        return renderContent(content, language: resolved, bundle: bundle)
    }

    private nonisolated static func renderContent(
        _ content: LocalizedText,
        language: ResolvedLanguage,
        bundle: Bundle
    ) -> String {
        switch content {
        case .literal(let value):
            return value
        case .projectName(let raw):
            return projectName(raw, language: language, bundle: bundle)
        case .key(let key, let arguments):
            let resolved = arguments.mapValues { renderContent($0, language: language, bundle: bundle) }
            return text(key, resolved, language: language, bundle: bundle)
        case .joined(let parts, let separator):
            return parts.map { renderContent($0, language: language, bundle: bundle) }.joined(separator: separator)
        }
    }

    private nonisolated static func render(_ template: String, values: [String: String]) -> String {
        var output = ""
        var cursor = template.startIndex
        while cursor < template.endIndex {
            guard let open = template[cursor...].firstIndex(of: "{") else {
                output += template[cursor...]
                break
            }
            output += template[cursor..<open]
            let nameStart = template.index(after: open)
            guard let close = template[nameStart...].firstIndex(of: "}") else {
                output += template[open...]
                break
            }
            let name = String(template[nameStart..<close])
            if let value = values[name] {
                output += value
            } else {
                output += template[open...close]
            }
            cursor = template.index(after: close)
        }
        return output
    }

    nonisolated static func roleName(
        _ raw: String,
        language: ResolvedLanguage? = nil,
        bundle: Bundle = .main
    ) -> String {
        let key: String
        switch raw {
        case "Front": key = "role.front"
        case "Back": key = "role.back"
        case "DB": key = "role.db"
        case "Cache": key = "role.cache"
        case "MCP": key = "role.mcp"
        case "Claude": key = "role.claude"
        default: return raw
        }
        return text(key, language: language, bundle: bundle)
    }

    nonisolated static func projectName(
        _ raw: String,
        language: ResolvedLanguage? = nil,
        bundle: Bundle = .main
    ) -> String {
        raw == "Other" ? text("project.other", language: language, bundle: bundle) : raw
    }

    nonisolated static func timeString(_ date: Date, language: ResolvedLanguage? = nil) -> String {
        let formatter = DateFormatter()
        formatter.locale = (language ?? currentLanguage()).locale
        formatter.dateStyle = .none
        formatter.timeStyle = .medium
        return formatter.string(from: date)
    }
}

@MainActor
@Observable
final class LanguageSettings {
    static let shared = LanguageSettings()

    var preference: AppLanguage {
        didSet {
            guard preference != oldValue else { return }
            defaults.set(preference.rawValue, forKey: L10n.preferenceKey)
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let preferredLanguages: [String]

    /// Selection used before the user picks a language and after resetting settings.
    var defaultPreference: AppLanguage {
        AppLanguage.defaultForSystem(preferredLanguages: preferredLanguages)
    }

    var effectiveLanguage: ResolvedLanguage { preference.resolved }

    var locale: Locale { effectiveLanguage.locale }

    init(defaults: UserDefaults = .standard, preferredLanguages: [String] = Locale.preferredLanguages) {
        self.defaults = defaults
        self.preferredLanguages = preferredLanguages
        let stored = defaults.string(forKey: L10n.preferenceKey).flatMap(AppLanguage.init(rawValue:))
        self.preference = stored ?? AppLanguage.defaultForSystem(preferredLanguages: preferredLanguages)
    }

    func resetToDefault() {
        preference = defaultPreference
        defaults.removeObject(forKey: L10n.preferenceKey)
    }
}
