import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import LocalizedPeerData
import TelegramStringFormatting
import StoryContainerScreen
import PeerAvatarGalleryUI
import PeerInfoStoryGridScreen
import UndoUI
import WebUI
import AttachmentUI
import OldGramDesignSystemCore

// OldGram: the 2к17 page of a person (the reference app's user page of March 2018), opened in place of Telegram's
// profile for the account's own page and for anyone else's (DesignSystem2k17Entry.makePeerProfile). More's blue bar
// (the back chevron, the first name, "•••"), then on the grey background a table of white blocks: the header block
// (ProfileHeader2k17View: avatar, name, status, the buttons, the counters, the photos and the actions), the wall's
// filter block (ProfileWallFilter2k17View), a card per post (ProfilePostCard2k17View) and the number of posts under the
// last one (ProfileWallEnd2k17View). Telegram has no wall: the posts are the stories the person posted to their profile,
// the pills their story albums (ProfileData2k17 reads all of it). What the page does not have opens Telegram's own
// screens: its profile (edit mode, the photo setup) through `openTelegramProfile`, the chat, the
// story viewer and camera, the photo gallery, the story archive, the gift and share sheets. The gifts are the
// reference's list (ProfileGiftsScreen2k17), the photos its «Фотографии» (PhotoAlbums2k17Screen), the groups in common
// the 2к17 «Общие группы» (CommonGroups2k17Screen). A bot's page is this page too: «бот» (or how many use it) under the
// name, «Сообщение» and, for a bot with a main mini app, «Открыть» (Telegram's mini app), no friendship, no gift; its
// description is on the details screen. Metrics and colours are Tokens2k17.Profile's, the texts
// ProfileScreen2k17Strings'.
final class ProfileScreen2k17: ViewController {
    private let context: AccountContext
    private let isMyProfile: Bool
    /// Telegram's own profile of a person, opened without asking the design system again.
    private let openTelegramProfileImpl: OldGramOpenTelegramProfile
    private let data: ProfileData2k17

    /// The person: as the page was opened for them, then as the data reads them.
    private var peer: EnginePeer
    private var state: ProfilePage2k17State
    /// The number of all the wall's posts ("Все записи"), kept while an album's are shown: the posts counter's.
    private var allPostsCount: Int?

    private var presentationData: PresentationData
    private var strings: ProfileScreen2k17Strings
    private var presentationDataDisposable: Disposable?
    private var stateDisposable: Disposable?
    /// Shows the status again every 30 s ("заходил(а) 5 минут назад" turns into a time, "сегодня" into "вчера").
    private var statusTimer: SwiftSignalKit.Timer?
    /// The story viewer's loading (the active stories', or a post's), until it is pushed.
    private let storyOpenDisposable = MetaDisposable()
    /// The post the viewer shows, hidden on the wall while it does.
    private let storyFocusDisposable = MetaDisposable()
    /// A post's link being made.
    private let linkDisposable = MetaDisposable()
    /// The viewer's content being read for a post: one post opens at a time.
    private var pendingStoryContent: PeerStoryListContentContextImpl?

    private var contentView: ProfileScreen2k17ContentView?

