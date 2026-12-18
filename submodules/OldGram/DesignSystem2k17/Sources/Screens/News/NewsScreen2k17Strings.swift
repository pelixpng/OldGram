import Foundation

// OldGram: the News tab's texts (NewsScreen2k17, its feed NewsFeedList2k17View). Telegram's language packs come from its
// servers and know nothing about these, so they live here, in Russian and English, as TabBar2k17Strings do. The feed's
// are the reference app's (ru.lproj/Localizable.strings) where it had them.
struct NewsScreen2k17Strings {
    /// The screen's title: the tab's own name; the title menu's first row too.
    let title: String
    /// The title while the archive's feed is shown, and the title menu's second row.
    let archive: String
    /// What VoiceOver says for the title (it opens the menu).
    let titleHint: String
    /// The end of the archive's feed while the archive holds no channel.
    let noArchivedChannels: String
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

    /// The pill over the feed while newer posts wait (the reference's FreshNewsButton).
    let freshNews: String
    /// The end of the feed: the number of posts in it (the reference's LoadingFooterView).
    let latestPosts: (Int) -> String
    /// The end of a feed known to be empty.
    let emptyFeed: String
    /// A post's "•••" sheet: its link copied, with a toast; the post in its channel; Cancel.
    let copyLink: String
    let linkCopied: String
    let goToChannel: String
    let cancel: String
    /// What VoiceOver says for the reactions popup the heart opens, and for a custom emoji in it whose file is not in
    /// yet (a built-in reaction is read as its emoji).
    let reactions: String
    let reaction: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        self.title = TabBar2k17Strings(languageCode: languageCode).name(of: .news)
        if languageCode.lowercased().hasPrefix("ru") {
            self.archive = "Архив"
            self.titleHint = "Переключает новости и архив"
            self.noArchivedChannels = "В архиве нет каналов"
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
            self.freshNews = "Свежие новости"
            self.latestPosts = { count in
                return "\(count) \(newsScreen2k17RussianLatestPosts(count))"
            }
            self.emptyFeed = "Новостей пока нет"
            self.copyLink = "Скопировать ссылку"
            self.linkCopied = "Ссылка скопирована"
            self.goToChannel = "Перейти в канал"
            self.cancel = "Отмена"
            self.reactions = "Реакции"
            self.reaction = "Реакция"
        } else {
            self.archive = "Archive"
            self.titleHint = "Switches between the news and the archive"
            self.noArchivedChannels = "No channels in the archive"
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
            self.freshNews = "New posts"
            self.latestPosts = { count in
                return count == 1 ? "1 recent post" : "\(count) recent posts"
            }
            self.emptyFeed = "No posts yet"
            self.copyLink = "Copy link"
            self.linkCopied = "Link copied"
            self.goToChannel = "Go to channel"
            self.cancel = "Cancel"
            self.reactions = "Reactions"
            self.reaction = "Reaction"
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

/// What follows the number at the end of the feed, as the reference's plurals had it: «1 последняя новость»,
/// «3 последних новости», «60 последних новостей».
private func newsScreen2k17RussianLatestPosts(_ count: Int) -> String {
    switch friendsScreen2k17RussianPluralForm(count) {
    case .one:
        return "последняя новость"
    case .few:
        return "последних новости"
    case .many:
        return "последних новостей"
    }
}
