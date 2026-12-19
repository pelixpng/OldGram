import Foundation

// OldGram: the tokens of the 2к17 «Общие группы» (Screens/CommonGroups: CommonGroups2k17Screen), in their own file as the
// other screens' are. Its rows, bar and colours are the Groups screen's (Tokens2k17.Groups, Tokens2k17.Friends).
extension Tokens2k17 {
    public enum CommonGroups {
        /// How long the server's first page is awaited (the spinner) before the list says it did not load; the list
        /// still shows the groups if they come later.
        public static let loadTimeout: Double = 15.0
    }
}