    init(context: AccountContext, peer: EnginePeer, isMyProfile: Bool, openTelegramProfile: @escaping OldGramOpenTelegramProfile) {
        self.context = context
        self.isMyProfile = isMyProfile
        self.openTelegramProfileImpl = openTelegramProfile
        let data = ProfileData2k17(context: context, peerId: peer.id, isMyProfile: isMyProfile)
        self.data = data
        let state = data.currentState
        self.state = state
        self.peer = state.peer ?? peer
        if state.wall.albumId == nil && !state.wall.isLoading {
            self.allPostsCount = state.wall.totalCount
        }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = ProfileScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        // A tap on the status bar.
        self.scrollToTop = { [weak self] in
            self?.contentView?.scrollToTop()
        }

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings || previous.nameDisplayOrder != presentationData.nameDisplayOrder || previous.dateTimeFormat != presentationData.dateTimeFormat {
                self.strings = ProfileScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
                if self.isNodeLoaded {
                    self.displayNode.backgroundColor = profileScreen2k17Colors(theme: presentationData.theme).background
                }
                self.contentView?.update(presentationData: presentationData, strings: self.strings)
                self.updateContent()
            }
        })

        self.stateDisposable = (data.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            self?.stateUpdated(state)
        })

        let statusTimer = SwiftSignalKit.Timer(timeout: 30.0, repeat: true, completion: { [weak self] in
            self?.updateContent()
        }, queue: Queue.mainQueue())
        self.statusTimer = statusTimer
        statusTimer.start()
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.stateDisposable?.dispose()
        self.statusTimer?.invalidate()
        self.storyOpenDisposable.dispose()
        self.storyFocusDisposable.dispose()
        self.linkDisposable.dispose()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = profileScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = ProfileScreen2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings)
        contentView.backPressed = { [weak self] in
            self?.dismiss()
        }
        contentView.morePressed = { [weak self] in
            self?.openMenu()
        }
        contentView.nearEnd = { [weak self] in
            self?.loadMoreWallIfNeeded()
        }
        contentView.postActionPressed = { [weak self] action, post in
            self?.postActionPressed(action, post: post)
        }

        let headerView = contentView.headerView
        headerView.avatarPressed = { [weak self] in
            self?.openAvatar()
        }
        headerView.infoPressed = { [weak self] in
            self?.openDetails()
        }
        headerView.buttonPressed = { [weak self] kind in
            self?.headerButtonPressed(kind)
        }
        headerView.counterPressed = { [weak self] kind in
            self?.counterPressed(kind)
        }
        headerView.photosHeaderPressed = { [weak self] in
            self?.openPhotoAlbums()
        }
        headerView.storiesPressed = { [weak self] in
            self?.openActiveStories()
        }
        headerView.photoPressed = { [weak self] photo in
            self?.openGallery(photo: photo)
        }
        headerView.actionPressed = { [weak self] kind in
            self?.actionPressed(kind)
        }

        let filterView = contentView.filterView
        filterView.archivePressed = { [weak self] in
            self?.openStoryArchive()
        }
        filterView.pillPressed = { [weak self] albumId in
            self?.data.selectAlbum(id: albumId)
        }

        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView
        contentView.update(content: self.makeContent(), title: self.peer.compactDisplayTitle)

        super.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout)
        }
    }

    // MARK: - The page's content

    private func stateUpdated(_ state: ProfilePage2k17State) {
        self.state = state
        if let peer = state.peer {
            self.peer = peer
        }
        if state.wall.albumId == nil && !state.wall.isLoading {
            self.allPostsCount = state.wall.totalCount
        }
        self.updateContent()
    }

    private func updateContent() {
        self.contentView?.update(content: self.makeContent(), title: self.peer.compactDisplayTitle)
    }

    /// The models of the page's blocks, from the data's state and the current texts.
    private func makeContent() -> ProfileScreen2k17Content {
        let state = self.state
        let peer = self.peer
        let strings = self.strings
        let presentationData = self.presentationData
        let isMyProfile = self.isMyProfile
        let now = Int32(Date().timeIntervalSince1970)
        let nowDate = Date(timeIntervalSince1970: TimeInterval(now))
        let dateFormatter = NotificationsDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, timeFormat: presentationData.dateTimeFormat.timeFormat)
        let name = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
        let bot = profileScreen2k17Bot(peer)

        // The reference drew its phone after the status of someone who was on the phone app. Everyone is, in Telegram:
        // the phone follows a status with a time ("online", "заходил(а) в 19:08"), not a vague one ("недавно"). A bot
        // has no presence: «бот», or how many use it, and no phone.
        var showsDevice = isMyProfile
        if !isMyProfile, bot == nil, let presence = state.presence {
            switch relativeUserPresenceStatus(presence, relativeTo: now) {
            case .online, .lastSeen:
                showsDevice = true
            case .offline, .recently, .lastWeek, .lastMonth:
                showsDevice = false
            }
        }
        let top = ProfileHeaderTop2k17Model(
            peer: peer,
            name: name,
            status: bot.map { strings.botStatus(subscriberCount: $0.subscriberCount) } ?? strings.status(presence: state.presence, isMyProfile: isMyProfile, dateFormatter: dateFormatter, now: now),
            showsDevice: showsDevice,
            details: strings.details(birthday: state.birthday, businessAddress: state.businessAddress, username: peer.addressName)
        )

        let buttons: [ProfileHeaderButton2k17]
        if isMyProfile {
            buttons = [ProfileHeaderButton2k17(kind: .edit, title: strings.edit, isPrimary: false)]
        } else if let bot {
            // A bot: its chat, and its main mini app if it has one; a bot is nobody's friend.
            var botButtons = [ProfileHeaderButton2k17(kind: .message, title: strings.message, isPrimary: true)]
            if let botInfo = bot.botInfo, botInfo.flags.contains(.hasWebApp) {
                botButtons.append(ProfileHeaderButton2k17(kind: .openApp, title: strings.openApp, isPrimary: false))
            }
            buttons = botButtons
        } else {
            buttons = [
                ProfileHeaderButton2k17(kind: .message, title: strings.message, isPrimary: true),
                ProfileHeaderButton2k17(kind: .friend, title: state.isContact ? strings.inFriends : strings.addToFriends, isPrimary: false)
            ]
        }

        // The counters known and above zero, in the reference's order. «фото» counts both albums of «Фотографии» it
        // opens: the profile photos (their whole number, else those read) and the photos posted to the wall, what is
        // known of them.
        let photosCount = photoAlbums2k17PhotoCount(avatars: state.photosTotalCount ?? (state.photos.isEmpty ? nil : state.photos.count), wall: state.wallPhotosCount)
        let giftsCount = state.giftsCount.map { Int($0) }
        let counterValues: [(ProfileCounter2k17Kind, Int?)]
        if isMyProfile {
            counterValues = [(.friends, state.contactsCount), (.photos, photosCount), (.posts, self.allPostsCount), (.gifts, giftsCount)]
        } else {
            counterValues = [(.commonGroups, state.commonGroupCount.map { Int($0) }), (.photos, photosCount), (.posts, self.allPostsCount), (.gifts, giftsCount)]
        }
        let counters = counterValues.compactMap { kind, count -> ProfileCounter2k17? in
            guard let count, count > 0 else {
                return nil
            }
            return ProfileCounter2k17(kind: kind, number: strings.counterNumber(count), caption: strings.counterCaption(kind, count: count))
        }

        // The strip's header counts the photos as the «фото» counter does (it opens the same «Фотографии»); with only the
        // stories it counts them.
        let photosTitle: String?
        if !state.photos.isEmpty {
            photosTitle = strings.photosTitle(count: photosCount ?? state.photos.count)
        } else if let stories = state.stories {
            photosTitle = strings.storiesTitle(count: stories.count)
        } else {
            photosTitle = nil
        }

        let actions: [ProfileAction2k17]
        if isMyProfile {
            // «ФОТО» is left out on the account's own page, as the user asked: «ЗАПИСЬ» alone.
            actions = [ProfileAction2k17(kind: .post, title: strings.actionPost)]
        } else if bot != nil {
            // No «ПОДАРОК» for a bot: Telegram's gift screen is for people.
            actions = []
        } else {
            actions = [ProfileAction2k17(kind: .gift, title: strings.actionGift)]
        }

        let header = ProfileHeader2k17Model(
            top: top,
            buttons: buttons,
            counters: counters,
            photosTitle: photosTitle,
            stories: state.stories,
            storiesTitle: state.stories.map { strings.storiesTitle(count: $0.count) },
            photos: state.photos,
            actions: actions
        )

        let pills = [ProfileWallPill2k17(albumId: nil, title: strings.allPosts)] + state.wall.albums.map { album in
            return ProfileWallPill2k17(albumId: album.id, title: album.title)
        }
        let filter = ProfileWallFilter2k17Model(archiveTitle: isMyProfile ? strings.storyArchive : nil, pills: pills, selectedAlbumId: state.wall.albumId)

        // A post is a photo or a video: other stories (a live stream, one this app cannot show) are left out. Each post
        // once, the table's rows being matched by it.
        var posts: [ProfilePostCard2k17Model] = []
        var postIds = Set<Int32>()
        for post in state.wall.posts {
            let item = post.item
            if postIds.contains(item.id) {
                continue
            }
            var videoDuration: String?
            switch item.media {
            case .image:
                break
            case let .file(file):
                guard file.isVideo else {
                    continue
                }
                videoDuration = file.duration.map { strings.duration($0) }
            default:
                continue
            }
            postIds.insert(item.id)
            // Telegram counts likes, shares and views of the account's own stories only.
            let views = isMyProfile ? item.views : nil
            let showsShare = isMyProfile ? !item.isForwardingDisabled : (item.isPublic && !item.isForwardingDisabled)
            posts.append(ProfilePostCard2k17Model(
                post: post,
                author: peer,
                authorName: name,
                date: dateFormatter.string(timestamp: item.timestamp, now: nowDate),
                text: item.text,
                isLiked: item.myReaction != nil,
                likeCount: views?.reactedCount,
                showsShare: showsShare,
                shareCount: views?.forwardCount,
                viewCount: views?.seenCount,
                videoDuration: videoDuration
            ))
        }

        // "3 записи" once the whole list is read; nothing while it is being read.
        let endText: String?
        if !state.wall.isLoading && !state.wall.canLoadMore {
            endText = strings.postsCount(state.wall.totalCount)
        } else {
            endText = nil
        }

        return ProfileScreen2k17Content(header: header, filter: filter, posts: posts, endText: endText)
    }

    private func loadMoreWallIfNeeded() {
        if self.state.wall.canLoadMore {
            self.data.loadMoreWall()
        }
    }

    // MARK: - The header

    private func headerButtonPressed(_ kind: ProfileHeaderButton2k17Kind) {
        switch kind {
        case .edit:
            // Telegram's "My Profile" in its edit mode, as Telegram's settings search opens it.
            self.openTelegramProfile(mode: .myProfile, source: self, onPushed: { controller in
                (controller as? PeerInfoScreen)?.activateEdit()
            })
        case .message:
            self.openChat()
        case .friend:
            self.friendPressed()
        case .openApp:
            self.openBotMainApp()
        }
    }

    private func counterPressed(_ kind: ProfileCounter2k17Kind) {
        switch kind {
        case .friends:
            // The account's contacts, as More's Friends row opens them.
            self.push(FriendsScreen2k17(context: self.context))
        case .commonGroups:
            // The 2к17 list of the groups in common, not Telegram's profile tab.
            self.push(CommonGroups2k17Screen(context: self.context, peer: self.peer))
        case .photos:
            self.openPhotoAlbums()
        case .posts:
            self.contentView?.scrollToWall()
        case .gifts:
            self.openGifts()
        }
    }

    private func actionPressed(_ kind: ProfileAction2k17Kind) {
        switch kind {
        case .post:
            self.openStoryCamera()
        case .photo:
            // Telegram's photo setup, on its "My Profile" (it opens its own picker).
            self.openTelegramProfile(mode: .myProfile, source: self, onPushed: { controller in
                (controller as? PeerInfoScreen)?.openAvatarSetup(completedWithUploadingImage: { _, _ in
                    return nil
                })
            })
        case .gift:
            self.openGiftOptions()
        }
    }

    /// Opens Telegram's own profile of the person in `mode`, pushed over this page; `onPushed` gets the pushed screen a
    /// turn of the main queue later, as Telegram's settings search starts the edit mode.
    private func openTelegramProfile(mode: PeerInfoControllerMode, source: ViewController?, onPushed: ((ViewController) -> Void)? = nil) {
        self.openTelegramProfileImpl(self.peer, mode, source, { [weak self] controller in
            guard let self else {
                return
            }
            self.push(controller)
            if let onPushed {
                Queue.mainQueue().justDispatch {
                    onPushed(controller)
                }
            }
        })
    }

    /// «N фотографий» and the «фото» counter: the reference's «Фотографии» (PhotoAlbums2k17Screen), the profile photos'
    /// album and the wall's, which reads further the page's list of all the posts. A photo of the strip still opens the
    /// gallery.
    private func openPhotoAlbums() {
        self.push(PhotoAlbums2k17Screen.person(context: self.context, peer: self.peer, isMyProfile: self.isMyProfile, data: self.data))
    }

    /// The gifts: the reference's list of them (ProfileGiftsScreen2k17), with «Отправить подарок» on another person's
    /// (not a bot's).
    private func openGifts() {
        let sendGift: (() -> Void)? = (self.isMyProfile || profileScreen2k17Bot(self.peer) != nil) ? nil : { [weak self] in
            self?.openGiftOptions()
        }
        self.push(ProfileGiftsScreen2k17(context: self.context, peer: self.peer, isMyProfile: self.isMyProfile, sendGift: sendGift))
    }

    /// The chat with the person; back from it comes back here.
    private func openChat() {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(self.peer), keepStack: .always))
    }

    /// «Открыть»: the bot's main mini app, as Telegram's profile opens it (its «Open App»): one of this bot's apps
    /// minimized at the bottom of the screen is brought back, otherwise the app opens over the page.
    private func openBotMainApp() {
        guard let bot = profileScreen2k17Bot(self.peer), let botInfo = bot.botInfo, botInfo.flags.contains(.hasWebApp) else {
            return
        }
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        if let navigationController = self.navigationController as? NavigationController, let minimizedContainer = navigationController.minimizedContainer {
            for controller in minimizedContainer.controllers {
                if let controller = controller as? AttachmentController, let mainController = controller.mainController as? WebAppController, mainController.botId == bot.id && mainController.source == .generic {
                    navigationController.maximizeViewController(controller, animated: true)
                    return
                }
            }
        }
        self.context.sharedContext.openWebApp(
            context: self.context,
            parentController: self,
            updatedPresentationData: nil,
            botPeer: .user(bot),
            chatPeer: nil,
            threadId: nil,
            buttonText: "",
            url: "",
            simple: true,
            source: .generic,
            skipTermsOfService: true,
            payload: nil,
            verifyAgeCompletion: nil
        )
    }

    /// "У Вас в друзьях": a contact is offered to be removed; "Добавить в друзья" adds the person to the contacts.
    private func friendPressed() {
        guard case let .user(user) = self.peer else {
            return
        }
        let strings = self.strings
        if self.state.isContact {
            self.presentConfirmation(text: strings.removeFromFriendsConfirmation, actionTitle: strings.removeFromFriends, action: { [weak self] in
                guard let self else {
                    return
                }
                let _ = self.context.engine.contacts.deleteContactPeerInteractively(peerId: user.id).startStandalone()
            })
        } else {
            if self.presentAccountFrozenInfoIfNeeded() {
                return
            }
            let _ = (self.context.engine.contacts.addContactInteractively(peerId: user.id, firstName: user.firstName ?? "", lastName: user.lastName ?? "", phoneNumber: user.phone ?? "", noteText: "", noteEntities: [], addToPrivacyExceptions: false)
            |> deliverOnMainQueue).startStandalone(error: { _ in
            }, completed: { [weak self] in
                guard let self else {
                    return
                }
                self.presentToast(.succeed(text: self.strings.addedToFriends, timeout: nil, customUndoText: nil))
            })
        }
    }

    /// The avatar: the photo gallery at the current photo, if the person has any.
    private func openAvatar() {
        if self.peer.largeProfileImage == nil && self.data.galleryEntries.isEmpty {
            return
        }
        self.openGallery(photo: self.state.photos.first)
    }

    /// Telegram's profile photo gallery at `photo` (the first for nil), over everything, on the entries the strip was
    /// made from; it reads the photos itself while those are not in yet.
    private func openGallery(photo: ProfilePhoto2k17?) {
        let entries = self.data.galleryEntries
        let centralEntryIndex: Int? = photo.flatMap { photo in
            return photo.index >= 0 && photo.index < entries.count ? photo.index : nil
        }
        let gallery = AvatarGalleryController(context: self.context, peer: self.peer, remoteEntries: entries.isEmpty ? nil : Promise<[AvatarGalleryEntry]>(entries), skipInitial: !entries.isEmpty, centralEntryIndex: centralEntryIndex, replaceRootController: { _, _ in
        })
        // No transition from the tile: the gallery fades in.
        self.present(gallery, in: .window(.root), with: AvatarGalleryControllerPresentationArguments(transitionArguments: { _ in
            return nil
        }))
    }

    /// The stories tile: Telegram's story viewer at the person's active stories, growing out of the tile and going back
    /// into it.
    private func openActiveStories() {
        guard self.state.stories != nil else {
            return
        }
        StoryContainerScreen.openPeerStoriesCustom(
            context: self.context,
            peerId: self.peer.id,
            isHidden: false,
            singlePeer: true,
            parentController: self,
            transitionIn: { [weak self] in
                guard let tileView = self?.contentView?.headerView.storiesTileView, tileView.window != nil else {
                    return nil
                }
                return StoryContainerScreen.TransitionIn(sourceView: tileView, sourceRect: tileView.bounds, sourceCornerRadius: 0.0, sourceIsAvatar: false)
            },
            transitionOut: { [weak self] _ in
                guard let tileView = self?.contentView?.headerView.storiesTileView, tileView.window != nil else {
                    return nil
                }
                return StoryContainerScreen.TransitionOut(destinationView: tileView, transitionView: nil, destinationRect: tileView.bounds, destinationCornerRadius: 0.0, destinationIsAvatar: false, completed: {})
            },
            setFocusedItem: { _ in
            },
            setProgress: { [weak self] signal in
                // The viewer is pushed once its first story has loaded: the signal does that, so it is started here.
                self?.storyOpenDisposable.set(signal.start())
            }
        )
    }

    /// The (i): the details screen.
    private func openDetails() {
        self.push(ProfileDetailsScreen2k17(context: self.context, data: self.data, openGifts: { [weak self] in
            self?.openGifts()
        }))
    }

    /// "ПОДАРОК": Telegram's gift screen for the person, as the Notifications tab opens it.
    private func openGiftOptions() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        let hasBirthday = self.state.birthday.map { hasBirthdayToday(birthday: $0) } ?? false
        let controller = self.context.sharedContext.makeGiftOptionsController(context: self.context, peerId: self.peer.id, premiumOptions: [], hasBirthday: hasBirthday, completion: nil)
        controller.navigationPresentation = .modal
        self.push(controller)
    }

    /// "ЗАПИСЬ": the story camera, as the News tab opens it (NewsScreen2k17.openCamera): a frozen account gets
    /// Telegram's explanation instead; at the story limit, without Premium where Telegram wants it, or during a call, a
    /// sheet says why it does not open.
    private func openStoryCamera() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        let newsStrings = NewsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        let limit = Int(self.context.userLimits.maxExpiringStoriesCount)
        // The account's own page: its active stories are the account's.
        if (self.state.stories?.count ?? 0) >= limit {
            self.presentNotice(newsStrings.storyLimit(limit), okTitle: newsStrings.ok)
            return
        }
        let _ = (self.context.engine.data.get(TelegramEngine.EngineData.Item.Configuration.App())
        |> deliverOnMainQueue).start(next: { [weak self] appConfiguration in
            guard let self else {
                return
            }
            switch StoriesConfiguration.with(appConfiguration: appConfiguration).posting {
            case .disabled:
                return
            case .premium:
                if !self.context.isPremium {
                    self.presentNotice(newsStrings.premiumOnly, okTitle: newsStrings.ok)
                    return
                }
            case .enabled:
                break
            }
            if let callManager = self.context.sharedContext.callManager, callManager.hasActiveCall || callManager.hasActiveGroupCall {
                self.presentNotice(newsStrings.duringCall, okTitle: newsStrings.ok)
                return
            }
            guard let rootController = self.navigationController as? TelegramRootControllerInterface else {
                return
            }
            let coordinator = rootController.openStoryCamera(mode: .photo, customTarget: nil, resumeLiveStream: false, transitionIn: nil, transitionedIn: {}, transitionOut: { _, _ in
                return nil
            })
            coordinator?.animateIn()
        })
    }

    // MARK: - The wall

    private func openStoryArchive() {
        self.push(PeerInfoStoryGridScreen(context: self.context, peerId: self.context.account.peerId, scope: .archive))
    }

    private func postActionPressed(_ action: ProfilePostAction2k17, post: ProfilePost2k17) {
        switch action {
        case .author:
            self.contentView?.scrollToTop()
        case .more:
            self.openPostMenu(post)
        case .media:
            self.openPost(post)
        case .like:
            self.data.toggleLike(post: post)
        case .share:
            self.sharePost(post)
        }
    }

    /// Telegram's story viewer at `post`, paging through the wall's list (all the posts, or the album's) and growing out
    /// of the post's picture; the wall scrolls under it to the post it shows, whose picture is hidden meanwhile.
    private func openPost(_ post: ProfilePost2k17) {
        if self.pendingStoryContent != nil {
            return
        }
        let content = PeerStoryListContentContextImpl(context: self.context, listContext: self.data.wallListContext, initialId: EngineStoryId(peerId: self.peer.id, id: post.item.id), splitIndexIntoDays: true)
        self.pendingStoryContent = content
        self.storyOpenDisposable.set((content.state
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] _ in
            guard let self, self.pendingStoryContent === content else {
                return
            }
            self.pendingStoryContent = nil

            var transitionIn: StoryContainerScreen.TransitionIn?
            if let mediaView = self.contentView?.postMediaView(storyId: post.item.id, scrollIntoView: false), mediaView.window != nil {
                transitionIn = StoryContainerScreen.TransitionIn(sourceView: mediaView, sourceRect: mediaView.bounds, sourceCornerRadius: 0.0, sourceIsAvatar: false)
            }
            let storyContainerScreen = StoryContainerScreen(context: self.context, content: content, transitionIn: transitionIn, transitionOut: { [weak self] _, itemId in
                guard let storyId = itemId.base as? Int32, let mediaView = self?.contentView?.postMediaView(storyId: storyId, scrollIntoView: true), mediaView.window != nil else {
                    return nil
                }
                return StoryContainerScreen.TransitionOut(destinationView: mediaView, transitionView: nil, destinationRect: mediaView.bounds, destinationCornerRadius: 0.0, destinationIsAvatar: false, completed: {})
            })
            self.storyFocusDisposable.set((storyContainerScreen.focusedItem
            |> deliverOnMainQueue).start(next: { [weak self] storyId in
                self?.storyFocused(storyId?.id)
            }))
            self.push(storyContainerScreen)
        }))
    }

    /// The viewer shows the post `storyId` (nil once it is closed): its picture is hidden on the wall, which is scrolled
    /// to it; near the end of the posts read, the next page is read, so that the viewer can go on.
    private func storyFocused(_ storyId: Int32?) {
        self.contentView?.update(hiddenStoryId: storyId)
        guard let storyId else {
            return
        }
        let _ = self.contentView?.postMediaView(storyId: storyId, scrollIntoView: true)
        let posts = self.state.wall.posts
        if let index = posts.firstIndex(where: { $0.item.id == storyId }), index >= posts.count - 3 {
            self.loadMoreWallIfNeeded()
        }
    }

    /// Telegram's share sheet with the story, as the story viewer's share opens it.
    private func sharePost(_ post: ProfilePost2k17) {
        let story = TelegramMediaStory(storyId: EngineStoryId(peerId: self.peer.id, id: post.item.id), isMention: false)
        let shareController = self.context.sharedContext.makeShareScreen(context: self.context, params: ShareControllerParams(
            subject: .media(AnyMediaReference.standalone(media: story), nil),
            externalShare: false
        ))
        self.present(shareController, in: .window(.root))
    }

    /// A post's "•••": its link (a public story's), and on the account's own page its removal from the profile.
    private func openPostMenu(_ post: ProfilePost2k17) {
        let strings = self.strings
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        var items: [ActionSheetItem] = []
        if post.item.isPublic {
            items.append(ActionSheetButtonItem(title: strings.copyLink, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.copyLink(post)
            }))
        }
        if self.isMyProfile {
            items.append(ActionSheetButtonItem(title: strings.removeFromProfile, color: .destructive, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                guard let self else {
                    return
                }
                self.presentConfirmation(text: self.strings.removeFromProfileConfirmation, actionTitle: self.strings.removeFromProfile, action: { [weak self] in
                    self?.data.removeFromProfile(post: post)
                })
            }))
        }
        if items.isEmpty {
            return
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// The story's link, copied, with a toast.
    private func copyLink(_ post: ProfilePost2k17) {
        self.linkDisposable.set((self.context.engine.messages.exportStoryLink(peerId: self.peer.id, id: post.item.id)
        |> deliverOnMainQueue).startStrict(next: { [weak self] link in
            guard let self, let link else {
                return
            }
            UIPasteboard.general.string = link
            self.presentToast(.linkCopied(title: nil, text: self.strings.linkCopied))
        }))
    }

    // MARK: - The bar's menu

    /// "•••": another person's calls, notifications, block and Telegram's profile; the account's own QR code, story
    /// archive and Telegram's profile.
    private func openMenu() {
        let strings = self.strings
        let state = self.state
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        var items: [ActionSheetItem] = []
        if self.isMyProfile {
            items.append(ActionSheetButtonItem(title: strings.qrCode, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.openQrCode()
            }))
            items.append(ActionSheetButtonItem(title: strings.storyArchive, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.openStoryArchive()
            }))
            items.append(ActionSheetButtonItem(title: strings.telegramProfile, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.openTelegramProfile(mode: .myProfile, source: self)
            }))
        } else {
            if state.voiceCallsAvailable {
                items.append(ActionSheetButtonItem(title: strings.call, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.requestCall(isVideo: false)
                }))
            }
            if state.videoCallsAvailable {
                items.append(ActionSheetButtonItem(title: strings.videoCall, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.requestCall(isVideo: true)
                }))
            }
            let isMuted = state.isMuted
            items.append(ActionSheetButtonItem(title: isMuted ? strings.unmute : strings.mute, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.setMuted(!isMuted)
            }))
            if state.isBlocked == true {
                items.append(ActionSheetButtonItem(title: strings.unblock, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.setBlocked(false)
                }))
            } else {
                let blockConfirmation = profileScreen2k17Bot(self.peer) != nil ? strings.blockBotConfirmation : strings.blockConfirmation
                items.append(ActionSheetButtonItem(title: strings.block, color: .destructive, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    guard let self else {
                        return
                    }
                    self.presentConfirmation(text: blockConfirmation, actionTitle: self.strings.block, action: { [weak self] in
                        self?.setBlocked(true)
                    })
                }))
            }
            items.append(ActionSheetButtonItem(title: strings.telegramProfile, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.openTelegramProfile(mode: .generic, source: self)
            }))
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// A voice or video call, as Telegram's profile starts one (a frozen account gets Telegram's explanation instead).
    private func requestCall(isVideo: Bool) {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        self.context.requestCall(peerId: self.peer.id, isVideo: isVideo, completion: {})
    }

    /// The person's chat muted for good, or unmuted, as Telegram's profile does it.
    private func setMuted(_ isMuted: Bool) {
        let _ = self.context.engine.peers.updatePeerMuteSetting(peerId: self.peer.id, threadId: nil, muteInterval: isMuted ? Int32.max : 0).startStandalone()
    }

    private func setBlocked(_ isBlocked: Bool) {
        let _ = self.context.engine.privacy.requestUpdatePeerIsBlocked(peerId: self.peer.id, isBlocked: isBlocked).startStandalone()
    }

    /// The account's QR code. Telegram makes it a temporary link when nobody can find the account by its phone number
    /// and it has no username; the phone's privacy is not read here, so without a username the link is a temporary one,
    /// which works whatever that privacy is.
    private func openQrCode() {
        let temporary = (self.peer.addressName ?? "").isEmpty
        self.push(self.context.sharedContext.makeChatQrCodeScreen(context: self.context, peer: self.peer, threadId: nil, temporary: temporary))
    }

    // MARK: - Sheets and toasts

    /// A frozen account can do none of what it asks: Telegram's screen about the freeze instead, as Telegram's profile
    /// shows it. True if it was shown.
    private func presentAccountFrozenInfoIfNeeded() -> Bool {
        if self.context.isFrozen {
            self.push(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            return true
        }
        return false
    }

    /// The sheet's last group: Cancel.
    private func cancelGroup(actionSheet: ActionSheetController) -> ActionSheetItemGroup {
        return ActionSheetItemGroup(items: [
            ActionSheetButtonItem(title: self.strings.cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                actionSheet?.dismissAnimated()
            })
        ])
    }

    /// A sheet asking before a destructive action: `text`, then `actionTitle` in red, then Cancel.
    private func presentConfirmation(text: String, actionTitle: String, action: @escaping () -> Void) {
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetTextItem(title: text, parseMarkdown: false),
                ActionSheetButtonItem(title: actionTitle, color: .destructive, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    action()
                })
            ]),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// Why the story camera does not open, on a sheet with OK.
    private func presentNotice(_ text: String, okTitle: String) {
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetTextItem(title: text, parseMarkdown: false)
            ]),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: okTitle, color: .accent, font: .bold, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                })
            ])
        ])
        self.present(actionSheet, in: .window(.root))
    }

    private func presentToast(_ content: UndoOverlayContent) {
        self.present(UndoOverlayController(presentationData: self.presentationData, content: content, elevatedLayout: false, animateInAsReplacement: false, action: { _ in
            return false
        }), in: .current)
    }
}

