import Foundation
import Postbox
import Display
import SwiftSignalKit
import TelegramPresentationData
import TelegramCore
import AccountContext
import PremiumUI

// Premium is a full native intro scroll composition, not an ItemList header item.
// The caller owns the existing preference callbacks and account-scoped state feed.
func jgrmLocalPremiumSettingsController(
    context: AccountContext,
    title: String,
    initial: [JgrmLocalPremiumSection],
    updates: Signal<[JgrmLocalPremiumSection], NoError>,
    onWillAppear: @escaping () -> Void = {},
    action: @escaping (String, Bool?) -> Void
) -> ViewController {
    let controller = JgrmLocalPremiumScreen(context: context, title: title, initial: initial, updates: updates, action: action)
    controller.onWillAppear = onWillAppear
    return controller
}

func jgrmLocalPremiumSections(context: AccountContext, state: GhostBaseSettingsState, strings: JgrmStrings, isBotAccount: Bool) -> [JgrmLocalPremiumSection] {
    let ru = strings.jgrm.languageCode.hasPrefix("ru")
    let enabled = JgrmLocalPremiumPolicy.enabled
    let appearance = context.jgrmLocalAppearance.snapshot
    var appearanceRows: [JgrmLocalPremiumRow] = [
        .init(key: JgrmAppIconAccess.preferenceKey, title: JgrmAppIconAccess.title(languageCode: strings.jgrm.languageCode), value: JgrmAppIconAccess.storedUnlockEnabled, enabled: enabled)
    ]
    if !isBotAccount {
        appearanceRows += [
            .init(key: "jgrm.LocalPremium.EmojiStatus", title: ru ? "Эмодзи-статусы" : "Emoji Statuses", value: appearance.settings.emojiEnabled, enabled: enabled),
            .init(key: "jgrm.LocalPremium.ProfileColors", title: ru ? "Цвета профиля, имени и фонов" : "Profile, Name and Background Colors", value: appearance.settings.colorsEnabled, enabled: enabled)
        ]
    }
    let boost = state.downloadBoost == "maximum" ? strings.downloadBoostMaximum : (state.downloadBoost == "medium" ? strings.downloadBoostMedium : strings.downloadBoostOff)
    return [
        .init(title: "", footer: strings.localPremiumScopeHint, rows: [
            .init(key: JgrmLocalPremiumPolicy.preferenceKey, title: ru ? "Включить локальный Premium" : "Enable Local Premium", value: enabled)
        ]),
        .init(title: strings.appearance, rows: appearanceRows),
        .init(title: ru ? "Загрузки" : "Downloads", footer: strings.downloadBoostHint, rows: [
            .init(key: "downloadBoost", title: strings.downloadBoost + ": " + boost, value: nil, enabled: enabled)
        ]),
        .init(title: ru ? "Остальные возможности" : "Other Features", rows: [
            .init(key: JgrmSponsoredContentPolicy.preferenceKey, title: strings.removeSponsored, value: state.removeSponsored, enabled: enabled),
            .init(key: JgrmTranslationSettings.preferenceKey, title: strings.localTranslation, value: state.enhancedTranslation, enabled: enabled),
            .init(key: JgrmLocalPremiumPolicy.savedTagsKey, title: ru ? "Локальные теги Избранного" : "Local Saved Messages Tags", value: JgrmLocalPremiumPolicy.storedTagsEnabled(accountPeerId: context.account.peerId.toInt64()), enabled: enabled)
        ])
    ]
}
