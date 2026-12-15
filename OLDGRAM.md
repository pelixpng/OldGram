# OldGram

OldGram — неофициальный клиент Telegram для iOS. Он основан на открытом исходном коде
[Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS) и распространяется на тех же условиях
(GNU GPL, см. `LICENSE`). OldGram не связан с Telegram и не одобрен им.

## Сборка

Нужен Mac с Xcode. Собирается так же, как Telegram (см. `README.md`), но со своей конфигурацией.

1. Склонируйте репозиторий вместе с подмодулями:
   ```sh
   git clone --recursive -j8 https://github.com/pelixpng/OldGram.git
   ```
2. Получите `api_id` и `api_hash` на https://my.telegram.org/apps.
3. Скопируйте шаблон конфигурации в `build-input/`. Эта папка не попадает в git, так что ключи не утекут
   в публичный репозиторий:
   ```sh
   mkdir -p build-input
   cp build-system/oldgram-configuration-template.json build-input/oldgram-configuration.json
   ```
   Затем впишите в `build-input/oldgram-configuration.json` свои `api_id` и `api_hash`.
4. Создайте проект Xcode с автоматической подписью:
   ```sh
   python3 build-system/Make/Make.py \
       --cacheDir="$HOME/telegram-bazel-cache" \
       generateProject \
       --configurationPath=build-input/oldgram-configuration.json \
       --xcodeManagedCodesigning
   ```
   Такой проект подходит для быстрой отладки, но это упрощённая сборка Telegram: в ней нет расширений
   (уведомления, «Поделиться») и нет разрешения на push (`aps-environment`). Push-уведомления,
   звонки и аватарки в уведомлениях в ней не работают.
5. Для проверки push и звонков, а также для `.ipa` в App Store собирайте с профилями подписи
   (раздел «Advanced Compilation Guide» в `README.md`): скопируйте `build-system/fake-codesigning`,
   создайте в Apple Developer профили для `com.pelixpng.OldGram` и каждого расширения
   (`com.pelixpng.OldGram.Share`, `.NotificationService` и т. д., список даёт папка `profiles`; профиль
   `Widget` не нужен: виджетов в OldGram нет)
   и передайте папку через `--codesigningInformationPath`. В профиле приложения должен быть Push
   Notifications: `aps-environment` берётся оттуда.

### Параметры конфигурации

К параметрам Telegram (`build-system/appstore-configuration.json`) OldGram добавляет два необязательных.
Без них сборка ведёт себя как у Telegram.

| Параметр | Что делает | По умолчанию |
| --- | --- | --- |
| `app_name` | Название приложения на экране «Домой», а также у расширений | `"Telegram"` |
| `enable_app_store_purchases` | Покупки в App Store: Premium, звёзды, подарки и розыгрыши за деньги | `true` |

Кроме того, OldGram регистрирует свою URL-схему (`app_specific_url_scheme`, у нас `oldgram`). По ней расширение
«Поделиться» открывает именно OldGram, а не официальный Telegram, если на телефоне стоят оба.

Для отладки можно поставить `"is_internal_build": "true"` и `"is_appstore_build": "false"`: так включаются
отладочные функции Telegram. Для App Store значения должны быть как в шаблоне.

## Что работает иначе, чем в Telegram

Часть возможностей Telegram привязана к его аккаунту разработчика Apple или к его серверу. В OldGram они
выключены или удалены.

- **Покупки в App Store** (Premium, звёзды, подарки, розыгрыши). Товары принадлежат аккаунту Telegram
  в App Store. При `enable_app_store_purchases: false` приложение работает в режиме «покупки недоступны»:
  тот же режим сервер Telegram включает там, где покупки заблокированы. Кнопки покупки скрыты, экран
  Premium ничего не продаёт (в том числе через @PremiumBot), а экран покупки звёзд объясняет, что покупки
  недоступны. Premium и звёзды, купленные в другом месте, остаются у пользователя, вместе с премиум-стикерами,
  эмодзи и эффектами. Если сервер при регистрации попросит оплатить вход, OldGram скажет, что покупка
  недоступна: такой аккаунт нужно создать в официальном приложении.
- **Apple Pay при оплате через ботов.** Merchant ID принадлежат Telegram, поэтому вариант Apple Pay
  не показывается. Оплата картой остаётся.
- **Удалено из кода:**
  - ссылки t.me из Safari и других приложений (universal links): t.me открывает только приложение Telegram.
    Ссылки внутри чатов OldGram открывает сам;
  - вход через Apple: сервер Telegram принимает его только от своего приложения;
  - CarPlay;
  - виджеты на экране «Домой» (чаты и аватарки): расширение виджетов не встраивается в приложение, а приложение
    не готовит для них данные. Тексты для уведомлений, которые записывались вместе с данными виджетов, остались;
  - фильтрация уведомлений (entitlement, который Apple выдаёт по заявке);
  - пункты настроек «Telegram Premium», «Мои звёзды», «Telegram для бизнеса» и «Отправить подарок», их пункты
    в поиске по настройкам и ссылки `tg://settings/…` на них. Пункт с балансом TON остаётся.