/// What the page shows under its bar, made by the controller from the data's state.
private struct ProfileScreen2k17Content {
    let header: ProfileHeader2k17Model
    let filter: ProfileWallFilter2k17Model
    let posts: [ProfilePostCard2k17Model]
    /// The line under the last post; nil while the wall is being read.
    let endText: String?
}

/// What was pressed on a post's card.
private enum ProfilePostAction2k17 {
    case author
    case more
    case media
    case like
    case share
}

/// Two post models show the same card: the table keeps a card whose model did not change as it is (its picture, its
/// height) rather than showing it again.
private func profileScreen2k17SamePost(_ lhs: ProfilePostCard2k17Model, _ rhs: ProfilePostCard2k17Model) -> Bool {
    if lhs.post.item != rhs.post.item || lhs.post.peerReference != rhs.post.peerReference {
        return false
    }
    if lhs.author != rhs.author || lhs.authorName != rhs.authorName || lhs.date != rhs.date || lhs.text != rhs.text {
        return false
    }
    if lhs.isLiked != rhs.isLiked || lhs.likeCount != rhs.likeCount || lhs.showsShare != rhs.showsShare || lhs.shareCount != rhs.shareCount {
        return false
    }
    if lhs.viewCount != rhs.viewCount || lhs.videoDuration != rhs.videoDuration {
        return false
    }
    return true
}

