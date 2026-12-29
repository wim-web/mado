import Foundation

public enum ThumbnailSizePreference {
    public static let key = "thumbnailSize"
    private static let altTabKey = "appearanceSize"

    private static func resolve(mado: String?, altTab: @autoclosure () -> String?) -> ThumbnailLayout.SizeMode {
        mado.flatMap(ThumbnailLayout.SizeMode.init(rawValue:))
            ?? altTab().flatMap(ThumbnailLayout.SizeMode.init(rawValue:))
            ?? .medium
    }

    public static func current(defaults: UserDefaults = .standard, altTabDefaults: UserDefaults? = nil)
        -> ThumbnailLayout.SizeMode {
        resolve(mado: defaults.object(forKey: key) as? String, altTab: altTabSize(defaults: altTabDefaults))
    }

    public static var inherited: ThumbnailLayout.SizeMode {
        resolve(mado: nil, altTab: altTabSize(defaults: nil))
    }

    private static func altTabSize(defaults: UserDefaults?) -> String? {
        if let defaults {
            return defaults.object(forKey: altTabKey) as? String
        }
        return CFPreferencesCopyValue(altTabKey as CFString, "com.lwouis.alt-tab-macos" as CFString,
                                      kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? String
    }
}
