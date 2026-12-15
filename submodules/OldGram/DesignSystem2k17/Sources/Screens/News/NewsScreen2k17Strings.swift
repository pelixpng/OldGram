import Foundation

// OldGram: the News tab's texts (NewsScreen2k17). Telegram's language packs come from its servers and know nothing about
// these, so they live here, in Russian and English, as TabBar2k17Strings do.
struct NewsScreen2k17Strings {
    /// The screen's title: the tab's own name.
    let title: String
    /// Under the camera's circle at the head of the stories.
    let story: String
    /// Under the account's own stories, after the camera: short, since «Моя история» (74 pt at 12 pt) is wider than
    /// a column.
    let myStory: String
    /// What VoiceOver says for the bar's camera.
    let camera: String
    /// What VoiceOver adds to a story that has not been seen.
    let unseen: String
    /// Why the camera does not open: the account has as many stories up as it may have (`limit`).
    let storyLimit: (Int) -> String
    /// Why the camera does not open: Telegram lets only Premium accounts post stories.
    let premiumOnly: String
    /// Why the camera does not open: a call is going on.
    let duringCall: String
    let ok: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        self.title = TabBar2k17Strings(languageCode: languageCode).name(of: .news)
        if languageCode.lowercased().hasPrefix("ru") {
            self.story = "История"
            self.myStory = "Вы"
            self.camera = "Новая история"
            self.unseen = "не просмотрена"
            self.storyLimit = { limit in
                return "Сейчас можно опубликовать не больше \(limit) \(newsScreen2k17RussianStories(limit)) за сутки."
            }
            self.premiumOnly = "Публиковать истории могут только подписчики Telegram Premium."
            self.duringCall = "Во время звонка опубликовать историю нельзя."
            self.ok = "OK"
        } else {
            self.story = "Story"
            self.myStory = "You"
            self.camera = "New story"
            self.unseen = "not seen"
            self.storyLimit = { limit in
                return "You can post no more than \(limit) \(limit == 1 ? "story" : "stories") a day."
            }
            self.premiumOnly = "Only Telegram Premium subscribers can post stories."
            self.duringCall = "You can't post a story during a call."
            self.ok = "OK"
        }
    }
}

/// «истории» after «не больше N» (the genitive): «1 истории», «3 историй», «100 историй».
private func newsScreen2k17RussianStories(_ count: Int) -> String {
    let lastTwo = count % 100
    let last = count % 10
    if last == 1 && lastTwo != 11 {
        return "истории"
    }
    return "историй"
}