/// The page under the controller: the bar, and below it a plain table of the blocks on the page's grey. A row is a block
/// with the grey gap above it (Tokens2k17.Profile.headerBlockGap above the filter block, blockGap above each post), its
/// height the block's own static `height`. The header and the filter blocks are one view each, kept here and moved into
/// whichever cell shows them, so that their state (the counters' and the strip's scroll positions, the loaded photos)
/// survives the table's reloads; the posts' cards and the end line are the cells' own, reused as the table scrolls. When
/// the content changes the rows still shown keep their cells: a card whose post did not change is left as it is.
private final class ProfileScreen2k17ContentView: UIView, UITableViewDataSource, UITableViewDelegate {
    /// A row, by what it shows: the rows are matched by it when the content changes.
    private enum ItemId: Hashable {
        case header
        case filter
        case post(Int32)
        case end
    }

    private enum ItemKind {
        case header
        case filter
        case post(ProfilePostCard2k17Model)
        case end(String)
    }

    private struct Item {
        let id: ItemId
        let kind: ItemKind
        /// The grey above the block.
        let topGap: CGFloat
        let blockHeight: CGFloat

        var height: CGFloat {
            return self.topGap + self.blockHeight
        }
    }

    /// What the rows' heights depend on besides their models.
    private struct LayoutParams: Equatable {
        let width: CGFloat
        let leftInset: CGFloat
        let rightInset: CGFloat
    }

