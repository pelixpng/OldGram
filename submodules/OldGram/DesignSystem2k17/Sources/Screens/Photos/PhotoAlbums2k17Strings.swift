import Foundation

// OldGram: the texts of the 2к17 «Фотографии» screens (PhotoAlbums2k17Screen, PhotoAlbum2k17Screen), in Russian and
// English, as the other 2к17 screens' strings are. The reference named the system albums after their owner: «Фото со
// страницы Алексея», «Фото на стене Алексея» (the first name in the genitive, on one's own page too), and without a
// name for a community («Фото со страницы», «Фото на стене»). Here the account's own albums say «моей» and a channel's
// say «канала»: a channel's title is not a name to decline.

/// Whose albums a «Фотографии» screen shows: the names in its albums' titles.
enum PhotoAlbumOwner2k17: Equatable {
    /// The account's own page.
    case me
    /// Another person, by their first name (nil or empty: the reference's titles without a name).
    case person(firstName: String?)
    case channel
}

/// The two albums of a «Фотографии» screen: the profile photos («Фото со страницы»), and the wall's photos (a person's
/// photo stories posted to the profile, a channel's posts' photos).
enum PhotoAlbum2k17Kind: Equatable {
    case avatars
    case wall
}

struct PhotoAlbums2k17Strings {
    let isRussian: Bool

    /// The list's bar: «Фотографии».
    let title: String
    /// What VoiceOver says for the back button.
    let back: String
    /// What VoiceOver says for a photo's tile.
    let photo: String
    /// The grid's end of an empty album, the list's with no album.
    let noPhotos: String
    let noAlbums: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        if isRussian {
            self.title = "Фотографии"
            self.back = "Назад"
            self.photo = "Фотография"
            self.noPhotos = "Нет фотографий"
            self.noAlbums = "Нет альбомов"
        } else {
            self.title = "Photos"
            self.back = "Back"
            self.photo = "Photo"
            self.noPhotos = "No photos"
            self.noAlbums = "No albums"
        }
    }

    /// `count` with the Russian noun form for it ("1 альбом", "2 альбома", "5 альбомов") or the English one.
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

    /// An album's count under its title and at the grid's end: «24 фотографии»; «Нет фотографий» for 0.
    func photosCount(_ count: Int) -> String {
        if count <= 0 {
            return self.noPhotos
        }
        return "\(count) " + self.plural(count, one: "фотография", few: "фотографии", many: "фотографий", englishOne: "photo", englishMany: "photos")
    }

    /// The list's end: «2 альбома»; «Нет альбомов» for 0.
    func albumsCount(_ count: Int) -> String {
        if count <= 0 {
            return self.noAlbums
        }
        return "\(count) " + self.plural(count, one: "альбом", few: "альбома", many: "альбомов", englishOne: "album", englishMany: "albums")
    }

    /// An album's title, in its row and on its grid's bar.
    func albumTitle(_ kind: PhotoAlbum2k17Kind, owner: PhotoAlbumOwner2k17) -> String {
        switch owner {
        case .me:
            switch kind {
            case .avatars:
                return self.isRussian ? "Фото с моей страницы" : "Photos from my page"
            case .wall:
                return self.isRussian ? "Фото на моей стене" : "Photos on my wall"
            }
        case .channel:
            switch kind {
            case .avatars:
                return self.isRussian ? "Фото со страницы канала" : "Photos from the channel's page"
            case .wall:
                return self.isRussian ? "Фото на стене канала" : "Photos on the channel's wall"
            }
        case let .person(firstName):
            let name = (firstName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty {
                // The reference's `photos_profile_no` / `photos_wall_no`.
                switch kind {
                case .avatars:
                    return self.isRussian ? "Фото со страницы" : "Profile photos"
                case .wall:
                    return self.isRussian ? "Фото на стене" : "Wall photos"
                }
            }
            if self.isRussian {
                let genitive = profileScreen2k17RussianGenitive(name)
                switch kind {
                case .avatars:
                    return "Фото со страницы " + genitive
                case .wall:
                    return "Фото на стене " + genitive
                }
            }
            switch kind {
            case .avatars:
                return "Photos from \(name)'s page"
            case .wall:
                return "Photos on \(name)'s wall"
            }
        }
    }
}
