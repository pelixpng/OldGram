import Foundation

// OldGram: the texts of a chat's «Вложения» in 2к17 (ChatAttachments2k17Screen), in Russian and English, as the other 2к17
// screens' strings are. The video and music lists' own texts are MediaLists2k17Strings', the grid's
// PhotoAlbums2k17Strings', the document rows' sizes and the voice rows' durations DialogBubbles2k17Strings'.

struct ChatAttachments2k17Strings {
    let isRussian: Bool

    /// The kinds, the bar's title and the title menu's rows: «Фотографии», «Видео», «Музыка», «Документы», «Ссылки», then
    /// Telegram's three the reference lacked, «Голосовые», «GIF» and «Опросы».
    let photos: String
    let videos: String
    let music: String
    let documents: String
    let links: String
    let voice: String
    let gifs: String
    let polls: String
    /// An empty kind's line.
    let noPhotos: String
    let noVideos: String
    let noMusic: String
    let noDocuments: String
    let noLinks: String
    let noVoice: String
    let noGifs: String
    let noPolls: String
    /// A voice row's title: a voice message, a round video message.
    let voiceMessage: String
    let videoMessage: String
    /// A document's title when its file has no name; a link's when its page has no title and its address no host.
    let document: String
    let link: String
    /// A poll's title when it has no question; a closed poll's grey line (before its votes, if any).
    let poll: String
    let pollClosed: String
    /// The message's sheet (a long press, a track's «•••»).
    let goToMessage: String
    let share: String
    let cancel: String
    /// What VoiceOver says for the back button, and the title's hint (it opens the kinds).
    let back: String
    let titleHint: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        if isRussian {
            self.photos = "Фотографии"
            self.videos = "Видео"
            self.music = "Музыка"
            self.documents = "Документы"
            self.links = "Ссылки"
            self.voice = "Голосовые"
            self.gifs = "GIF"
            self.polls = "Опросы"
            self.noPhotos = "Нет фотографий"
            self.noVideos = "Нет видеозаписей"
            self.noMusic = "Нет аудиозаписей"
            self.noDocuments = "Нет документов"
            self.noLinks = "Нет ссылок"
            self.noVoice = "Нет голосовых сообщений"
            self.noGifs = "Нет GIF"
            self.noPolls = "Нет опросов"
            self.voiceMessage = "Голосовое сообщение"
            self.videoMessage = "Видеосообщение"
            self.document = "Документ"
            self.link = "Ссылка"
            self.poll = "Опрос"
            self.pollClosed = "Опрос завершён"
            self.goToMessage = "Перейти к сообщению"
            self.share = "Поделиться"
            self.cancel = "Отмена"
            self.back = "Назад"
            self.titleHint = "Показывает виды вложений"
        } else {
            self.photos = "Photos"
            self.videos = "Videos"
            self.music = "Music"
            self.documents = "Documents"
            self.links = "Links"
            self.voice = "Voice"
            self.gifs = "GIFs"
            self.polls = "Polls"
            self.noPhotos = "No photos"
            self.noVideos = "No videos"
            self.noMusic = "No tracks"
            self.noDocuments = "No documents"
            self.noLinks = "No links"
            self.noVoice = "No voice messages"
            self.noGifs = "No GIFs"
            self.noPolls = "No polls"
            self.voiceMessage = "Voice message"
            self.videoMessage = "Video message"
            self.document = "Document"
            self.link = "Link"
            self.poll = "Poll"
            self.pollClosed = "Poll closed"
            self.goToMessage = "Go to message"
            self.share = "Share"
            self.cancel = "Cancel"
            self.back = "Back"
            self.titleHint = "Shows the kinds of attachments"
        }
    }

    /// `count` with the Russian noun form for it (1 документ, 2 документа, 5 документов) or the English one.
    private func plural(_ count: Int, one: String, few: String, many: String, englishOne: String, englishMany: String) -> String {
        if self.isRussian {
            switch friendsScreen2k17RussianPluralForm(count) {
            case .one:
                return one
            case .few:
                return few
            case .many:
                return many
            }
        } else {
            return count == 1 ? englishOne : englishMany
        }
    }

    /// The documents' end: «12 документов».
    func documentsCount(_ count: Int) -> String {
        if count <= 0 {
            return self.noDocuments
        }
        return "\(count) " + self.plural(count, one: "документ", few: "документа", many: "документов", englishOne: "document", englishMany: "documents")
    }

    /// The links' end: «12 ссылок».
    func linksCount(_ count: Int) -> String {
        if count <= 0 {
            return self.noLinks
        }
        return "\(count) " + self.plural(count, one: "ссылка", few: "ссылки", many: "ссылок", englishOne: "link", englishMany: "links")
    }

    /// The voice messages' end: «12 голосовых сообщений».
    func voiceCount(_ count: Int) -> String {
        if count <= 0 {
            return self.noVoice
        }
        return "\(count) " + self.plural(count, one: "голосовое сообщение", few: "голосовых сообщения", many: "голосовых сообщений", englishOne: "voice message", englishMany: "voice messages")
    }

    /// The GIFs' end: «12 GIF».
    func gifsCount(_ count: Int) -> String {
        if count <= 0 {
            return self.noGifs
        }
        return self.isRussian ? "\(count) GIF" : (count == 1 ? "1 GIF" : "\(count) GIFs")
    }

    /// The polls' end: «12 опросов».
    func pollsCount(_ count: Int) -> String {
        if count <= 0 {
            return self.noPolls
        }
        return "\(count) " + self.plural(count, one: "опрос", few: "опроса", many: "опросов", englishOne: "poll", englishMany: "polls")
    }

    /// A poll's votes, the thousands grouped: «1 843 голоса», "1,843 votes".
    func votes(_ count: Int) -> String {
        let number = self.groupedNumber(count)
        return "\(number) " + self.plural(count, one: "голос", few: "голоса", many: "голосов", englishOne: "vote", englishMany: "votes")
    }

    /// A poll row's grey line: «12 голосов» while it is open; «Опрос завершён», with « · 12 голосов» when it has votes,
    /// once it is over.
    func pollSubtitle(votes: Int, isClosed: Bool) -> String {
        if isClosed {
            return votes > 0 ? "\(self.pollClosed) · \(self.votes(votes))" : self.pollClosed
        }
        return self.votes(max(0, votes))
    }

    /// `count` with its thousands grouped: a no-break space in Russian («1 843»), a comma in English ("1,843").
    private func groupedNumber(_ count: Int) -> String {
        let digits = String(max(0, count))
        let separator: Character = self.isRussian ? "\u{00A0}" : ","
        var result = ""
        for (index, character) in digits.enumerated() {
            if index > 0 && (digits.count - index) % 3 == 0 {
                result.append(separator)
            }
            result.append(character)
        }
        return result
    }
}