    private static let headerReuseIdentifier = "ProfileHeader2k17Cell"
    private static let filterReuseIdentifier = "ProfileWallFilter2k17Cell"

    private let context: AccountContext
    private var presentationData: PresentationData
    private var colors: Tokens2k17.Profile.Colors
    private var strings: ProfileScreen2k17Strings
    private var content: ProfileScreen2k17Content?
    private var title: String = ""
    private var items: [Item] = []
    /// The rows' heights added up: the content's height, known as soon as the rows are (the table's contentSize follows
    /// only at its next layout).
    private var rowsHeight: CGFloat = 0.0
    private var layoutParams: LayoutParams?
    private var currentLayout: ContainerViewLayout?
    /// The post the story viewer shows, whose picture is hidden.
    private var hiddenStoryId: Int32?
    /// `nearEnd` is to be called on the next turn of the main queue.
    private var isNearEndScheduled = false

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let moreButton: MoreScreen2k17BarButton
    private let tableView: ProfileScreen2k17TableView
    /// The header block and the wall's filter block; the controller wires their callbacks.
    let headerView: ProfileHeader2k17View
    let filterView: ProfileWallFilter2k17View

    var backPressed: (() -> Void)?
    var morePressed: (() -> Void)?
    var postActionPressed: ((ProfilePostAction2k17, ProfilePost2k17) -> Void)?
    /// The table was scrolled (or filled) to within a screen of its end.
    var nearEnd: (() -> Void)?

