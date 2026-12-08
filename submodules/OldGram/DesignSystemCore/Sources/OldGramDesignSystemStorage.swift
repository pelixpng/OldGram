import Foundation

// OldGram: remembers the chosen design system for the whole device, not per account. It is kept in the
// app group's defaults, so the extensions can read it too.
public final class OldGramDesignSystemStorage {
    private static let key = "OldGram.designSystem"

    private let defaults: UserDefaults

    public init(appGroupName: String) {
        self.defaults = UserDefaults(suiteName: appGroupName) ?? UserDefaults.standard
    }

    /// nil until the user has chosen.
    public var selected: OldGramDesignSystem? {
        get {
            guard let rawValue = self.defaults.string(forKey: OldGramDesignSystemStorage.key) else {
                return nil
            }
            return OldGramDesignSystem(rawValue: rawValue)
        }
        set {
            if let newValue {
                self.defaults.set(newValue.rawValue, forKey: OldGramDesignSystemStorage.key)
            } else {
                self.defaults.removeObject(forKey: OldGramDesignSystemStorage.key)
            }
        }
    }
}
