import Foundation

// OldGram: the texts of a channel's «Видео» and «Музыка» in 2к17 (VideoList2k17Screen, MusicList2k17Screen), in Russian
// and English, as the other 2к17 screens' strings are.

struct MediaLists2k17Strings {
    let isRussian: Bool

    /// The bars: «Видео», «Музыка».
    let videoTitle: String
    let musicTitle: String
    /// What VoiceOver says for the back button.
    let back: String
    /// A video's title when its post has no text and its file no name.
    let untitledVideo: String
    /// A track's title when its file has neither a title nor a name, and its performer when it has none.
    let untitledTrack: String
    let unknownPerformer: String
    /// The list's end when the search finds nothing among the rows read.
    let nothingFound: String
    let noVideos: String
    let noTracks: String
    /// A track's «•••» sheet.
    let goToPost: String
    let share: String
    let cancel: String
    /// What VoiceOver says for the «•••», and for the playing track's state.
    let more: String
    let playing: String
    let paused: String
    /// The search band's texts («Поиск», «Отмена»): Friends', whose band (FriendsSearchBand2k17View) the video list shows.
    let searchBand: FriendsScreen2k17Strings

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        self.searchBand = FriendsScreen2k17Strings(languageCode: languageCode)
        if isRussian {
            self.videoTitle = "Видео"
            self.musicTitle = "Музыка"
            self.back = "Назад"
            self.untitledVideo = "Видео"
            self.untitledTrack = "Аудиозапись"
            self.unknownPerformer = "Неизвестный исполнитель"
            self.nothingFound = "Ничего не найдено"
            self.noVideos = "Нет видеозаписей"
            self.noTracks = "Нет аудиозаписей"
            self.goToPost = "Перейти к записи"
            self.share = "Поделиться"
            self.cancel = "Отмена"
            self.more = "Ещё"
            self.playing = "Воспроизводится"
            self.paused = "Пауза"
        } else {
            self.videoTitle = "Videos"
            self.musicTitle = "Music"
            self.back = "Back"
            self.untitledVideo = "Video"
            self.untitledTrack = "Audio"
            self.unknownPerformer = "Unknown artist"
            self.nothingFound = "Nothing found"
            self.noVideos = "No videos"
            self.noTracks = "No tracks"
            self.goToPost = "Go to post"
            self.share = "Share"
            self.cancel = "Cancel"
            self.more = "More"
            self.playing = "Playing"
            self.paused = "Paused"
        }
    }

    /// `count` with the Russian noun form for it ("1 просмотр", "2 просмотра", "5 просмотров") or the English one.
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

    /// `count` with its digits in groups of three, as the reference wrote view counts: «41 545» (a no-break space), and
    /// "41,545" in English.
    func groupedNumber(_ count: Int) -> String {
        let digits = String(max(0, count))
        let separator: Character = self.isRussian ? "\u{00A0}" : ","
        var result = ""
        for (index, digit) in digits.enumerated() {
            if index != 0 && (digits.count - index) % 3 == 0 {
                result.append(separator)
            }
            result.append(digit)
        }
        return result
    }

    /// A video's view count: «41 545 просмотров».
    func views(_ count: Int) -> String {
        return self.groupedNumber(count) + " " + self.plural(count, one: "просмотр", few: "просмотра", many: "просмотров", englishOne: "view", englishMany: "views")
    }

    /// The video list's end: «12 видеозаписей»; «Нет видеозаписей» for 0.
    func videosCount(_ count: Int) -> String {
        if count <= 0 {
            return self.noVideos
        }
        return "\(count) " + self.plural(count, one: "видеозапись", few: "видеозаписи", many: "видеозаписей", englishOne: "video", englishMany: "videos")
    }

    /// The music list's end: «12 аудиозаписей»; «Нет аудиозаписей» for 0.
    func tracksCount(_ count: Int) -> String {
        if count <= 0 {
            return self.noTracks
        }
        return "\(count) " + self.plural(count, one: "аудиозапись", few: "аудиозаписи", many: "аудиозаписей", englishOne: "track", englishMany: "tracks")
    }

    /// A duration: "0:47", "3:34", "1:02:03".
    func duration(_ seconds: Int) -> String {
        let seconds = max(0, seconds)
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let rest = seconds % 60
        let restString = rest < 10 ? "0\(rest)" : "\(rest)"
        if hours > 0 {
            let minutesString = minutes < 10 ? "0\(minutes)" : "\(minutes)"
            return "\(hours):\(minutesString):\(restString)"
        }
        return "\(minutes):\(restString)"
    }
}