    init(context: AccountContext, presentationData: PresentationData, strings: ProfileScreen2k17Strings) {
        self.context = context
        self.presentationData = presentationData
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.strings = strings

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()
        self.moreButton = MoreScreen2k17BarButton()

        self.tableView = ProfileScreen2k17TableView(frame: CGRect(), style: .plain)
        // The blocks draw their own hairlines; the gaps between them are the cells' grey.
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        // The blocks keep within the layout's safe insets themselves; the table must not inset them again.
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        // Every row's height is known from its model: the table asks for them all, and its offsets are exact.
        self.tableView.estimatedRowHeight = 0.0
        self.tableView.estimatedSectionHeaderHeight = 0.0
        self.tableView.estimatedSectionFooterHeight = 0.0
        // The blocks' own buttons take the taps; a row is never selected.
        self.tableView.allowsSelection = false
        self.tableView.alwaysBounceVertical = true
        self.tableView.showsHorizontalScrollIndicator = false
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.tableView.scrollsToTop = false
        self.tableView.register(ProfileBlock2k17Cell.self, forCellReuseIdentifier: ProfileScreen2k17ContentView.headerReuseIdentifier)
        self.tableView.register(ProfileBlock2k17Cell.self, forCellReuseIdentifier: ProfileScreen2k17ContentView.filterReuseIdentifier)
        self.tableView.register(ProfilePostCard2k17Cell.self, forCellReuseIdentifier: ProfilePostCard2k17Cell.reuseIdentifier)
        self.tableView.register(ProfileWallEnd2k17Cell.self, forCellReuseIdentifier: ProfileWallEnd2k17Cell.reuseIdentifier)

        self.headerView = ProfileHeader2k17View(context: context)
        self.filterView = ProfileWallFilter2k17View()

        super.init(frame: CGRect())

        self.backButton.pressed = { [weak self] in
            self?.backPressed?()
        }
        self.moreButton.pressed = { [weak self] in
            self?.morePressed?()
        }

        self.tableView.dataSource = self
        self.tableView.delegate = self

        self.addSubview(self.tableView)
        self.addSubview(self.barView)
        // VoiceOver reads the back button first, then the title, then "•••", as on the navigation bars.
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleLabel)
        self.barView.addSubview(self.moreButton)

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Updates

    func update(presentationData: PresentationData, strings: ProfileScreen2k17Strings) {
        self.presentationData = presentationData
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.strings = strings
        self.updateColors()
        // Every block in the new colours and texts; the heights do not depend on them.
        self.applyContent(reuseHeights: true, reload: true)
    }

    func update(content: ProfileScreen2k17Content, title: String) {
        self.content = content
        if self.title != title {
            self.title = title
            self.titleLabel.text = title
            if let currentLayout = self.currentLayout {
                self.layoutBar(layout: currentLayout)
            }
        }
        self.applyContent(reuseHeights: true, reload: false)
    }

    /// Hides the picture of the post `storyId` (the story viewer shows it), and shows the others'.
    func update(hiddenStoryId: Int32?) {
        if self.hiddenStoryId == hiddenStoryId {
            return
        }
        self.hiddenStoryId = hiddenStoryId
        for cell in self.tableView.visibleCells {
            if let cell = cell as? ProfilePostCard2k17Cell {
                cell.setMediaHidden(cell.postId != nil && cell.postId == hiddenStoryId)
            }
        }
    }

    func update(layout: ContainerViewLayout) {
        self.currentLayout = layout

        let size = layout.size
        self.layoutBar(layout: layout)

        // The table, below the bar, its end clear of the home indicator.
        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        self.tableView.frame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.tableView.contentInset != contentInset {
            self.tableView.contentInset = contentInset
        }
        self.tableView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: layout.safeInsets.right)