- **Оформление одно для всех.** Тему, цвета, обои и ночной режим выбрать нельзя: днём стандартная тема
  Telegram (Classic) со стандартными обоями, при тёмном режиме iPhone — стандартная ночная (Night). Режим
  без пузырей тоже выключен. Обои и темы, которые поставил собеседник («для обоих»), админы группы или
  канала или подарок, не показываются: все чаты выглядят одинаково. Ссылки `t.me/bg` и `t.me/addtheme`
  ничего не применяют, файлы тем открываются как обычные документы. Остались размер текста, углы
  сообщений, иконка приложения, анимации, стикеры и эмодзи, цвет имени. Настройки темы, сохранённые
  раньше, при чтении сбрасываются к стандартным.
- **Без «жидкого стекла» (Liquid Glass).** Панели, кнопки, меню, вкладки и плашки нарисованы классически:
  размытый фон с заливкой цвета темы и тонкой линией по краю, а нажатый элемент просто темнеет. Нет
  преломления, бликов, «капель», подпрыгивания при нажатии, «линзы» во вкладках, монохромных иконок,
  стеклянного пузыря при записи голосового. Кнопки не перетекают в меню и листы: контекстные меню появляются
  как раньше, лист вложений выезжает снизу, экраны сменяются обычным сдвигом. Переключатели, ползунки
  и сегменты свои, в виде iOS 13–18. Иконка приложения и приложение для Apple Watch тоже без стекла.
  Стеклянными остаются части интерфейса, которые рисует сама iOS: клавиатура, «Поделиться», системные алерты,
  меню выделения текста, выбор даты, просмотр файлов, системные окна выбора фото, оплаты и почты. С SDK iOS 27
  их стекло не выключить: ключ `UIDesignRequiresCompatibility` он игнорирует. К иконке на iOS 26+ система
  всё равно применяет свои режимы (тёмный, тонированный, прозрачный). Расположение элементов осталось
  от нового Telegram.
- **Две дизайн-системы, 2к17 и 2к14.** После первого входа на устройстве OldGram спрашивает, какую из них
  использовать; выбор запоминается для всех аккаунтов. У систем нет общих компонентов, у каждой свой модуль.
  В 2к17 внизу своя панель вкладок в стиле 2017 года: «Новости», «Поиск», «Сообщения» (диалоги),
  «Уведомления», «Ещё» (меню); иконки нарисованы в коде, подписей нет. «Новости» — истории
  подписок Telegram в стиле эталона (синее кольцо у непросмотренных, «История» открывает камеру, колонка — просмотрщик
  Telegram; ленты пока нет); «Поиск» пока пустой. «Уведомления» — экран эталона с переключателем «Уведомления | Комментарии» (без шестерёнки): в первом дни
  рождения контактов (сегодня и завтра) и реакции на свои истории (любая реакция считается лайком; только пока сервер
  хранит список зрителей истории — сутки после её окончания, у Premium дольше; до 10 историй и 50 зрителей каждой; дата —
  когда человек посмотрел историю), во втором — ответы на комментарии, то есть сообщения чата Telegram «Replies» (до 500;
  нажатие открывает ветку комментариев). Чат «Replies» становится прочитанным, когда «Комментарии» на экране; новые
  ответы подсвечены голубым, на колокольчике — число непрочитанных ответов. Пол Telegram не знает, поэтому «оценил(а)»
  и «ответил(а)». «Ещё» — экран 2017 года: профиль аккаунта и разделы «Друзья», «Группы»,
  «Фотографии», «Музыка», «Видео», «Закладки», «Документы» (открываются «Друзья» и «Группы». «Друзья» — контакты Telegram в
  стиле эталона: поиск, разделы по буквам с указателем справа, «Важные», которые пользователь отмечает сам долгим нажатием
  или свайпом (хранятся на устройстве, отдельно для каждого аккаунта), внизу «N друзей | M онлайн», «+» открывает
  добавление контакта Telegram. «Группы» — каналы и группы аккаунта: внизу «N подписок | M в управлении» (каналы, на
  которые он подписан, и каналы и группы, которые он создал или где он администратор; группы, где он просто участник, —
  в «Сообщениях»), поиск по ним и глобальный поиск открытых каналов и групп. Остальные разделы пока только нарисованы),
  а внизу блок «Дни рождения» — до трёх ближайших дней рождения контактов (нажатие открывает чат, «Показать все»
  — полный список). Дни рождения известны не все: сервер сообщает только о вчерашних, сегодняшних и завтрашних,
  остальные — из уже загруженных профилей контактов; если не известно ни одного, блока нет. Значок подарка в строке
  ничего не делает. Настройки Telegram открываются шестерёнкой в его шапке, а всё, что раньше выбирало вкладку настроек
  (ссылки на настройки, выбор иконки приложения и т. п.), открывает «Ещё» и настройки поверх него. Вкладки «Контакты»
  и «Звонки» в 2к17 нет, листать вкладки свайпом нельзя, у панели нет двойного нажатия и меню по долгому
  нажатию (переключатель аккаунтов есть в самих настройках). «Сообщения» — экран диалогов эталона вместо списка чатов
  Telegram: аватар (зелёная точка у тех, кто в сети), время («14:37», «вчера», «12 сен»), последнее сообщение с
  маленьким аватаром автора или «печатает», синий счётчик непрочитанных (серый у чатов без звука), красный «!» у
  неотправленного и синяя точка, пока собеседник не прочитал последнее сообщение; сначала строка архива, потом
  закреплённые, ещё по 50 при прокрутке. Поиск в три раздела: «Диалоги», «Другие чаты», «Сообщения». Свайпы: «Удалить»
  (после вопроса, сразу и только у себя, без отмены), «Выкл. звук», «Прочитано»/«Не прочитано»; значок справа вверху
  открывает новое сообщение Telegram. Заголовок «Сообщения ⌄» открывает меню с двумя переключателями, сначала
  выключенными: «Папки» — папки Telegram вкладками под поиском (с числом непрочитанных; «Настроить папки» и «Создать
  папку» открывают настройки папок Telegram) и «Каналы» — каналы в списке, в папках и в архиве. Упоминаний, реакций,
  выбора нескольких чатов, предпросмотра долгим нажатием и сочетаний клавиш iPad там нет. Чата «Replies» (его
  показывают «Уведомления») на вкладке нет, каналов — пока они не включены в меню: тогда там только личные чаты (с
  ботами, «Избранным» и секретными чатами) и группы; счётчик на вкладке каналы и «Replies» не считает никогда. Каналы есть в поиске и в «Группах» на «Ещё», «Replies» — в поиске. Счётчик непрочитанного у строки архива и на иконке приложения всё ещё
  учитывает их. Список чатов Telegram при этом живёт за вкладкой невидимым: из него берётся счётчик вкладки, а поиск,
  «Написать» и ссылки на чаты, которые Telegram открывал в нём, открываются на вкладке. Если под профилем нет списка
  чатов Telegram (в 2к17, а также на вкладках «Контакты» и «Настройки» Telegram), удаление чата или выход из группы в
  профиле срабатывает сразу после подтверждения, без всплывающей отмены, и возвращает на главный экран (в Telegram
  тогда не происходило ничего). 2к14 пока показывает обычный интерфейс Telegram.
  Как устроены модули систем и какие у них правила — в `submodules/OldGram/README.md`.
