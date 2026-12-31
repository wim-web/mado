import Foundation

public enum ThumbnailSizePreference {
    public static let key = "thumbnailSize"
    public static let defaultSize = ThumbnailLayout.SizeMode.medium

    public static func current(defaults: UserDefaults = .standard) -> ThumbnailLayout.SizeMode {
        (defaults.object(forKey: key) as? String).flatMap(ThumbnailLayout.SizeMode.init(rawValue:)) ?? defaultSize
    }
}