        let params = LayoutParams(width: size.width, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right)
        if self.layoutParams != params {
            self.layoutParams = params
            // The posts' heights follow the width: all of them again.
            self.applyContent(reuseHeights: false, reload: true)
        } else {
            self.checkNearEnd()
        }
    }

    /// The bar, the status bar's area above it in the bar's colour: More's, with "•••" where More has its gear.
    private func layoutBar(layout: ContainerViewLayout) {
        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)

        // The back chevron, its tap target centred on it, where the settings have it (SettingsList2k17View).
        let backSize = Tokens2k17.More.backSize
        let backCenterX = leftInset + Tokens2k17.More.backLeft + backSize.width / 2.0
        let backCenterY = statusBarHeight + Tokens2k17.More.backCenterY
        let backTapSize = Tokens2k17.More.backTapSize
        let backFrame = CGRect(x: moreScreen2k17Round(backCenterX - backTapSize / 2.0), y: moreScreen2k17Round(backCenterY - backTapSize / 2.0), width: backTapSize, height: backTapSize)
        self.backButton.frame = backFrame

        // "•••", clear of a status island beside the bar (iPhone Duo) as the navigation bar's buttons are.
        let moreCenterX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - Tokens2k17.Profile.Bar.moreCenterRightInset
        let moreCenterY = statusBarHeight + Tokens2k17.Profile.Bar.moreCenterY
        let moreTapSize = Tokens2k17.Profile.Bar.moreTapSize
        let moreFrame = CGRect(x: moreScreen2k17Round(moreCenterX - moreTapSize / 2.0), y: moreScreen2k17Round(moreCenterY - moreTapSize / 2.0), width: moreTapSize, height: moreTapSize)
        self.moreButton.frame = moreFrame

        // The title, centred on the screen between the two buttons, as far from either edge as the other's.
        let titleMinX = max(backFrame.maxX, leftInset + (size.width - rightInset - moreFrame.minX))
        let titleMaxX = min(moreFrame.minX, size.width - rightInset - (backFrame.maxX - leftInset))
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: barHeight)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)
    }

    /// Colours, texts and glyphs for the current presentation data.
    private func updateColors() {
        let colors = self.colors
        self.backgroundColor = colors.background
        self.barView.backgroundColor = colors.more.barBackground
        self.titleLabel.textColor = colors.more.barForeground
        self.titleLabel.text = self.title
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.more.barForeground), accessibilityLabel: self.strings.back)
        self.moreButton.update(image: ProfileIcon2k17.more.image(color: colors.more.barForeground), accessibilityLabel: self.strings.more)
        // The table's own background, the page's grey: a drag that starts below the last row scrolls it too, since a
        // layer that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.tableView.backgroundColor = colors.background
        self.tableView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
    }

    // MARK: The rows

    /// Shows the content as rows. The header and filter views follow at once, on screen or not. `reuseHeights`: a post
    /// whose model did not change keeps its height (false when the width changed); `reload`: every row is shown again
    /// (the colours or the width changed).
    private func applyContent(reuseHeights: Bool, reload: Bool) {
        guard let content = self.content, let params = self.layoutParams else {
            return
        }
        let presentationData = self.presentationData

        // Their frame first (in whichever cell shows them, at the top of the row under its gap), then their content.
        let headerHeight = ProfileHeader2k17View.height(model: content.header)
        self.headerView.frame = CGRect(x: 0.0, y: 0.0, width: params.width, height: headerHeight)
        self.headerView.update(model: content.header, presentationData: presentationData, leftInset: params.leftInset, rightInset: params.rightInset)
        let filterHeight = ProfileWallFilter2k17View.height(model: content.filter)
        let filterGap = Tokens2k17.Profile.headerBlockGap
        self.filterView.frame = CGRect(x: 0.0, y: filterGap, width: params.width, height: filterHeight)
        self.filterView.update(model: content.filter, colors: self.colors, strings: self.strings, leftInset: params.leftInset, rightInset: params.rightInset)

        var previousPosts: [Int32: (model: ProfilePostCard2k17Model, height: CGFloat)] = [:]
        if reuseHeights {
            for item in self.items {
                if case let .post(model) = item.kind {
                    previousPosts[model.post.item.id] = (model, item.blockHeight)
                }
            }
        }

        var items: [Item] = []
        items.append(Item(id: .header, kind: .header, topGap: 0.0, blockHeight: headerHeight))
        items.append(Item(id: .filter, kind: .filter, topGap: filterGap, blockHeight: filterHeight))
        for model in content.posts {
            let id = model.post.item.id
            let height: CGFloat
            if let previous = previousPosts[id], profileScreen2k17SamePost(previous.model, model) {
                height = previous.height
            } else {
                height = ProfilePostCard2k17View.height(model: model, width: params.width, leftInset: params.leftInset, rightInset: params.rightInset)
            }
            items.append(Item(id: .post(id), kind: .post(model), topGap: Tokens2k17.Profile.blockGap, blockHeight: height))
        }
        if let endText = content.endText {
            items.append(Item(id: .end, kind: .end(endText), topGap: 0.0, blockHeight: ProfileWallEnd2k17View.height))
        }

        self.apply(items: items, reload: reload)
    }

    /// Puts `newItems` in the table: the rows still shown keep their cells (updated in place, their heights again if any
    /// changed), the others are inserted and deleted without animation; everything is reloaded when the rows were
    /// reordered, or when `reload`.
    private func apply(items newItems: [Item], reload: Bool) {
        let oldItems = self.items
        self.items = newItems
        self.rowsHeight = newItems.reduce(0.0, { $0 + $1.height })

        let oldIds = oldItems.map { $0.id }
        let newIds = newItems.map { $0.id }
        if reload || oldItems.isEmpty {
            self.tableView.reloadData()
        } else if oldIds == newIds {
            var heightsChanged = false
            for (oldItem, newItem) in zip(oldItems, newItems) {
                if oldItem.height != newItem.height {
                    heightsChanged = true
                    break
                }
            }
            if heightsChanged {
                // An empty batch: the table asks for the heights again and moves the rows to them.
                UIView.performWithoutAnimation {
                    self.tableView.performBatchUpdates(nil, completion: nil)
                }
            }
            self.reconfigureVisibleCells()
        } else if let changes = ProfileScreen2k17ContentView.rowChanges(from: oldIds, to: newIds) {
            UIView.performWithoutAnimation {
                self.tableView.performBatchUpdates({
                    self.tableView.deleteRows(at: changes.deleted, with: .none)
                    self.tableView.insertRows(at: changes.inserted, with: .none)
                }, completion: nil)
            }
            self.reconfigureVisibleCells()
        } else {
            self.tableView.reloadData()
        }

        self.clampContentOffset()
        self.checkNearEnd()
    }

    /// The rows deleted from `oldIds` and inserted into `newIds`, if the rows in both keep their order; nil otherwise.
    private static func rowChanges(from oldIds: [ItemId], to newIds: [ItemId]) -> (deleted: [IndexPath], inserted: [IndexPath])? {
        let oldSet = Set(oldIds)
        let newSet = Set(newIds)
        if oldSet.count != oldIds.count || newSet.count != newIds.count {
            return nil
        }
        let keptOld = oldIds.filter { newSet.contains($0) }
        let keptNew = newIds.filter { oldSet.contains($0) }
        if keptOld != keptNew {
            return nil
        }
        var deleted: [IndexPath] = []
        for (index, id) in oldIds.enumerated() where !newSet.contains(id) {
            deleted.append(IndexPath(row: index, section: 0))
        }
        var inserted: [IndexPath] = []
        for (index, id) in newIds.enumerated() where !oldSet.contains(id) {
            inserted.append(IndexPath(row: index, section: 0))
        }
        return (deleted, inserted)
    }

    private func reconfigureVisibleCells() {
        for indexPath in self.tableView.indexPathsForVisibleRows ?? [] {
            guard indexPath.row < self.items.count, let cell = self.tableView.cellForRow(at: indexPath) else {
                continue
            }
            self.configure(cell: cell, item: self.items[indexPath.row])
        }
    }

    /// A table keeps its offset when its content gets shorter (another album's fewer posts): it is put back at its end
    /// then, unless a finger or a fling is moving it.
    private func clampContentOffset() {
        if self.tableView.isTracking || self.tableView.isDecelerating {
            return
        }
        let insets = self.tableView.adjustedContentInset
        let maxOffsetY = max(-insets.top, self.rowsHeight + insets.bottom - self.tableView.bounds.height)
        if self.tableView.contentOffset.y > maxOffsetY {
            self.tableView.contentOffset = CGPoint(x: self.tableView.contentOffset.x, y: maxOffsetY)
        }
    }

    /// Asks for more posts when the end of the rows is less than a screen below the screen's bottom. Measured with the
    /// rows' own heights, not the table's contentSize, which follows them only at the table's next layout.
    private func checkNearEnd() {
        let height = self.tableView.bounds.height
        guard !self.items.isEmpty, height > 0.0 else {
            return
        }
        let distanceToEnd = self.rowsHeight - (self.tableView.contentOffset.y + height)
        if distanceToEnd < height && !self.isNearEndScheduled {
            // On the next turn of the main queue: the table may be in the middle of its updates (a batch scrolls it),
            // and the posts asked for may come back at once, with new rows.
            self.isNearEndScheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    return
                }
                self.isNearEndScheduled = false
                self.nearEnd?()
            }
        }
    }

    private func configure(cell: UITableViewCell, item: Item) {
        guard let params = self.layoutParams else {
            return
        }
        let background = self.colors.background
        let blockFrame = CGRect(x: 0.0, y: item.topGap, width: params.width, height: item.blockHeight)
        switch item.kind {
        case .header:
            if let cell = cell as? ProfileBlock2k17Cell {
                self.headerView.frame = blockFrame
                cell.host(self.headerView, topGap: item.topGap, background: background)
            }
        case .filter:
            if let cell = cell as? ProfileBlock2k17Cell {
                self.filterView.frame = blockFrame
                cell.host(self.filterView, topGap: item.topGap, background: background)
            }
        case let .post(model):
            if let cell = cell as? ProfilePostCard2k17Cell {
                let post = model.post
                cell.actionPressed = { [weak self] action in
                    self?.postActionPressed?(action, post)
                }
                cell.update(context: self.context, model: model, presentationData: self.presentationData, strings: self.strings, background: background, blockFrame: blockFrame, leftInset: params.leftInset, rightInset: params.rightInset, isMediaHidden: self.hiddenStoryId == post.item.id)
            }
        case let .end(text):
            if let cell = cell as? ProfileWallEnd2k17Cell {
                cell.update(text: text, colors: self.colors, frame: CGRect(x: 0.0, y: 0.0, width: params.width, height: item.height))
            }
        }
    }

    // MARK: Scrolling

    func scrollToTop() {
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top), animated: true)
    }

    /// The posts counter: the wall, its filter block at the top (or as near it as the content's end allows).
    func scrollToWall() {
        var offset: CGFloat = 0.0
        for item in self.items {
            if item.id == .filter {
                offset += item.topGap
                break
            }
            offset += item.height
        }
        let insets = self.tableView.adjustedContentInset
        let maxOffsetY = max(-insets.top, self.rowsHeight + insets.bottom - self.tableView.bounds.height)
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: min(offset, maxOffsetY)), animated: true)
    }

    /// The picture of the post `storyId`'s card, if the post's row is on screen (scrolled onto it first if
    /// `scrollIntoView`): the story viewer's transition source and destination.
    func postMediaView(storyId: Int32, scrollIntoView: Bool) -> UIView? {
        guard let index = self.items.firstIndex(where: { $0.id == .post(storyId) }) else {
            return nil
        }
        let indexPath = IndexPath(row: index, section: 0)
        if scrollIntoView && !(self.tableView.indexPathsForVisibleRows ?? []).contains(indexPath) {
            self.tableView.scrollToRow(at: indexPath, at: .none, animated: false)
            self.tableView.layoutIfNeeded()
        }
        guard let cell = self.tableView.cellForRow(at: indexPath) as? ProfilePostCard2k17Cell, cell.postId == storyId else {
            return nil
        }
        return cell.cardView?.mediaView
    }

    // MARK: UITableViewDataSource

    func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard indexPath.row < self.items.count else {
            return tableView.dequeueReusableCell(withIdentifier: ProfileWallEnd2k17Cell.reuseIdentifier, for: indexPath)
        }
        let item = self.items[indexPath.row]
        let reuseIdentifier: String
        switch item.kind {
        case .header:
            reuseIdentifier = ProfileScreen2k17ContentView.headerReuseIdentifier
        case .filter:
            reuseIdentifier = ProfileScreen2k17ContentView.filterReuseIdentifier
        case .post:
            reuseIdentifier = ProfilePostCard2k17Cell.reuseIdentifier
        case .end:
            reuseIdentifier = ProfileWallEnd2k17Cell.reuseIdentifier
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: reuseIdentifier, for: indexPath)
        self.configure(cell: cell, item: item)
        return cell
    }

    // MARK: UITableViewDelegate

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard indexPath.row < self.items.count else {
            return 0.0
        }
        return self.items[indexPath.row].height
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.checkNearEnd()
    }
}