- **Уведомления с аватарками** (communication notifications) включены. Это стандартная возможность Apple
  (Communication Notifications). При `--xcodeManagedCodesigning` Xcode добавит её к App ID сам, а в своих
  профилях подписи её нужно отметить для `com.pelixpng.OldGram` в Apple Developer, иначе подпись не пройдёт.
- **Неограниченные VoIP-пуши и фоновая обработка на GPU** запрашиваются только для официального Bundle ID.
- **Siri и iCloud** в шаблоне выключены. Их можно включить (`enable_siri`, `enable_icloud`), если завести
  для Bundle ID соответствующие возможности в Apple Developer.

Проверить на устройстве, в сборке с профилями (шаг 5): push-уведомления и входящие звонки.

## Что убирать нельзя

[Условия Telegram API](https://core.telegram.org/api/terms) (п. 3.3): если приложение показывает каналы,
оно обязано показывать официальные спонсорские сообщения в каналах и не может им мешать. За нарушение
Telegram отключает приложению доступ к API. Поэтому рекламу в каналах OldGram не вырезает.

## Что сделать до публикации в App Store

- Заменить иконку приложения (`Telegram/Telegram-iOS/DefaultAppIcon.xcassets`, `AppIcons.xcassets`)
  и альтернативные иконки (`*.alticon` там же, список в `submodules/TelegramUI/Sources/AppDelegate.swift`):
  Telegram просит не использовать его логотип.
- Создать приложение в App Store Connect и вписать его номер в `appstore_id`.
- Подготовить политику конфиденциальности и заполнить данные о приватности в App Store Connect.

## Изменения относительно Telegram-iOS

GPL требует отмечать изменённые файлы. Каждое изменение OldGram помечено в коде комментарием `OldGram:`,
полный список даёт `git grep -n "OldGram:"`, а историю показывает `git log`.

2026-12-07:
- `build-system/Make/BuildConfiguration.py`, `build-system/example-configuration/variables.bzl`: параметры
  `app_name` и `enable_app_store_purchases`.
- `build-system/oldgram-configuration-template.json`, `OLDGRAM.md`: новые файлы.
- `Telegram/BUILD`: название приложения и расширений берётся из `app_name`, своя URL-схема регистрируется
  в `Info.plist`.
- `Telegram/Telegram-iOS/{ko,ar}.lproj/InfoPlist.strings`: удалено локализованное название «Telegram».
- `submodules/BuildConfig`: флаги `areAppStorePurchasesEnabled` и `isApplePayEnabled`.
- `submodules/AccountContext` (`Premium.swift`): без покупок в App Store включается режим «покупки недоступны».
- `submodules/BotPaymentsUI`: Apple Pay не предлагается без merchant ID.
- `Telegram/BUILD`: удалены entitlements ссылок t.me (associated domains), CarPlay, фильтрации уведомлений
  и входа через Apple.
- `submodules/TelegramUI/Sources/AppDelegate.swift`: удалены открытие ссылок t.me из других приложений
  и показ уведомлений в CarPlay.
- `submodules/AuthorizationUI`, `submodules/SettingsUI` (вход и смена email для входа): удалён вход через Apple
  с кнопкой и разделителем «или».
- `Telegram/BUILD`: уведомления с аватарками (communication notifications) запрашиваются для любого Bundle ID.
- `submodules/TelegramUI/Components/PeerInfo/PeerInfoScreen` (`PeerInfoSettingsItems.swift`),
  `submodules/TelegramUI/Components/Settings/SettingsModel`, `submodules/TelegramUI/Components/PeerInfo/ProfileScreen`
  (`SettingsRowViews.swift`): из настроек удалены пункты «Telegram Premium», «Мои звёзды», «Telegram для бизнеса»
  и «Отправить подарок».
- `submodules/SettingsUI` (`SettingsSearchableItems.swift`): из поиска по настройкам удалены Premium, Business,
  звёзды и подарки, остался TON.

2026-12-08:
- `build-system/Make/BuildConfiguration.py`: `app_name` проверяется, символы `" \ { } < > &` останавливают
  сборку с понятной ошибкой.
- `submodules/InAppPurchaseManager`: без покупок в App Store товары не запрашиваются (раньше запрос
  повторялся каждые 10 секунд).
- `Telegram/Share`, `submodules/TelegramUI/Components/ShareExtensionContext`, `submodules/ChatImportUI`:
  расширение «Поделиться» открывает приложение по своей URL-схеме, а не по `tg://`.
- `submodules/PremiumUI` (`PremiumIntroScreen.swift`): без покупок в App Store экран Premium не предлагает
  подписку и не отправляет к @PremiumBot.
- `submodules/TelegramUI/Components/Stars/StarsPurchaseScreen`: без покупок экран говорит, что покупки
  недоступны, вместо пустого списка.
- `submodules/AuthorizationUI` (`AuthorizationSequencePaymentScreen.swift`): платная регистрация показывает,
  что покупка недоступна.
- `submodules/TelegramUI/Components/EntityKeyboard`, `submodules/TelegramUI/Sources/Chat/ChatControllerOpenMessageContextMenu.swift`:
  аккаунт с Premium сохраняет премиум-стикеры, эмодзи, эффекты и реакции.
- Темы и обои:
  - `submodules/TelegramUIPreferences` (`PresentationThemeSettings.swift`): при чтении настроек тема всегда
    Classic, ночная — Night по системе, пузыри включены, свои цвета и обои сброшены;
  - `submodules/TelegramPresentationData` (`ChatLook.swift`, тесты): чаты не берут обои и тему собеседника,
    группы или канала;
  - `submodules/SettingsUI` (`ThemeSettingsController.swift`, `ThemePreviewController*.swift`, поиск по
    настройкам), `WallpaperGalleryController.swift`: в «Оформлении» нет выбора темы, обоев, ночного режима
    и режима без пузырей, превью темы и обоев ничего не применяет;
  - `submodules/TelegramUI/Sources` (`ChatController.swift`, `Chat/ChatControllerThemeManagement.swift`,
    `OpenChatMessage.swift`, `OpenResolvedUrl.swift`), `ChatMessageBubbleItemNode`, `ChatMessageWebpageBubbleContentNode`,
    `GiftViewScreen`, `GalleryData`, `QrCodeUI`: нет смены обоев и темы чата, сервисные сообщения о них —
    простой текст, ссылки и файлы тем ничего не применяют;
  - `PeerInfoScreen`, `ProfileScreen`, `ProfileModel` (и тесты), `ChatRecentActionsController`, `MediaEditor`:
    профиль и журнал действий без чужой темы, нет пунктов «Изменить обои» и «Изменить цвета»;
  - `ChannelAppearanceScreen.swift`, `PremiumBoostLevelsScreen.swift`, `PremiumIntroScreen.swift`: в оформлении
    канала и группы нет обоев, обои не рекламируются в бустах и Premium.
- Папки с чатами:
  - `submodules/TelegramCore` (`TelegramEnginePeers.swift`): интерфейс получает вместо папок только «Все чаты»;
    сохранённые папки не трогаются;
  - `submodules/ChatListUI` (`ChatListController.swift`), `ChatListV2Screen`: нет меню на вкладке «Чаты»
    и подсказки о папках;
  - `PeerInfoSettingsItems.swift`, `SettingsModel` (и тесты), `SettingsRowViews.swift`, поиск по настройкам,
    `ArchiveSettingsController.swift`: нет пункта «Папки с чатами» и раздела папок в настройках архива;
  - `OpenResolvedUrl.swift`, `ChatMessageWebpageBubbleContentNode`: ссылки на папки не открываются;
  - `PremiumIntroScreen.swift`, `LimitsPageComponent.swift`: папки не рекламируются в Premium.
- Виджеты на экране «Домой»:
  - `Telegram/BUILD`: `WidgetExtension` не встраивается в приложение (сама цель и её код остались, их собирает
    `Tests/TelegramCoreBuildTest`);
    расширение Siri не принимает `SelectFriendsIntent` и `SelectAvatarFriendsIntent` (выбор чатов для виджетов);
  - `submodules/TelegramUI` (`SharedAccountContext.swift`, `OldGramNotificationsPresentationDataContext.swift`):
    вместо `WidgetDataContext` записываются только тексты для расширения уведомлений.
- Дизайн-системы:
  - `submodules/OldGram` (новое): модули `OldGramDesignSystemCore`, `OldGramDesignSystemPicker`,
    `DesignSystem2k17` и `DesignSystem2k14`;
  - `submodules/TelegramUI` (`BUILD`, `AppDelegate.swift`, `OldGramDesignSystems.swift`): пока система
    не выбрана, после входа поверх интерфейса открывается экран выбора; выбранная система получает главный экран.

2026-12-09:
- Жидкое стекло (Liquid Glass):
  - `GlassBackgroundComponent`: системное стекло (`UIGlassEffect`) не используется, `GlassBackgroundView` —
    классическая панель (размытие, заливка цвета темы, линия по краю); нажатие — затемнение без «подъёма»,
    без бликов и теней стекла, без слияния и перетекания форм;
  - навигация и меню (`NavigationBarComponent`, `NavigationBarNode`, `NavigationExpansionTransition`, `LensTransition`,
    `LiquidLens`, `HorizontalTabsComponent`, `TabBarComponent`, `submodules/ContextUI`, `ContextControllerImpl`,
    `submodules/ReactionSelectionNode`, `submodules/Display` (`ContextContentSourceNode.swift`, `NavigationExpansion.swift`),
    `submodules/TelegramUI/Sources/AppDelegate.swift`, `ShareExtensionContext`): стеклянные переходы панели навигации
    и раскрытия экранов не подключаются, контекстное меню не перетекает из кнопки, нет «линзы» во вкладках,
    у реакций классический фон; удалён отладочный экран `ContextMenuMorphDebugController`;
  - чат и эффекты (`LiquidGlassShapes`, `submodules/TelegramCallsUI`, `ChatTextInputMediaRecordingButton`,
    `submodules/AudioBlob`, `ChatTextInputPanelNode`, `ChatInputDictation`, `submodules/TelegramUI/Sources`
    (`ChatController.swift`, `ChatHistoryListNode.swift`, `ChatHistoryNavigationButtonNode.swift`),
    `ChatRecentActionsController`, `SpeechToTextSettingsScreen`): нет стеклянных волн, пузыря записи, капель
    диктовки и «капли» перехода к следующему каналу, чат всегда с панелями темы;
  - компоненты и экраны (`GlassControls`, `GlassBarButtonComponent`, `ButtonComponent`, `submodules/SolidRoundedButtonNode`,
    `StaticGlassBackground`, `ChatMessageDateAndStatusNode`, `UnsupportedContentPill`, `ProfileScreen`, `QrStudioScreen`,
    `WallpaperGalleryScreen`, `submodules/SettingsUI`, `submodules/QrCodeUI`, `CameraScreen`, `MediaEditorScreen`,
    `ChatMediaEditorScreen`, `Wallet`, `News`, `submodules/AttachmentUI`, `submodules/BrowserUI`,
    `submodules/BotPaymentsUI` и другие экраны со стеклянными кнопками): классические подложки и одно затемнение
    при нажатии, без бликов, линз и подпрыгивания; лист вложений выезжает снизу, кнопки камеры не перелетают
    в редактор; удалено демо `GlassRecordingProof`;
  - системные элементы (`submodules/Display` (`ClassicSwitchView.swift` — новый, `SwitchNode.swift`),
    `submodules/SwitchNode`, `submodules/LegacyComponents` (`TGIconSwitchView`), `SwitchComponent`, `SliderComponent`,
    `SegmentControlComponent`, `AgentComposerEffortSlider.swift`, `CompanionSettingsScreen` и места, где
    переключатель был `UISwitch`): свои переключатель, ползунок и сегменты вместо стеклянных системных;
  - платформа (`submodules/Display/Source/UIKitUtils.swift`, `submodules/UIKitRuntimeUtils`, `TelegramUIPreferences`,
    `DebugSettingsUI`, `SharedAccountContext.swift`): нет монохромных иконок и настроек стекла под стекло,
    отладочные пункты «Fake glass» и «Force clear glass» убраны;
  - `Telegram/Telegram-iOS/Telegram.icon/icon.json` (JSON, без комментариев): у слоёв иконки выключены стекло,
    блик, размытие и цветная тень;
  - `Telegram/WatchApp`: `.glassEffect` заменён плоским фоном. Это снимок исходников tgwatch: те же правки нужно
    внести в tgwatch, иначе следующая синхронизация их вернёт;
  - тесты этих модулей обновлены под классический вид, документация в `docs/` и `prototypes/` — под удалённый
    отладочный экран.
- Панель вкладок 2к17:
  - `submodules/TabBarUI` (`TabBarControllerCustomBar.swift` — новый, `TabBarController.swift`,
    `TabBarContollerNode.swift`): контроллер вкладок может показывать вместо своей плавающей панели чужую,
    прижатую к низу экрана; с ней нет боковой панели и свайпов между вкладками; выбор вкладки до первой
    раскладки не анимируется;
  - `submodules/OldGram` (`OldGramRootTabs.swift` — новый, `OldGramDesignSystemEntry.swift`, `DesignSystem2k17`:
    `TabBar2k17`, `TabBar2k17Icon`, `TabBar2k17Strings`, `EmptyTabScreen2k17`, `Tokens2k17.swift`; `DesignSystem2k14`,
    `README.md`): система может отдать свои вкладки вокруг списка чатов и настроек Telegram; 2к17 отдаёт пять
    вкладок и свою панель, 2к14 — ничего;
  - `submodules/TelegramUI` (`TelegramRootController.swift`, `AppDelegate.swift`): вкладки выбранной системы
    ставятся в корневой контроллер Telegram до его показа и после выбора системы; пока они стоят, настройки
    вкладок «Звонки» и «Новости» их не меняют.

2026-12-10:
- Вкладка «Сообщения» 2к17 без каналов:
  - `submodules/Postbox` (`ChatListView.swift`, `ChatListViewState.swift`, тест `ChatListKeepsGroupLayoutTests.swift`):
    у фильтра списка чатов есть режим `keepsGroupLayout`, который только сужает группу чатов: закреплённые чаты,
    строка архива (её превью без отфильтрованных чатов) и дополнительные элементы остаются как без фильтра;
  - `submodules/ChatListUI` (`ChatListNodeLocation.swift`, `ChatListNode.swift`, `ChatListController.swift`,
    `ChatListControllerNode.swift`, `ChatListContainerItemNode.swift`), `ChatListV2Screen` (и его `CLAUDE.md`),
    `submodules/AccountContext` (`ChatListController.swift`): у списка чатов есть флаг `oldGramHidesChannels`;
    с ним каналы отфильтровываются в базе, архив из этого списка наследует флаг, значок вкладки не считает каналы;
    без флага всё как в Telegram;
  - `submodules/OldGram` (`DesignSystem2k17Entry.swift`): 2к17 включает флаг на вкладке «Сообщения».
- Вкладка «Ещё» 2к17 и настройки поверх неё:
  - `submodules/OldGram` (`OldGramRootTabs.swift`, `OldGramDesignSystemEntry.swift`, `README.md`, `DesignSystem2k17`:
    `Screens/More` — новые `MoreScreen2k17`, `MoreIcon2k17`, `MoreScreen2k17Strings`; `Tokens2k17.swift`, `BUILD`,
    `TabBar2k17.swift`, `TabBar2k17Icon.swift`, `TabBar2k17Strings.swift`, `DesignSystem2k17Entry.swift`): пятая
    вкладка 2к17 — экран «Ещё», шестерёнка открывает настройки Telegram; вкладки системы могут указать вкладку,
    с которой открываются настройки (`settingsHostIndex`); вкладки панели получают касания по всей площади;
  - `submodules/TelegramUI/Sources/TelegramRootController.swift`: при вкладках 2к17 «Открыть настройки»,
    «Иконка приложения», «Контакты», «Аватары», «День рождения» выбирают «Ещё» и открывают настройки поверх;
    архив после публикации истории наследует скрытие каналов;
  - `PeerInfoScreen` (`PeerInfoScreen.swift`, `PeerInfoScreenOpenChat.swift`), `ProfileScreen` (`Settings/*`,
    `CLAUDE.md`): настройки, открытые поверх другого экрана, показывают кнопку «Назад» (QR переезжает направо)
    и сбрасывают поиск, редактирование и раскрытую аватарку, когда их закрывают; во вкладке всё как прежде;
  - `NavigateToChatController.swift`, `SelectivePrivacySettingsController.swift`, `ChatListController.swift`
    (стрелка подсказки о загрузке фото), `GiftSelfPurchase.swift`, `GiftSetupScreen.swift`, `GiftOptionsScreen.swift`,
    `GiftAuctionBidScreen.swift`, `CreateGiveawayController.swift`, `ChannelPermissionsController.swift`,
    `ProfileMessageActions.swift`, `CommunitiesScreen.swift`: перестраивая стек экранов, не закрывают открытые
    поверх «Ещё» настройки; когда настройки — вкладка, их нет в стеке, и всё как в Telegram.
- Дни рождения на вкладке «Ещё» 2к17:
  - `submodules/OldGram` (`DesignSystem2k17`: `Screens/Birthdays` — новые `ContactBirthdays2k17`,
    `BirthdayRow2k17View`, `BirthdaysScreen2k17`; `MoreScreen2k17.swift`, `MoreIcon2k17.swift`,
    `MoreScreen2k17Strings.swift`, `Tokens2k17.swift`, `README.md`): внизу «Ещё» блок «Дни рождения» с ближайшими
    днями рождения контактов (сегодня, затем по близости даты) и экран «Показать все»; данные — дни рождения
    от сервера (вчера, сегодня, завтра) и из загруженных профилей контактов.
- Вкладка «Уведомления» 2к17:
  - `submodules/OldGram` (`DesignSystem2k17`: `Screens/Notifications` — новые `NotificationsScreen2k17`,
    `NotificationsList2k17View`, `NotificationsRow2k17`, `NotificationsSegmentedControl2k17`, `NotificationsIcon2k17`,
    `NotificationsScreen2k17Strings`, `NotificationsDateFormatter2k17`, `NotificationsEvents2k17`, `StoryReactions2k17`,
    `RepliesFeed2k17`, `NotificationsThumbnails2k17`, `NotificationsOpener2k17`; `Tokens2k17.swift`, `BUILD`,
    `DesignSystem2k17Entry.swift`, `EmptyTabScreen2k17.swift`, `MoreScreen2k17.swift`, `ContactBirthdays2k17.swift`,
    `README.md`): вкладка с колокольчиком — экран уведомлений эталона: дни рождения и реакции на истории аккаунта, ответы
    из чата «Replies»; дни рождения у «Ещё» и «Уведомлений» общие.
- Чат «Replies» — только во «Уведомлениях» 2к17:
  - `submodules/ChatListUI` (`ChatListNodeLocation.swift`, `ChatListController.swift`, `Node/ChatListNode.swift`,
    тест `ChatListMessagesTabPredicateTests.swift`), `submodules/AccountContext` (`ChatListController.swift`),
    `ChatListV2Screen` (`ChatListV2Screen.swift`, `ChatListV2PageData.swift`, `CLAUDE.md`): флаг `oldGramHidesChannels`
    убирает из списка и чат «Replies» (и закреплённый); счётчик вкладки — одна общая функция
    `oldGramMessagesTabTotalUnreadCount` для v1 и v2, без каналов и без вклада «Replies» по правилам подсчёта Postbox;
  - `submodules/OldGram` (`Screens/Notifications`: `NotificationsScreen2k17`, `NotificationsList2k17View`,
    `NotificationsRow2k17`, `RepliesFeed2k17`; `Tokens2k17.swift`, `DesignSystem2k17Entry.swift`, `README.md`):
    на колокольчике число непрочитанных ответов; когда «Комментарии» на экране (вкладка выбрана, поверх ничего нет,
    приложение активно), чат «Replies» помечается прочитанным; новые ответы подсвечены до ухода с вкладки.
- Уведомление о дне рождения 2к17 как у эталона: «Сегодня день рождения отмечает Имя», красный значок с подарком и кнопка
  «ОТПРАВИТЬ ПОДАРОК», которая открывает экран подарков Telegram (`submodules/OldGram`: `Screens/Notifications` —
  `NotificationsRow2k17`, `NotificationsList2k17View`, `NotificationsScreen2k17`, `NotificationsScreen2k17Strings`,
  `NotificationsIcon2k17`, `NotificationsEvents2k17`; `Tokens2k17.swift`, `README.md`).
- Экран «Друзья» 2к17:
  - `submodules/OldGram` (`DesignSystem2k17`: `Screens/Friends` — новые `FriendsScreen2k17`, `FriendsContacts2k17`,
    `FriendsList2k17View`, `FriendsRow2k17Cell`, `FriendsSearchBand2k17View`, `FriendsSegmentedControl2k17`,
    `FriendsIcon2k17`, `FriendsScreen2k17Strings`; `MoreScreen2k17.swift`, `Tokens2k17.swift` (и кнопка «Назад»
    на 3 pt правее, как у эталона), `BUILD`, `README.md`): строка «Друзья» на «Ещё» открывает контакты в стиле эталона.

2026-12-13:
- Вкладка «Сообщения» 2к17 — диалоги эталона вместо списка чатов Telegram:
  - `submodules/OldGram` (`DesignSystemCore`: `OldGramRootTabs.swift` — `chatListHostIndex`, новый
    `OldGramChatsSearchHost.swift`, `OldGramDesignSystemEntry.swift`; `DesignSystem2k17`: `Screens/Messages` — новые
    `MessagesScreen2k17`, `MessagesScreen2k17ContentView`, `MessagesFeed2k17`, `MessagesSearchFeed2k17`,
    `MessagesRowBuilder2k17`, `MessagesRow2k17`, `MessagesRow2k17Cell`, `MessagesList2k17View`, `MessagesIcon2k17`,
    `MessagesDateFormatter2k17`, `MessagesScreen2k17Strings`; новый `Tokens/Tokens2k17+Messages.swift`;
    `FriendsSearchBand2k17View.swift`, `DesignSystem2k17Entry.swift`, `README.md`): средняя вкладка — экран диалогов
    эталона (строки, поиск в три раздела, свайпы, новое сообщение); вкладки системы могут указать вкладку, которая стоит
    вместо списка чатов; список чатов Telegram остаётся живым за ней, без каналов и «Replies», ради значка вкладки;
  - `submodules/TelegramUI/Sources/TelegramRootController.swift`: при такой вкладке (`oldGramChatListIsHosted`) список
    чатов не вкладка; «Чаты», поиск по чатам, «Написать» и ссылки выбирают эту вкладку, поиск открывается в её поле,
    новое сообщение корневой экран открывает сам, невидимый старый список раскладывается вместе с корневым экраном,
    а камера после публикации истории закрывается без полёта к его историям; без неё всё как в Telegram;
  - `ApplicationContext.swift`: история из уведомления открывается поверх вкладок, когда списка нет на экране;
    `AppDelegate.swift`: замок экрана код-пароля появляется без полёта от значка в невидимом списке;
    `SharedAccountContext.swift`: при смене аккаунта значок чатов берётся у самого списка, вкладка он или нет;
  - `PeerInfoScreen` (`PeerInfoScreen.swift`), `ProfileScreen` (`Actions/ProfileGroupHandler.swift`): удаление чата
    или выход из группы в профиле, под которым нет списка чатов, удаляет чат сразу после подтверждения и возвращает на
    главный экран;
  - `submodules/AccountContext` (`ChatListController.swift`): только описание `oldGramHidesChannels`.
- Экран «Группы» 2к17:
  - `submodules/OldGram` (`DesignSystem2k17`: `Screens/Groups` — новые `GroupsScreen2k17`, `GroupsCommunities2k17`,
    `GroupsList2k17View`, `GroupsRow2k17Cell`, `GroupsScreen2k17Strings`; `Tokens/Tokens2k17+Groups.swift` — новый;
    `MoreScreen2k17.swift`, `README.md`): строка «Группы» на «Ещё» открывает каналы и группы аккаунта в стиле эталона —
    «N подписок | M в управлении», поиск по ним и глобальный поиск открытых каналов и групп Telegram.

2026-12-15:
- Вкладка «Новости» 2к17 — истории в стиле эталона (`submodules/OldGram`: `DesignSystem2k17`: `Screens/News` — новые
  `NewsScreen2k17`, `NewsStories2k17`, `NewsStoriesView2k17`, `NewsIcon2k17`, `NewsScreen2k17Strings`; новый
  `Tokens/Tokens2k17+News.swift`; `DesignSystem2k17Entry.swift`, `BUILD` — зависимость `StoryContainerScreen`,
  `README.md`): синяя панель с камерой, ряд историй подписок с синим кольцом у непросмотренных; камера историй и
  просмотрщик Telegram. Блока «Запись | Эфир» и ленты нет.
- Папки с чатами снова есть (`submodules/TelegramCore` — `TelegramEnginePeers.swift`; `submodules/ChatListUI` —
  `ChatListController.swift`, `ChatListV2Screen`; `PeerInfoSettingsItems.swift`, `SettingsModel` и тесты,
  `SettingsRowViews.swift`, поиск по настройкам, `ArchiveSettingsController.swift`, `OpenResolvedUrl.swift`,
  `ChatMessageWebpageBubbleContentNode`, `PremiumIntroScreen.swift`, `LimitsPageComponent.swift` — как в Telegram):
  правки 2026-12-08 про папки отменены, правки про темы остались.
- Меню вкладки «Сообщения» 2к17 (`submodules/OldGram`: `DesignSystem2k17`: `Screens/Messages` — новый
  `MessagesMenu2k17.swift`, `MessagesFeed2k17`, `MessagesScreen2k17`, `MessagesScreen2k17ContentView`; новый
  `Tokens/Tokens2k17+MessagesMenu.swift`; `BUILD` — зависимость `ChatListUI`, `README.md`; `submodules/ChatListUI`
  (`ChatListNodeLocation.swift`) — `oldGramMessagesTabFolderPredicate`): заголовок «Сообщения ⌄» открывает
  переключатели «Папки» (папки Telegram вкладками) и «Каналы».

## Обновление из Telegram-iOS

```sh
git remote add upstream https://github.com/TelegramMessenger/Telegram-iOS.git   # один раз
git fetch upstream
git merge upstream/master
```

Можно и кнопкой **Sync fork** на GitHub, если нет конфликтов. Покупки выключаются флагом, а удалённое
(вход через Apple, CarPlay, пункты Premium и звёзд в настройках) вырезано из кода. Если Telegram поменяет
эти места, при слиянии будет конфликт: оставьте версию OldGram и перенесите в неё нужные правки Telegram.
Все такие места помечены `OldGram:`.
