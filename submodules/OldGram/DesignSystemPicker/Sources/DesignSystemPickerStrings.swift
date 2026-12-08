import Foundation

// OldGram: the picker's own texts. Telegram's language packs come from its servers and know nothing about
// OldGram, so these live here, in Russian and English. The system names are not translated.
struct DesignSystemPickerStrings {
    let title: String
    let text: String
    let continueTitle: String

    init(languageCode: String) {
        if languageCode.lowercased().hasPrefix("ru") {
            self.title = "Выберите дизайн"
            self.text = "В OldGram две дизайн-системы, совсем не похожие друг на друга. Выбор запомнится на этом устройстве."
            self.continueTitle = "Продолжить"
        } else {
            self.title = "Choose a design"
            self.text = "OldGram has two design systems that look nothing alike. Your choice is remembered on this device."
            self.continueTitle = "Continue"
        }
    }
}