/// The page's table. A drag that starts on a button (a block's, a card's) scrolls the table too: the button's touch is
/// cancelled, whereas a plain UITableView leaves controls their touches.
private final class ProfileScreen2k17TableView: UITableView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }
}

/// A row showing the header block or the filter block, which the content view keeps and moves into the cell that shows
/// it: the grey gap above, the block under it.
private final class ProfileBlock2k17Cell: UITableViewCell {
    /// The block this cell shows, while it is in it (another cell may have taken it since).
    private weak var hostedView: UIView?
    private var topGap: CGFloat = 0.0

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Shows `view` under `topGap` of `background`; its frame is set already by the content view.
    func host(_ view: UIView, topGap: CGFloat, background: UIColor) {
        self.hostedView = view
        self.topGap = topGap
        // The grey of the gap is drawn: a layer that renders nothing gets no real touches.
        self.backgroundColor = background
        self.contentView.backgroundColor = background
        if view.superview !== self.contentView {
            self.contentView.addSubview(view)
        }
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let hostedView = self.hostedView, hostedView.superview === self.contentView else {
            return
        }
        let bounds = self.contentView.bounds
        hostedView.frame = CGRect(x: 0.0, y: self.topGap, width: bounds.width, height: max(0.0, bounds.height - self.topGap))
    }
}

/// A post's row: the grey gap above, the card under it.
private final class ProfilePostCard2k17Cell: UITableViewCell {
    static let reuseIdentifier = "ProfilePostCard2k17Cell"

    /// Made with the first post the cell shows (it needs the account's context).
    private(set) var cardView: ProfilePostCard2k17View?
    /// The post shown; nil once the cell is reused.
    private(set) var postId: Int32?
    private var topGap: CGFloat = 0.0
    /// What the card was last updated with: the same again leaves it as it is.
    private var shownModel: ProfilePostCard2k17Model?
    private var shownTheme: PresentationTheme?
    private var shownStrings: PresentationStrings?
    private var shownFrame = CGRect()
    private var shownInsets: (left: CGFloat, right: CGFloat) = (0.0, 0.0)

    /// A press on the card; the content view sets it with each post the cell shows.
    var actionPressed: ((ProfilePostAction2k17) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        self.cardView?.prepareForReuse()
        self.postId = nil
        self.shownModel = nil
    }

    func update(context: AccountContext, model: ProfilePostCard2k17Model, presentationData: PresentationData, strings: ProfileScreen2k17Strings, background: UIColor, blockFrame: CGRect, leftInset: CGFloat, rightInset: CGFloat, isMediaHidden: Bool) {
        let cardView: ProfilePostCard2k17View
        if let current = self.cardView {
            cardView = current
        } else {
            cardView = ProfilePostCard2k17View(context: context)
            cardView.authorPressed = { [weak self] in
                self?.actionPressed?(.author)
            }
            cardView.morePressed = { [weak self] in
                self?.actionPressed?(.more)
            }
            cardView.mediaPressed = { [weak self] in
                self?.actionPressed?(.media)
            }
            cardView.likePressed = { [weak self] in
                self?.actionPressed?(.like)
            }
            cardView.sharePressed = { [weak self] in
                self?.actionPressed?(.share)
            }
            self.contentView.addSubview(cardView)
            self.cardView = cardView
        }

        // The grey of the gap is drawn: a layer that renders nothing gets no real touches.
        self.backgroundColor = background
        self.contentView.backgroundColor = background
        self.topGap = blockFrame.minY
        self.postId = model.post.item.id

        // The frame first, then the content.
        cardView.frame = blockFrame
        var isSame = false
        if let shownModel = self.shownModel, profileScreen2k17SamePost(shownModel, model), self.shownTheme === presentationData.theme, self.shownStrings === presentationData.strings, self.shownFrame == blockFrame, self.shownInsets.left == leftInset, self.shownInsets.right == rightInset {
            isSame = true
        }
        if !isSame {
            cardView.update(model: model, presentationData: presentationData, strings: strings, leftInset: leftInset, rightInset: rightInset)
            self.shownModel = model
            self.shownTheme = presentationData.theme
            self.shownStrings = presentationData.strings
            self.shownFrame = blockFrame
            self.shownInsets = (leftInset, rightInset)
        }
        cardView.setMediaHidden(isMediaHidden)
    }

    func setMediaHidden(_ hidden: Bool) {
        self.cardView?.setMediaHidden(hidden)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let cardView = self.cardView else {
            return
        }
        let bounds = self.contentView.bounds
        cardView.frame = CGRect(x: 0.0, y: self.topGap, width: bounds.width, height: max(0.0, bounds.height - self.topGap))
    }
}

/// The last row: the number of posts on the page's grey.
private final class ProfileWallEnd2k17Cell: UITableViewCell {
    static let reuseIdentifier = "ProfileWallEnd2k17Cell"

    private let endView: ProfileWallEnd2k17View

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.endView = ProfileWallEnd2k17View()

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
        self.contentView.addSubview(self.endView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(text: String, colors: Tokens2k17.Profile.Colors, frame: CGRect) {
        // The grey is drawn: a layer that renders nothing gets no real touches.
        self.backgroundColor = colors.background
        self.contentView.backgroundColor = colors.background
        // The frame first, then the content.
        self.endView.frame = frame
        self.endView.update(text: text, colors: colors)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.endView.frame = self.contentView.bounds
    }
}
