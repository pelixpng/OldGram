import Foundation

// OldGram: the two design systems the user chooses between after signing in. They share no components:
// each lives in its own module (DesignSystem2k17, DesignSystem2k14). See submodules/OldGram/README.md.
public enum OldGramDesignSystem: String, CaseIterable {
    // The raw values are what is stored on the device: never change them.
    case y2k17 = "2k17"
    case y2k14 = "2k14"

    /// The name shown to the user. It is written the same way in every language.
    public var displayName: String {
        switch self {
        case .y2k17:
            return "2к17"
        case .y2k14:
            return "2к14"
        }
    }
}
