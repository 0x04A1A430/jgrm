import Foundation
import JgrmCore
import AsyncDisplayKit
import ContextUI
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import Postbox
import TelegramPresentationData
import ItemListUI
import AccountContext
import ItemListPeerItem
import ChatListFilterSettingsHeaderItem
import BuildConfig
import PremiumUI

// Opt-in refresh callback owner. The existing capture owns the session lifetime.
private final class JgrmDiagnosticSettingsController: ItemListController {
    var diagnosticRoute = "settingsSubpage"
    var refreshSettingsOnAppearance: (() -> Void)?
    var aboutVisibilityChanged: ((Bool) -> Void)?
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.refreshSettingsOnAppearance?()
        JgrmPerformanceDiagnostics.shared.setVisibleRoute(self.diagnosticRoute, owner: self)
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        self.aboutVisibilityChanged?(true)
        JgrmPerformanceDiagnostics.shared.setVisibleRoute(self.diagnosticRoute, owner: self)
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        self.aboutVisibilityChanged?(false)
        JgrmPerformanceDiagnostics.shared.clearVisibleRoute(owner: self)
    }
    deinit { self.aboutVisibilityChanged?(false) }
}

private final class JgrmRefreshIntervalProbe: NSObject {
    static let shared = JgrmRefreshIntervalProbe()
    private var link: CADisplayLink?
    private var observer: NSObjectProtocol?

    func start() {
        precondition(Thread.isMainThread)
        guard self.link == nil, JgrmPerformanceDiagnostics.shared.isRecording else { return }
        JgrmPerformanceDiagnostics.shared.reserveClientWork()
        let link = CADisplayLink(target: self, selector: #selector(self.refresh(_:)))
        self.link = link
        link.add(to: .main, forMode: .common)
        self.observer = NotificationCenter.default.addObserver(forName: JgrmPerformanceDiagnostics.snapshotChanged, object: nil, queue: .main) { [weak self] _ in
            if !JgrmPerformanceDiagnostics.shared.isRecording { self?.stop() }
        }
    }

    func stop() {
        precondition(Thread.isMainThread)
        self.link?.invalidate()
        self.link = nil
        if let observer = self.observer { NotificationCenter.default.removeObserver(observer) }
        self.observer = nil
    }

    @objc private func refresh(_ link: CADisplayLink) {
        guard JgrmPerformanceDiagnostics.shared.isRecording else { self.stop(); return }
        JgrmPerformanceDiagnostics.shared.sampleRefreshOpportunity(timestamp: link.timestamp, targetTimestamp: link.targetTimestamp)
    }
}

private enum GhostBaseKey {
    static let profileEnabled = "jgrm.Profile.Enabled"
    static let showIds = "jgrm.Profile.ShowIds"
    static let showDCs = "jgrm.Profile.ShowDCs"
    static let showRegistration = "jgrm.Profile.ShowRegistration"

    static let ghostEnabled = "jgrm.GhostMode.Enabled"
    static let readMessages = "jgrm.GhostMode.ReadMessages"
    static let typingActions = "jgrm.GhostMode.TypingActions"
    static let recordingActions = "jgrm.GhostMode.HideRecording"
    static let uploadingActions = "jgrm.GhostMode.HideUploading"
    static let stickerActivity = "jgrm.GhostMode.HideStickerActivity"
    static let gameActivity = "jgrm.GhostMode.HideGameActivity"
    static let emojiActivity = "jgrm.GhostMode.HideEmojiActivity"
    static let presence = "jgrm.GhostMode.Presence"
    static let scheduledSend = "jgrm.GhostMode.ScheduledSend"

    static let saveDeleted = "jgrm.Messages.SaveDeleted"
    static let showDeleted = "jgrm.Messages.ShowDeleted"
    static let saveEditHistory = "jgrm.Messages.SaveEditHistory"
    static let showEditHistory = "jgrm.Messages.ShowEditHistory"
    static let hideBlockedMessages = "jgrm.Messages.HideBlockedMessages"
    static let hideBlockedReactions = "jgrm.Messages.HideBlockedReactions"

    static let settingsTranslucency = "jgrm.Settings.Translucency"
    static let glassEnabled = "jgrm.Glass.Enabled"
    static let plainGlass = "jgrm.Appearance.PlainGlass"
    static let oledMode = "jgrm.Appearance.OledMode"
    static let wideChannelPosts = "jgrm.Chat.WideChannelPosts"
    static let confirmVoiceSend = "jgrm.Confirm.VoiceSend"
    static let confirmRoundVideo = "jgrm.Confirm.RoundVideo"
    static let confirmCalls = "jgrm.Confirm.Calls"
    static let hidePremiumSection = "jgrm.Settings.HidePremium"
    static let hideDevicesSection = "jgrm.Settings.HideDevices"
    static let hideSavedMessagesSection = "jgrm.Settings.HideSavedMessages"
    static let hideInviteFriendsSection = "jgrm.Settings.HideInviteFriends"
    static let hideProxySponsor = "jgrm.ChatList.HideProxySponsor"
    static let hideEmptyStatePromo = "jgrm.ChatList.HideEmptyStatePromo"
    static let hideAddToContacts = "jgrm.Profile.HideAddToContacts"
    static let hideGiftOrbits = "jgrm.Profile.HideGiftOrbits"
    static let hideBoost = "jgrm.Profile.HideBoost"
    static let hideTranslateBar = "jgrm.Chat.HideTranslateBar"
    static let hideSupportRows = "jgrm.Settings.HideSupport"
    static let hideSuggestions = "jgrm.Settings.HideSuggestions"
    static let doubleTapEdit = "jgrm.Messages.DoubleTapEdit"
    static let storiesHidden = "jgrm.Stories.Hidden"
    static let hideVoiceButton = "jgrm.Messages.HideVoiceButton"
    static let hidePickerCamera = "jgrm.MediaPicker.HideCamera"
    static let hideCameraSwipe = "jgrm.ChatList.HideCameraSwipe"
    static let hideServiceRows = "jgrm.ChatList.HideServiceRows"
    static let hideRecentSearch = "jgrm.ChatList.HideRecentSearch"
    static let hideGiftsTab = "jgrm.Profile.HideGiftsTab"
    static let hideStoryRing = "jgrm.Profile.HideStoryRing"
    static let hideMentions = "jgrm.Chat.HideMentions"
    static let hideStoryBar = "jgrm.ChatList.HideStoryBar"
    static let profileAvatarBlur = "jgrm.ProfileBlur.Avatar"
    static let profileAnimatedBackground = "jgrm.ProfileBlur.Animated"
    static let profileBlurTint = "jgrm.ProfileBlur.Tint"
    static let profileBlurReduced = "jgrm.ProfileBlur.Reduced"
    static let deletedPortableReplies = "jgrm.Messages.DeletedPortableReplies"
    static let preserveDeletedMedia = "jgrm.Messages.PreserveDeletedMedia"
    static let deletedMediaCacheLimit = "jgrm.Messages.DeletedMediaCacheLimit"
    static let deletedMediaRetentionDays = "jgrm.Messages.DeletedMediaRetentionDays"
    static let showRamUnderClock = "jgrm.Appearance.ShowRamUnderClock"
    static let messageSeconds = "jgrm.Appearance.MessageSeconds"
    static let hideOwnPhone = "jgrm.Appearance.HideOwnPhone"

    static let protectedEnabled = "jgrm.ProtectedContent.Enabled"
    static let protectedGalleryShare = "jgrm.ProtectedContent.GalleryShare"
    static let protectedGallerySave = "jgrm.ProtectedContent.GallerySave"
    static let protectedGalleryCopy = "jgrm.ProtectedContent.GalleryCopy"
    static let chatSave = "jgrm.ProtectedContent.ChatSave"
    static let chatCopy = "jgrm.ProtectedContent.ChatCopy"
    static let chatForward = "jgrm.ProtectedContent.ChatForward"
    static let allowScreenshots = "jgrm.ProtectedContent.AllowScreenshots"
    static let allowScreenRecording = "jgrm.ProtectedContent.AllowScreenRecording"
    static let oneTimeScreenshots = "jgrm.ProtectedContent.OneTimeScreenshots"
    static let oneTimeScreenRecording = "jgrm.ProtectedContent.OneTimeScreenRecording"
    static let oneTimeSave = "jgrm.ProtectedContent.OneTimeSave"
    static let storySave = "jgrm.Stories.Save"
    static let localGramEnabled = JgrmLocalGramBalance.enabledKey
    static let localGramAmount = JgrmLocalGramBalance.amountKey
    static let localStarsEnabled = "jgrm.Stars.LocalBalance.Enabled"
    static let localStarsAmount = "jgrm.Stars.LocalBalance.Amount"
    static let localStarsBaseAmount = "jgrm.Stars.LocalBalance.BaseAmount"
}

private func ghostBaseBool(_ key: String, defaultValue: Bool) -> Bool {
    if let value = UserDefaults.standard.object(forKey: key) as? Bool {
        return value
    }
    return defaultValue
}

private func ghostBaseString(_ key: String, defaultValue: String) -> String {
    if let value = UserDefaults.standard.object(forKey: key) as? String {
        return value
    }
    return defaultValue
}

private func ghostBaseIsValidStarsAmountInput(_ text: String) -> Bool {
    var hasSeparator = false

    for (index, ch) in text.enumerated() {
        if ch == "-" || ch == "+" {
            if index != 0 {
                return false
            }
        } else if ch >= "0" && ch <= "9" {
            continue
        } else if ch == "," || ch == "." {
            if hasSeparator {
                return false
            }
            hasSeparator = true
        } else if ch == " " || ch == "\u{00a0}" {
            continue
        } else {
            return false
        }
    }

    return true
}

private func ghostBaseSanitizeStarsAmount(_ text: String) -> String {
    var result = ""
    var hasSeparator = false
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

    for (index, ch) in trimmed.enumerated() {
        if ch == "-" && result.isEmpty && index == 0 {
            result.append(ch)
        } else if ch == "+" && result.isEmpty && index == 0 {
            continue
        } else if ch >= "0" && ch <= "9" {
            result.append(ch)
        } else if (ch == "," || ch == ".") && !hasSeparator {
            result.append(".")
            hasSeparator = true
        } else if ch == " " || ch == "\u{00a0}" {
            continue
        }
    }

    if result == "." || result == "-." {
        return ""
    }

    return result
}
private func ghostBaseStarsInt64(_ text: String) -> Int64 {
    return Int64(ghostBaseSanitizeStarsAmount(text)) ?? 0
}

private func ghostBaseStarsTransactionPreview(baseAmount: String, targetAmount: String) -> String {
    let base = ghostBaseStarsInt64(baseAmount)
    let target = ghostBaseStarsInt64(targetAmount)
    let delta = target - base
    let sign = delta >= 0 ? "+" : ""
    return "Transaction Preview: GhostBase \(sign)\(delta)"
}

private let ghostBaseSendTextStyleKey =
    "jgrm.Messages.SendTextStyle"

private enum GhostBaseSettingsEntryTag:
    Equatable, ItemListItemTag
{
    case sendTextStyle

    func isEqual(to other: ItemListItemTag) -> Bool {
        guard let other = other as? GhostBaseSettingsEntryTag else {
            return false
        }
        return self == other
    }
}

private func ghostBaseSendStyleAttributedText(
    style: String,
    text: String,
    color: UIColor,
    size: CGFloat
) -> NSAttributedString {
    var attributes: [NSAttributedString.Key: Any] = [
        .font: UIFont.systemFont(ofSize: size),
        .foregroundColor: color
    ]

    switch style {
    case "bold":
        attributes[.font] = UIFont.boldSystemFont(ofSize: size)
    case "italic":
        attributes[.font] = UIFont.italicSystemFont(ofSize: size)
    case "monospace":
        attributes[.font] = UIFont.monospacedSystemFont(
            ofSize: size,
            weight: .regular
        )
    case "strikethrough":
        attributes[.strikethroughStyle] =
            NSUnderlineStyle.single.rawValue
    case "underline":
        attributes[.underlineStyle] =
            NSUnderlineStyle.single.rawValue
    default:
        break
    }

    return NSAttributedString(
        string: text,
        attributes: attributes
    )
}

private func ghostBaseSendTextStyleTitle(
    _ value: String,
    strings: JgrmStrings
) -> String {
    switch value {
    case "bold":
        return strings.sendStyleBold
    case "italic":
        return strings.sendStyleItalic
    case "monospace":
        return strings.sendStyleMonospace
    case "strikethrough":
        return strings.sendStyleStrikethrough
    case "underline":
        return strings.sendStyleUnderline
    case "spoiler":
        return strings.sendStyleSpoiler
    default:
        return strings.sendStyleNormal
    }
}

private final class GhostBaseSendStyleContextSource:
    ContextControllerContentSource
{
    let controller: ViewController
    let navigationController: NavigationController? = nil
    let passthroughTouches: Bool = false

    weak var sourceNode: ASDisplayNode?

    init(
        controller: ViewController,
        sourceNode: ASDisplayNode
    ) {
        self.controller = controller
        self.sourceNode = sourceNode
    }

    func transitionInfo() -> ContextControllerTakeControllerInfo? {
        let sourceNode = self.sourceNode

        return ContextControllerTakeControllerInfo(
            contentAreaInScreenSpace: CGRect(
                origin: CGPoint(),
                size: CGSize(width: 10.0, height: 10.0)
            ),
            sourceNode: { [weak sourceNode] in
                if let sourceNode = sourceNode {
                    return (
                        sourceNode.view,
                        sourceNode.bounds
                    )
                } else {
                    return nil
                }
            }
        )
    }

    func animatedIn() {
    }
}

private func ghostBaseSendStyleMenuItems(
    selected: String,
    strings: JgrmStrings,
    select: @escaping (String) -> Void
) -> [ContextMenuItem] {
    let styles = [
        ("normal", strings.sendStyleNormal),
        ("bold", strings.sendStyleBold),
        ("italic", strings.sendStyleItalic),
        ("monospace", strings.sendStyleMonospace),
        ("strikethrough", strings.sendStyleStrikethrough),
        ("underline", strings.sendStyleUnderline),
        ("spoiler", strings.sendStyleSpoiler)
    ]

    return styles.map { value, title in
        let prefix = value == selected ? "✓ " : ""
        var displayText = prefix + title
        var entities: [MessageTextEntity] = []

        let menuFont: ContextMenuActionItemFont
        switch value {
        case "bold":
            menuFont = .custom(
                font: UIFont.boldSystemFont(ofSize: 17.0),
                height: nil,
                verticalOffset: nil
            )
        case "italic":
            menuFont = .custom(
                font: UIFont.italicSystemFont(ofSize: 17.0),
                height: nil,
                verticalOffset: nil
            )
        case "monospace":
            menuFont = .custom(
                font: UIFont.monospacedSystemFont(
                    ofSize: 17.0,
                    weight: .regular
                ),
                height: nil,
                verticalOffset: nil
            )
        default:
            menuFont = .regular
        }

        let start = (prefix as NSString).length
        let end = start + (title as NSString).length
        let titleRange = start ..< end

        switch value {
        case "bold":
            entities.append(
                MessageTextEntity(range: titleRange, type: .Bold)
            )
        case "italic":
            entities.append(
                MessageTextEntity(range: titleRange, type: .Italic)
            )
        case "monospace":
            entities.append(
                MessageTextEntity(range: titleRange, type: .Code)
            )
        case "strikethrough":
            entities.append(
                MessageTextEntity(
                    range: titleRange,
                    type: .Strikethrough
                )
            )
        case "underline":
            entities.append(
                MessageTextEntity(range: titleRange, type: .Underline)
            )
        case "spoiler":
            let example = strings.jgrm.languageCode.hasPrefix("ru") ? "пример" : "example"
            displayText += "  " + example

            let range = (displayText as NSString).range(
                of: example,
                options: .backwards
            )

            entities.append(
                MessageTextEntity(
                    range: range.location ..< NSMaxRange(range),
                    type: .Spoiler
                )
            )
        default:
            break
        }

        return .action(
            ContextMenuActionItem(
                text: displayText,
                entities: entities,
                textLayout: .singleLine,
                textFont: menuFont,
                icon: { _ in nil },
                action: { _, dismiss in
                    select(value)
                    dismiss(.default)
                }
            )
        )
    }
}

private func jgrmScopedSettingsKey(accountPeerId: Int64, key: String) -> String {
    return "jgrm.account.\(accountPeerId).setting.\(key)"
}

public func jgrmOwnPhoneHidden(accountPeerId: Int64) -> Bool {
    let allowLegacyFallback = UserDefaults.standard.object(forKey: "jgrm.Settings.ActiveProjectionAccount.V176") == nil
    return jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideOwnPhone, defaultValue: false, allowLegacyFallback: allowLegacyFallback)
}

private func jgrmScopedBool(
    accountPeerId: Int64,
    key: String,
    defaultValue: Bool,
    allowLegacyFallback: Bool = false
) -> Bool {
    let scopedKey = jgrmScopedSettingsKey(accountPeerId: accountPeerId, key: key)
    if let value = UserDefaults.standard.object(forKey: scopedKey) as? Bool {
        return value
    }
    return allowLegacyFallback ? ghostBaseBool(key, defaultValue: defaultValue) : defaultValue
}

private func jgrmScopedString(
    accountPeerId: Int64,
    key: String,
    defaultValue: String,
    allowLegacyFallback: Bool = false
) -> String {
    let scopedKey = jgrmScopedSettingsKey(accountPeerId: accountPeerId, key: key)
    if let value = UserDefaults.standard.object(forKey: scopedKey) as? String {
        return value
    }
    return allowLegacyFallback ? ghostBaseString(key, defaultValue: defaultValue) : defaultValue
}

private enum JgrmSettingValue: Equatable {
    case bool(Bool)
    case string(String)

    var object: Any {
        switch self {
        case let .bool(value): return value
        case let .string(value): return value
        }
    }

    func write(to defaults: UserDefaults, key: String) {
        switch self {
        case let .bool(value):
            if JgrmSettingsProjection.writeIfChanged(value, defaults: defaults, key: key) {
                JgrmWave1Instrumentation.add("projectionWrites")
            }
        case let .string(value):
            if JgrmSettingsProjection.writeIfChanged(value, defaults: defaults, key: key) {
                JgrmWave1Instrumentation.add("projectionWrites")
            }
        }
    }
}

// Foundation-only delta helper; extracted verbatim by the macOS regression fixture.
enum JgrmSettingsProjection {
    static func equal(_ lhs: Any?, _ rhs: Any?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case let (lhs as NSObject, rhs as NSObject): return lhs.isEqual(rhs)
        default: return false
        }
    }

    @discardableResult
    static func writeIfChanged(_ value: Any, defaults: UserDefaults, key: String) -> Bool {
        guard !self.equal(defaults.object(forKey: key), value) else { return false }
        defaults.set(value, forKey: key)
        return true
    }
}
// End Foundation-only delta helper.

private func jgrmStateValues(_ state: GhostBaseSettingsState) -> [String: JgrmSettingValue] {
    return [
        JgrmSponsoredContentPolicy.preferenceKey: .bool(state.removeSponsored),
        JgrmDownloadBoostSettings.preferenceKey: .string(state.downloadBoost),
        JgrmDefaultFolderSettings.preferenceKey: .bool(state.unlockDefaultChatFolder),
        JgrmTranslationSettings.preferenceKey: .bool(state.enhancedTranslation),
        GhostBaseKey.profileEnabled: .bool(state.profileEnabled),
        GhostBaseKey.showIds: .bool(state.showIds),
        GhostBaseKey.showDCs: .bool(state.showDCs),
        GhostBaseKey.showRegistration: .bool(state.showRegistration),
        GhostBaseKey.settingsTranslucency: .bool(state.settingsTranslucency),
        GhostBaseKey.glassEnabled: .bool(state.glassEnabled),
        GhostBaseKey.plainGlass: .bool(state.plainGlass),
        GhostBaseKey.oledMode: .bool(state.oledMode),
        GhostBaseKey.wideChannelPosts: .bool(state.wideChannelPosts),
        GhostBaseKey.confirmVoiceSend: .bool(state.confirmVoiceSend),
        GhostBaseKey.confirmRoundVideo: .bool(state.confirmRoundVideo),
        GhostBaseKey.confirmCalls: .bool(state.confirmCalls),
        GhostBaseKey.hidePremiumSection: .bool(state.hidePremiumSection),
        GhostBaseKey.hideDevicesSection: .bool(state.hideDevicesSection),
        GhostBaseKey.hideSavedMessagesSection: .bool(state.hideSavedMessagesSection),
        GhostBaseKey.hideInviteFriendsSection: .bool(state.hideInviteFriendsSection),
        GhostBaseKey.hideProxySponsor: .bool(state.hideProxySponsor),
        GhostBaseKey.hideEmptyStatePromo: .bool(state.hideEmptyStatePromo),
        GhostBaseKey.hideAddToContacts: .bool(state.hideAddToContacts),
        GhostBaseKey.hideGiftOrbits: .bool(state.hideGiftOrbits),
        GhostBaseKey.hideBoost: .bool(state.hideBoost),
        GhostBaseKey.hideTranslateBar: .bool(state.hideTranslateBar),
        GhostBaseKey.hideSupportRows: .bool(state.hideSupportRows),
        GhostBaseKey.hideSuggestions: .bool(state.hideSuggestions),
        GhostBaseKey.doubleTapEdit: .bool(state.doubleTapEdit),
        GhostBaseKey.storiesHidden: .bool(state.storiesHidden),
        GhostBaseKey.hideVoiceButton: .bool(state.hideVoiceButton),
        GhostBaseKey.hidePickerCamera: .bool(state.hidePickerCamera),
        GhostBaseKey.hideCameraSwipe: .bool(state.hideCameraSwipe),
        GhostBaseKey.hideServiceRows: .bool(state.hideServiceRows),
        GhostBaseKey.hideRecentSearch: .bool(state.hideRecentSearch),
        GhostBaseKey.hideGiftsTab: .bool(state.hideGiftsTab),
        GhostBaseKey.hideStoryRing: .bool(state.hideStoryRing),
        GhostBaseKey.hideMentions: .bool(state.hideMentions),
        GhostBaseKey.hideStoryBar: .bool(state.hideStoryBar),
        GhostBaseKey.profileAvatarBlur: .bool(state.profileAvatarBlur),
        GhostBaseKey.profileAnimatedBackground: .bool(state.profileAnimatedBackground),
        GhostBaseKey.profileBlurTint: .bool(state.profileBlurTint),
        GhostBaseKey.profileBlurReduced: .bool(state.profileBlurReduced),
        GhostBaseKey.ghostEnabled: .bool(state.ghostEnabled),
        GhostBaseKey.readMessages: .bool(state.readMessages),
        GhostBaseKey.typingActions: .bool(state.typingActions),
        GhostBaseKey.recordingActions: .bool(state.recordingActions),
        GhostBaseKey.uploadingActions: .bool(state.uploadingActions),
        GhostBaseKey.stickerActivity: .bool(state.stickerActivity),
        GhostBaseKey.gameActivity: .bool(state.gameActivity),
        GhostBaseKey.emojiActivity: .bool(state.emojiActivity),
        GhostBaseKey.presence: .bool(state.presence),
        GhostBaseKey.scheduledSend: .bool(state.scheduledSend),
        GhostBaseKey.saveDeleted: .bool(state.saveDeleted),
        GhostBaseKey.showDeleted: .bool(state.showDeleted),
        GhostBaseKey.saveEditHistory: .bool(state.saveEditHistory),
        GhostBaseKey.showEditHistory: .bool(state.showEditHistory),
        GhostBaseKey.hideBlockedMessages: .bool(state.hideBlockedMessages),
        GhostBaseKey.hideBlockedReactions: .bool(state.hideBlockedReactions),
        ghostBaseSendTextStyleKey: .string(state.sendTextStyle),
        GhostBaseKey.deletedPortableReplies: .bool(state.deletedPortableReplies),
        GhostBaseKey.preserveDeletedMedia: .bool(state.preserveDeletedMedia),
        GhostBaseKey.showRamUnderClock: .bool(state.showRamUnderClock),
        GhostBaseKey.messageSeconds: .bool(state.messageSeconds),
        GhostBaseKey.hideOwnPhone: .bool(state.hideOwnPhone),
        GhostBaseKey.protectedEnabled: .bool(state.protectedEnabled),
        GhostBaseKey.protectedGalleryShare: .bool(state.protectedGalleryShare),
        GhostBaseKey.protectedGallerySave: .bool(state.protectedGallerySave),
        GhostBaseKey.protectedGalleryCopy: .bool(state.protectedGalleryCopy),
        GhostBaseKey.chatSave: .bool(state.chatSave),
        GhostBaseKey.chatCopy: .bool(state.chatCopy),
        GhostBaseKey.chatForward: .bool(state.chatForward),
        GhostBaseKey.allowScreenshots: .bool(state.allowScreenshots),
        GhostBaseKey.allowScreenRecording: .bool(state.allowScreenRecording),
        GhostBaseKey.oneTimeScreenshots: .bool(state.oneTimeScreenshots),
        GhostBaseKey.oneTimeScreenRecording: .bool(state.oneTimeScreenRecording),
        GhostBaseKey.oneTimeSave: .bool(state.oneTimeSave),
        GhostBaseKey.storySave: .bool(state.storySave),
        GhostBaseKey.localGramEnabled: .bool(state.localGramEnabled),
        GhostBaseKey.localGramAmount: .string(state.localGramAmount),
        GhostBaseKey.localStarsEnabled: .bool(state.localStarsEnabled),
        GhostBaseKey.localStarsAmount: .string(state.localStarsAmount),
        GhostBaseKey.localStarsBaseAmount: .string(state.localStarsBaseAmount)
    ]
}

// Foundation-only Ghost compatibility projection; scoped children stay raw.
private enum JgrmGhostCompatibilityProjection {
    static func values(masterEnabled: Bool, configured: [String: Bool]) -> [String: Bool] {
        return configured.mapValues { masterEnabled && $0 }
    }
}

private func jgrmGhostConfiguredFlags(_ state: GhostBaseSettingsState) -> [String: Bool] {
    return [
        GhostBaseKey.readMessages: state.readMessages,
        GhostBaseKey.typingActions: state.typingActions,
        GhostBaseKey.recordingActions: state.recordingActions,
        GhostBaseKey.uploadingActions: state.uploadingActions,
        GhostBaseKey.stickerActivity: state.stickerActivity,
        GhostBaseKey.gameActivity: state.gameActivity,
        GhostBaseKey.emojiActivity: state.emojiActivity,
        GhostBaseKey.presence: state.presence,
        GhostBaseKey.scheduledSend: state.scheduledSend
    ]
}

private func jgrmPersistChangedSettings(
    accountPeerId: Int64,
    previous: GhostBaseSettingsState?,
    current: GhostBaseSettingsState
) {
    let oldValues = previous.map(jgrmStateValues) ?? [:]
    let newValues = jgrmStateValues(current)
    var changes = newValues.filter { oldValues[$0.key] != $0.value }
    let ghostRuntimeValues = JgrmGhostCompatibilityProjection.values(
        masterEnabled: current.ghostEnabled,
        configured: jgrmGhostConfiguredFlags(current)
    )
    if previous == nil || previous?.ghostEnabled != current.ghostEnabled {
        // A master change reprojects every child without changing scoped choices.
        for key in ghostRuntimeValues.keys { changes[key] = newValues[key] }
    }
    guard !changes.isEmpty else { return }
    let defaults = UserDefaults.standard
    var runtimeChangedKeys = Set<String>()
    for (key, value) in changes {
        // Compare each domain before its setter: migration can need only the
        // scoped value, while an account switch can need only the runtime value.
        value.write(to: defaults, key: jgrmScopedSettingsKey(accountPeerId: accountPeerId, key: key))
        let runtimeValue = ghostRuntimeValues[key].map(JgrmSettingValue.bool) ?? value
        if !JgrmSettingsProjection.equal(defaults.object(forKey: key), runtimeValue.object) {
            runtimeChangedKeys.insert(key)
            runtimeValue.write(to: defaults, key: key)
        }
        if key == GhostBaseKey.scheduledSend {
            runtimeValue.write(to: UserDefaults(suiteName: "group.com.jgrm.ios") ?? defaults, key: key)
        }
    }
    // A committed snapshot is immediately ready for the next page. All
    // compatibility values are committed before publication/account handoff;
    // no queued write can later overwrite the next account's projection.
    if changes[JgrmSponsoredContentPolicy.preferenceKey] != nil {
        JgrmSponsoredContentPolicy.update(accountPeerId: accountPeerId, enabled: current.removeSponsored)
    }
    if changes[JgrmDefaultFolderSettings.preferenceKey] != nil {
        JgrmDefaultFolderSettings.update(accountPeerId: accountPeerId, enabled: current.unlockDefaultChatFolder)
    }
    if changes[JgrmTranslationSettings.preferenceKey] != nil {
        JgrmTranslationSettings.update(accountPeerId: accountPeerId, enabled: current.enhancedTranslation)
    }
    if changes[JgrmDownloadBoostSettings.preferenceKey] != nil {
        JgrmDownloadBoostSettings.update(accountPeerId: accountPeerId, rawValue: current.downloadBoost)
    }
    if !runtimeChangedKeys.isDisjoint(with: JgrmHotSettings.keys) {
        JgrmHotSettings.invalidate(changedKeys: runtimeChangedKeys)
        JgrmWave1Instrumentation.add("hotInvalidations")
    }
    let activityKeys: Set<String> = [GhostBaseKey.typingActions, GhostBaseKey.recordingActions,
        GhostBaseKey.uploadingActions, GhostBaseKey.stickerActivity, GhostBaseKey.gameActivity, GhostBaseKey.emojiActivity]
    if !runtimeChangedKeys.isDisjoint(with: activityKeys) {
        JgrmActivityGhostRuntime.invalidate()
    }
    if runtimeChangedKeys.contains(GhostBaseKey.hideBlockedMessages)
        || runtimeChangedKeys.contains(GhostBaseKey.hideBlockedReactions) {
        JgrmBlockedReactionPolicy.notifySettingsChanged()
    }
    let playbackKeys: Set<String> = [GhostBaseKey.settingsTranslucency, GhostBaseKey.glassEnabled,
        GhostBaseKey.profileAnimatedBackground, GhostBaseKey.profileAvatarBlur,
        GhostBaseKey.profileBlurTint, GhostBaseKey.profileBlurReduced, GhostBaseKey.hideOwnPhone]
    let metadataKeys: Set<String> = [GhostBaseKey.profileEnabled, GhostBaseKey.showIds,
        GhostBaseKey.showDCs, GhostBaseKey.showRegistration]
    let metadataChanged = !runtimeChangedKeys.isDisjoint(with: metadataKeys)
    if !runtimeChangedKeys.isDisjoint(with: playbackKeys) || metadataChanged {
        GhostBaseGlassStyle.setProfilePlaybackSettings(
            glassEnabled: current.glassEnabled,
            animatedBackgroundEnabled: current.profileAnimatedBackground,
            avatarBlurInProfile: current.profileAvatarBlur,
            tintEnabled: current.profileBlurTint,
            reducedBlur: current.profileBlurReduced,
            hideOwnPhone: current.hideOwnPhone,
            settingsTranslucencyEnabled: current.settingsTranslucency,
            forceVisualChange: metadataChanged
        )
    }
    if runtimeChangedKeys.contains(GhostBaseKey.showRamUnderClock) {
        NotificationCenter.default.post(name: Notification.Name("GhostBaseRamOverlayPreferenceChanged"), object: nil)
    }
    JgrmGhostModePolicy.shared.reload(accountPeerId: accountPeerId)
}


// Called by the existing account activation lifecycle, and after a committed
// import. Initial migration preserves scoped > legacy > default precedence.
// Once any account has projected, absent values on other accounts use defaults.
public func jgrmActivateAccountSettings(accountPeerId: Int64) {
    let defaults = UserDefaults.standard
    let markerKey = "jgrm.Settings.ActiveProjectionAccount.V176"
    let state = GhostBaseSettingsState.readStored(
        accountPeerId: accountPeerId,
        allowLegacyFallback: defaults.object(forKey: markerKey) == nil
    )
    if JgrmSettingsProjection.writeIfChanged(NSNumber(value: accountPeerId), defaults: defaults, key: markerKey) {
        JgrmWave1Instrumentation.add("projectionWrites")
    }
    jgrmPersistChangedSettings(accountPeerId: accountPeerId, previous: nil, current: state)
    JgrmGhostModePolicy.shared.reload(accountPeerId: accountPeerId)
}

// Import may finish after an account switch. Refresh scoped cache regardless,
// but never replace another active account's compatibility projection.
func jgrmRefreshEffectiveSettingsAfterImport(accountPeerId: Int64) {
    JgrmGhostModePolicy.shared.reload(accountPeerId: accountPeerId)
    let active = UserDefaults.standard.object(forKey: "jgrm.Settings.ActiveProjectionAccount.V176") as? NSNumber
    if active?.int64Value == accountPeerId {
        jgrmActivateAccountSettings(accountPeerId: accountPeerId)
    }
}

// Regression sentinel: bulk defaults enumeration must never return here.


struct GhostBaseSettingsState: Equatable {
    var profileEnabled: Bool
    var showIds: Bool
    var showDCs: Bool
    var showRegistration: Bool
    var settingsTranslucency: Bool
    var glassEnabled: Bool
    var plainGlass: Bool
    var oledMode: Bool
    var wideChannelPosts: Bool
    var confirmVoiceSend: Bool
    var confirmRoundVideo: Bool
    var confirmCalls: Bool
    var hidePremiumSection: Bool
    var hideDevicesSection: Bool
    var hideSavedMessagesSection: Bool
    var hideInviteFriendsSection: Bool
    var hideProxySponsor: Bool
    var hideEmptyStatePromo: Bool
    var hideAddToContacts: Bool
    var hideGiftOrbits: Bool
    var hideBoost: Bool
    var hideTranslateBar: Bool
    var hideSupportRows: Bool
    var hideSuggestions: Bool
    var doubleTapEdit: Bool
    var storiesHidden: Bool
    var hideVoiceButton: Bool
    var hidePickerCamera: Bool
    var hideCameraSwipe: Bool
    var hideServiceRows: Bool
    var hideRecentSearch: Bool
    var hideGiftsTab: Bool
    var hideStoryRing: Bool
    var hideMentions: Bool
    var hideStoryBar: Bool
    var profileAvatarBlur: Bool
    var profileAnimatedBackground: Bool
    var profileBlurTint: Bool
    var profileBlurReduced: Bool

    var ghostEnabled: Bool = true
    var readMessages: Bool
    var typingActions: Bool
    var recordingActions: Bool
    var uploadingActions: Bool
    var stickerActivity: Bool
    var gameActivity: Bool
    var emojiActivity: Bool
    var presence: Bool
    var scheduledSend: Bool

    var saveDeleted: Bool
    var showDeleted: Bool
    var saveEditHistory: Bool
    var showEditHistory: Bool
    var hideBlockedMessages: Bool
    var hideBlockedReactions: Bool
    var removeSponsored: Bool = false
    var downloadBoost: String = "off"
    var unlockDefaultChatFolder: Bool = false
    var enhancedTranslation: Bool = true
    var sendTextStyle: String

    var deletedPortableReplies: Bool
    var preserveDeletedMedia: Bool
    var showRamUnderClock: Bool
    var messageSeconds: Bool
    var hideOwnPhone: Bool

    var protectedEnabled: Bool
    var protectedGalleryShare: Bool
    var protectedGallerySave: Bool
    var protectedGalleryCopy: Bool

    var chatSave: Bool
    var chatCopy: Bool
    var chatForward: Bool
    var allowScreenshots: Bool
    var allowScreenRecording: Bool
    var oneTimeScreenshots: Bool
    var oneTimeScreenRecording: Bool
    var oneTimeSave: Bool
    var storySave: Bool
    var localGramEnabled: Bool
    var localGramAmount: String
    var localStarsEnabled: Bool
    var localStarsAmount: String
    var localStarsBaseAmount: String
    static func load(accountPeerId: Int64) -> GhostBaseSettingsState {
        // Pure read, including when a controller is constructed before activation.
        return self.readStored(accountPeerId: accountPeerId, allowLegacyFallback: false)
    }

    static func readStored(accountPeerId: Int64, allowLegacyFallback: Bool) -> GhostBaseSettingsState {
        return GhostBaseSettingsState(
            profileEnabled: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.profileEnabled, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            showIds: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.showIds, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            showDCs: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.showDCs, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            showRegistration: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.showRegistration, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            settingsTranslucency: UserDefaults.standard.object(forKey: jgrmScopedSettingsKey(accountPeerId: accountPeerId, key: GhostBaseKey.settingsTranslucency)) as? Bool ?? false,
            glassEnabled: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.glassEnabled, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            plainGlass: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.plainGlass, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            oledMode: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.oledMode, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            wideChannelPosts: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.wideChannelPosts, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            confirmVoiceSend: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.confirmVoiceSend, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            confirmRoundVideo: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.confirmRoundVideo, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            confirmCalls: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.confirmCalls, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            hidePremiumSection: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hidePremiumSection, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideDevicesSection: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideDevicesSection, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideSavedMessagesSection: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideSavedMessagesSection, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideInviteFriendsSection: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideInviteFriendsSection, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideProxySponsor: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideProxySponsor, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideEmptyStatePromo: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideEmptyStatePromo, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideAddToContacts: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideAddToContacts, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideGiftOrbits: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideGiftOrbits, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideBoost: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideBoost, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideTranslateBar: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideTranslateBar, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideSupportRows: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideSupportRows, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideSuggestions: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideSuggestions, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            doubleTapEdit: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.doubleTapEdit, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            storiesHidden: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.storiesHidden, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideVoiceButton: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideVoiceButton, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hidePickerCamera: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hidePickerCamera, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideCameraSwipe: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideCameraSwipe, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideServiceRows: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideServiceRows, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideRecentSearch: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideRecentSearch, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideGiftsTab: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideGiftsTab, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideStoryRing: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideStoryRing, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideMentions: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideMentions, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            hideStoryBar: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideStoryBar, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            profileAvatarBlur: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.profileAvatarBlur, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            profileAnimatedBackground: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.profileAnimatedBackground, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            profileBlurTint: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.profileBlurTint, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            profileBlurReduced: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.profileBlurReduced, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            ghostEnabled: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.ghostEnabled, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            readMessages: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.readMessages, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            typingActions: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.typingActions, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            recordingActions: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.recordingActions, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            uploadingActions: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.uploadingActions, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            stickerActivity: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.stickerActivity, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            gameActivity: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.gameActivity, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            emojiActivity: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.emojiActivity, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            presence: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.presence, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            scheduledSend: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.scheduledSend, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            saveDeleted: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.saveDeleted, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            showDeleted: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.showDeleted, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            saveEditHistory: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.saveEditHistory, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            showEditHistory: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.showEditHistory, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            hideBlockedMessages: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideBlockedMessages, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            hideBlockedReactions: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.hideBlockedReactions, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            removeSponsored: JgrmSponsoredContentPolicy.readStoredValue(accountPeerId: accountPeerId),
            downloadBoost: JgrmDownloadBoostSettings.readStoredMode(accountPeerId: accountPeerId).rawValue,
            unlockDefaultChatFolder: UserDefaults.standard.object(forKey: JgrmDefaultFolderSettings.scopedKey(accountPeerId: accountPeerId)) as? Bool ?? false,
            enhancedTranslation: UserDefaults.standard.object(forKey: JgrmTranslationSettings.scopedKey(accountPeerId: accountPeerId)) as? Bool ?? true,
            sendTextStyle: jgrmScopedString(accountPeerId: accountPeerId, key: 
                ghostBaseSendTextStyleKey,
                defaultValue: "normal", allowLegacyFallback: allowLegacyFallback
            ),
            deletedPortableReplies: jgrmScopedBool(accountPeerId: accountPeerId, key: 

                GhostBaseKey.deletedPortableReplies,

                defaultValue: true, allowLegacyFallback: allowLegacyFallback

            ),

            preserveDeletedMedia: jgrmScopedBool(accountPeerId: accountPeerId, key: 

                GhostBaseKey.preserveDeletedMedia,

                defaultValue: true, allowLegacyFallback: allowLegacyFallback

            ),

            showRamUnderClock: jgrmScopedBool(accountPeerId: accountPeerId, key: 

                GhostBaseKey.showRamUnderClock,

                defaultValue: false, allowLegacyFallback: allowLegacyFallback

            ),

            messageSeconds: jgrmScopedBool(accountPeerId: accountPeerId, key: 
                GhostBaseKey.messageSeconds,
                defaultValue: false, allowLegacyFallback: allowLegacyFallback
            ),
            hideOwnPhone: jgrmScopedBool(accountPeerId: accountPeerId, key: 
                GhostBaseKey.hideOwnPhone,
                defaultValue: false, allowLegacyFallback: allowLegacyFallback
            ),
            protectedEnabled: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.protectedEnabled, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            protectedGalleryShare: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.protectedGalleryShare, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            protectedGallerySave: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.protectedGallerySave, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            protectedGalleryCopy: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.protectedGalleryCopy, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            chatSave: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.chatSave, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            chatCopy: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.chatCopy, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            chatForward: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.chatForward, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            allowScreenshots: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.allowScreenshots, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            allowScreenRecording: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.allowScreenRecording, defaultValue: true, allowLegacyFallback: allowLegacyFallback),
            oneTimeScreenshots: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.oneTimeScreenshots, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            oneTimeScreenRecording: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.oneTimeScreenRecording, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            oneTimeSave: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.oneTimeSave, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            storySave: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.storySave, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            localGramEnabled: JgrmLocalGramBalance.enabled(accountPeerId: accountPeerId),
            localGramAmount: JgrmLocalGramBalance.amount(accountPeerId: accountPeerId),
            localStarsEnabled: jgrmScopedBool(accountPeerId: accountPeerId, key: GhostBaseKey.localStarsEnabled, defaultValue: false, allowLegacyFallback: allowLegacyFallback),
            localStarsAmount: jgrmScopedString(accountPeerId: accountPeerId, key: GhostBaseKey.localStarsAmount, defaultValue: "0", allowLegacyFallback: allowLegacyFallback),
            localStarsBaseAmount: jgrmScopedString(accountPeerId: accountPeerId, key: GhostBaseKey.localStarsBaseAmount, defaultValue: "0", allowLegacyFallback: allowLegacyFallback)
        )
    }

    func save(accountPeerId: Int64) {
        jgrmPersistChangedSettings(accountPeerId: accountPeerId, previous: nil, current: self)
    }
}


private func jgrmSettingsMenuIcon(
    _ name: String
) -> UIImage? {
    let background: UInt32

    switch name {
    case "jgrm/NativePremium":
        return PresentationResourcesSettings.premium
    case "Item List/Icons/Gram":
        return PresentationResourcesSettings.ton
    case "Item List/Icons/Brush":
        return PresentationResourcesSettings.yourColor
    case "jgrm/Settings/Airplane":
        background = 0x53606A
    case "Chat/Context Menu/Eye":
        background = 0x4B5064
    case "Chat/Context Menu/MessageBubble":
        background = 0x4B6F83
    case "Premium/CopyProtection/NoForward":
        background = 0x87452F
    case "Item List/Icons/Stories":
        background = 0x6A5C78
    case "Chat/Context Menu/ApplyTheme":
        background = 0x676C43
    case "Chat/Context Menu/FormatCode":
        background = 0x8A6138
    case "Chat/Context Menu/Info":
        background = 0x4B4F54

    default:
        return nil
    }

    return renderSettingsIcon(
        name: name,
        scaleFactor: 1.0,
        backgroundColors: [
            UIColor(
                rgb: background
            )
        ]
    )
}

private enum GhostBaseSettingsPage: Equatable {
    case root
    case dataAndBackup
    case localPremium
    case stars
    case gram
    case home
    case ghostMode
    case messages
    case protectedContent
    case mediaStories
    case appearance
    case debugResearch
    case about

    var title: String {
        switch self {
        case .root:
            return "jgrm"
        case .dataAndBackup:
            return "Data and Backup"
        case .localPremium:
            return "Local Premium"
        case .gram:
            return "GRAM"
        case .stars:
            return "Stars"
        case .home:
            return "Basic Functions"
        case .ghostMode:
            return "Ghost Mode"
        case .messages:
            return "Messages"
        case .protectedContent:
            return "Protected Content"
        case .mediaStories:
            return "Media & Stories"
        case .appearance:
            return "Appearance"
        case .debugResearch:
            return "Debug / Research"
        case .about:
            return "About"
        }
    }


    func localizedTitle(_ strings: JgrmStrings) -> String {
        switch self {
        case .root:
            return strings.settingsTitle
        case .dataAndBackup:
            return strings.dataAndBackup
        case .localPremium:
            return strings.localPremium
        case .gram:
            return strings.gramBalance
        case .stars:
            return strings.starsBalance
        case .home:
            return strings.basicFunctions
        case .ghostMode:
            return strings.ghostMode
        case .messages:
            return strings.messages
        case .protectedContent:
            return strings.protectedContent
        case .mediaStories:
            return strings.mediaAndStories
        case .appearance:
            return strings.interface
        case .debugResearch:
            return strings.debugResearch
        case .about:
            return strings.about
        }
    }
}

private final class GhostBaseSettingsArguments {
    let context: AccountContext
    let openAboutChannel: (EnginePeer) -> Void
    let runResearchAction: (String) -> Void
    let updateBool: (String, Bool) -> Void
    let openPage: (GhostBaseSettingsPage) -> Void
    let openDownloadBoost: () -> Void
    let openSendTextStyle: () -> Void
    // Jgrm native inline disclosure v1 — SettingsUI
    let toggleInlineDisclosure: (String) -> Void
    let presentPreviewController: (ViewController) -> Void

    init(
        context: AccountContext,
        openAboutChannel: @escaping (EnginePeer) -> Void,
        runResearchAction: @escaping (String) -> Void,
        updateBool: @escaping (String, Bool) -> Void,
        openPage: @escaping (GhostBaseSettingsPage) -> Void,
        openDownloadBoost: @escaping () -> Void,
        openSendTextStyle: @escaping () -> Void,
        toggleInlineDisclosure: @escaping (String) -> Void,
        presentPreviewController: @escaping (ViewController) -> Void
    ) {
        self.context = context
        self.openAboutChannel = openAboutChannel
        self.runResearchAction = runResearchAction
        self.updateBool = updateBool
        self.openPage = openPage
        self.openDownloadBoost = openDownloadBoost
        self.openSendTextStyle = openSendTextStyle
        self.toggleInlineDisclosure = toggleInlineDisclosure
        self.presentPreviewController = presentPreviewController
    }
}

private enum GhostBaseSettingsSection: Int32 {
    case profileMetrics
    case ghostMode
    case protectedContent
    case stars
    case debug
    case footer
}

// Shared visual contract used by every internal Jgrm destination.
private func JgrmSettingsSectionHeaderItem(
    presentationData: ItemListPresentationData,
    text: String,
    sectionId: ItemListSectionId
) -> ListViewItem {
    return ItemListSectionHeaderItem(
        presentationData: presentationData,
        text: text.uppercased(),
        sectionId: sectionId
    )
}

private func JgrmSettingsStatusItem(
    presentationData: ItemListPresentationData,
    text: String,
    sectionId: ItemListSectionId
) -> ListViewItem {
    return ItemListTextItem(
        presentationData: presentationData,
        text: .plain(text),
        sectionId: sectionId
    )
}



// The Appearance preview is a view-layer surface: it must redraw when the OLED
// or the plain-glass switch changes. The notifications bump this counter and
// the preview row carries it as its update token, so the list diffs the row and
// rebuilds it with the new theme instead of leaving the old render in place.
private let jgrmPreviewStyleTokenLock = NSLock()
private var jgrmPreviewStyleTokenValue: Int32 = 0
private func jgrmPreviewStyleToken() -> Int32 {
    jgrmPreviewStyleTokenLock.lock()
    defer { jgrmPreviewStyleTokenLock.unlock() }
    return jgrmPreviewStyleTokenValue
}
private func jgrmInvalidatePreviewStyle() {
    jgrmPreviewStyleTokenLock.lock()
    jgrmPreviewStyleTokenValue = jgrmPreviewStyleTokenValue &+ 1
    jgrmPreviewStyleTokenLock.unlock()
}

private func jgrmRoundVideoBitrateKbps() -> Int {
    let stored = UserDefaults.standard.object(forKey: "jgrm.RoundVideo.BitrateKbps") as? Int ?? 1200
    return min(20000, max(200, stored))
}
private func jgrmAppFontRowTitle(strings: JgrmStrings) -> String {
    let ru = strings.jgrm.languageCode.hasPrefix("ru")
    let name = JgrmAppFont.family ?? (ru ? "Системный" : "System")
    return ru ? "Шрифт: \(name)" : "Font: \(name)"
}
private let jgrmTelemetryEnabledKey = "jgrm.telemetry.anonymous.enabled"
private func jgrmTelemetryEnabled() -> Bool {
    let defaults = UserDefaults.standard
    return defaults.object(forKey: jgrmTelemetryEnabledKey) == nil ? true : defaults.bool(forKey: jgrmTelemetryEnabledKey)
}
private func jgrmSetTelemetryEnabled(_ enabled: Bool) {
    // Close the app transport gate synchronously before making OFF visible.
    // The subsequent notification owns asynchronous local queue cleanup.
    if !enabled {
        NotificationCenter.default.post(name: Notification.Name("JgrmTelemetryPreferenceWillDisable"), object: nil)
    }
    UserDefaults.standard.set(enabled, forKey: jgrmTelemetryEnabledKey)
    NotificationCenter.default.post(name: Notification.Name("JgrmTelemetryPreferenceChanged"), object: nil)
}

private enum GhostBaseSettingsEntry: ItemListNodeEntry {
    case messagesPreview(Int32, Bool, Bool, Bool, Bool, Int32)
    case mediaAnimation(Int32)
    case aboutIdentity(Int32)
    case aboutValue(Int32, Int32, String, String)
    case telemetryToggle(Int32, Int32, String, Bool)
    case header(Int32, String)
    case toggle(Int32, Int32, String, String, Bool, enabled: Bool = true)
    case inlineToggle(Int32, Int32, String, String, Bool, Bool)
    case ghostDisclosure(Int32, Int32, String, Bool?, Bool)
    case input(Int32, Int32, String, String, String)
    case disclosure(Int32, Int32, String, String, GhostBaseSettingsPage)
    case valueDisclosure(Int32, Int32, String, String, String?, GhostBaseSettingsPage)
    case downloadBoost(Int32, Int32, String, enabled: Bool = true)
    case selector(Int32, Int32, String, String)
    case stylePreview(Int32, Int32, String)
    case aboutChannel(Int32, Int32, String, EnginePeer?, String, Bool)
    case researchAction(Int32, Int32, String, String)
    case researchInfo(Int32, Int32, String)
    case info(Int32, String)

    var section: ItemListSectionId {
        switch self {
        case let .messagesPreview(section, _, _, _, _, _): return section
        case let .mediaAnimation(section): return section
        case let .aboutIdentity(section): return section
        case let .header(section, _):
            return section
        case let .aboutValue(section, _, _, _):
            return section
        case let .telemetryToggle(section, _, _, _):
            return section
        case let .toggle(section, _, _, _, _, _):
            return section
        case let .ghostDisclosure(section, _, _, _, _):
            return section
        case let .inlineToggle(section, _, _, _, _, _):
            return section
        case let .input(section, _, _, _, _):
            return section
        case let .disclosure(section, _, _, _, _):
            return section
        case let .valueDisclosure(section, _, _, _, _, _):
            return section
        case let .downloadBoost(section, _, _, _):
            return section
        case let .selector(section, _, _, _):
            return section
        case let .stylePreview(section, _, _):
            return section
        case let .aboutChannel(section, _, _, _, _, _):
            return section
        case let .researchAction(section, _, _, _):
            return section
        case let .researchInfo(section, _, _):
            return section
        case let .info(section, _):
            return section
        }
    }

    var stableId: Int32 {
        switch self {
        case let .messagesPreview(section, _, _, _, showingHistory, _): return section * 1000 + (showingHistory ? 3 : 1)
        case let .mediaAnimation(section): return section * 1000 - 1
        case let .aboutIdentity(section): return section * 1000 - 1
        case let .header(section, _):
            return section * 1000
        case let .aboutValue(section, index, _, _):
            return section * 1000 + index
        case let .telemetryToggle(section, index, _, _):
            return section * 1000 + index
        case let .toggle(section, index, _, _, _, _):
            return section * 1000 + index
        case let .ghostDisclosure(section, index, _, _, _):
            return section * 1000 + index
        case let .inlineToggle(section, index, _, _, _, _):
            return section * 1000 + index
        case let .input(section, index, _, _, _):
            return section * 1000 + index
        case let .disclosure(section, index, _, _, _):
            return section * 1000 + index
        case let .valueDisclosure(section, index, _, _, _, _):
            return section * 1000 + index
        case let .downloadBoost(section, index, _, _):
            return section * 1000 + index
        case let .selector(section, index, _, _):
            return section * 1000 + index
        case let .stylePreview(section, index, _):
            return section * 1000 + index
        case let .aboutChannel(section, index, _, _, _, _):
            return section * 1000 + index
        case let .researchAction(section, index, _, _):
            return section * 1000 + index
        case let .researchInfo(section, index, _):
            return section * 1000 + index
        case let .info(section, _):
            return section * 1000 + 999
        }
    }

    static func ==(lhs: GhostBaseSettingsEntry, rhs: GhostBaseSettingsEntry) -> Bool {
        switch lhs {
        case let .messagesPreview(section, deleted, edited, portable, showingHistory, styleToken):
            if case let .messagesPreview(otherSection, otherDeleted, otherEdited, otherPortable, otherHistory, otherStyleToken) = rhs {
                return section == otherSection && deleted == otherDeleted && edited == otherEdited && portable == otherPortable && showingHistory == otherHistory && styleToken == otherStyleToken
            }
            return false
        case let .mediaAnimation(section):
            if case let .mediaAnimation(otherSection) = rhs { return section == otherSection }
            return false
        case let .aboutIdentity(section):
            if case let .aboutIdentity(otherSection) = rhs { return section == otherSection }
            return false
        case let .header(ls, lt):
            if case let .header(rs, rt) = rhs {
                return ls == rs && lt == rt
            }
            return false
        case let .aboutValue(ls, li, lt, lv):
            if case let .aboutValue(rs, ri, rt, rv) = rhs {
                return ls == rs && li == ri && lt == rt && lv == rv
            }
            return false
        case let .telemetryToggle(ls, li, lt, lv):
            if case let .telemetryToggle(rs, ri, rt, rv) = rhs {
                return ls == rs && li == ri && lt == rt && lv == rv
            }
            return false
        case let .ghostDisclosure(ls, li, lt, lx, le):
            if case let .ghostDisclosure(rs, ri, rt, rx, re) = rhs {
                return ls == rs && li == ri && lt == rt && lx == rx && le == re
            }
            return false
        case let .inlineToggle(ls, li, lk, lt, lv, lx):
            if case let .inlineToggle(rs, ri, rk, rt, rv, rx) = rhs {
                return ls == rs && li == ri && lk == rk && lt == rt && lv == rv && lx == rx
            }
            return false
        case let .toggle(ls, li, lk, lt, lv, le):
            if case let .toggle(rs, ri, rk, rt, rv, re) = rhs {
                return ls == rs && li == ri && lk == rk && lt == rt && lv == rv && le == re
            }
            return false
        case let .input(ls, li, lk, lt, lv):
            if case let .input(rs, ri, rk, rt, rv) = rhs {
                return ls == rs && li == ri && lk == rk && lt == rt && lv == rv
            } else {
                return false
            }
        case let .disclosure(ls, li, lt, lIcon, lPage):
            if case let .disclosure(rs, ri, rt, rIcon, rPage) = rhs {
                return ls == rs
                    && li == ri
                    && lt == rt
                    && lIcon == rIcon
                    && lPage.title == rPage.title
            }
            return false
        case let .downloadBoost(ls, li, lv, le):
            if case let .downloadBoost(rs, ri, rv, re) = rhs { return ls == rs && li == ri && lv == rv && le == re }
            return false
        case let .selector(ls, li, lt, lv):
            if case let .selector(rs, ri, rt, rv) = rhs {
                return ls == rs && li == ri
                    && lt == rt && lv == rv
            }
            return false
        case let .stylePreview(ls, li, lv):
            if case let .stylePreview(rs, ri, rv) = rhs {
                return ls == rs && li == ri && lv == rv
            }
            return false
        case let .aboutChannel(ls, li, lt, lp, lv, ll):
            if case let .aboutChannel(rs, ri, rt, rp, rv, rl) = rhs {
                return ls == rs && li == ri && lt == rt
                    && lp == rp && lv == rv && ll == rl
            }
            return false
        case let .researchAction(ls, li, lt, la):
            if case let .researchAction(rs, ri, rt, ra) = rhs {
                return ls == rs && li == ri && lt == rt && la == ra
            }
            return false
        case let .researchInfo(ls, li, lt):
            if case let .researchInfo(rs, ri, rt) = rhs {
                return ls == rs && li == ri && lt == rt
            }
            return false
        case let .valueDisclosure(ls, li, lt, lv, lIcon, lPage):
            if case let .valueDisclosure(rs, ri, rt, rv, rIcon, rPage) = rhs {
                return ls == rs && li == ri && lt == rt && lv == rv
                    && lIcon == rIcon && lPage.title == rPage.title
            }
            return false
        case let .info(ls, lt):
            if case let .info(rs, rt) = rhs {
                return ls == rs && lt == rt
            }
            return false
        }
    }

    static func <(lhs: GhostBaseSettingsEntry, rhs: GhostBaseSettingsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! GhostBaseSettingsArguments

        switch self {
        case let .messagesPreview(_, deleted, edited, portable, showingHistory, _):
            return JgrmMessagesPreviewItem(context: arguments.context, presentationData: arguments.context.sharedContext.currentPresentationData.with { $0 }.withUpdated(theme: presentationData.theme), showDeleted: deleted, showEditHistory: edited, portableReply: portable, sectionId: self.section, presentController: arguments.presentPreviewController, showingHistory: showingHistory, openHistory: { arguments.toggleInlineDisclosure("messages.history") })
        case .aboutIdentity:
            return JgrmAboutSettingsHeaderItem(theme: presentationData.theme, strings: presentationData.strings, sectionId: self.section)
        case .mediaAnimation:
            return ChatListFilterSettingsHeaderItem(context: arguments.context, theme: presentationData.theme, text: "", animation: .autoRemove, sectionId: self.section)
        case let .header(_, text):
            return JgrmSettingsSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)

        case let .input(_, _, _, title, text):
            return ItemListSingleLineInputItem(
                presentationData: presentationData,
                title: NSAttributedString(string: title, textColor: presentationData.theme.list.itemPrimaryTextColor),
                text: text,
                placeholder: "0",
                type: .regular(capitalization: false, autocorrection: false),
                returnKeyType: .done,
                alignment: .right,
                spacing: 16.0,
                clearType: .onFocus,
                maxLength: 20,
                selectAllOnFocus: true,
                sectionId: self.section,
                // dedicated Stars editor keeps a local draft and commits on Save.
                textUpdated: { _ in },
                shouldUpdateText: { updatedText in
                    return ghostBaseIsValidStarsAmountInput(updatedText)
                },
                action: {}
            )

        case let .aboutValue(_, _, title, value):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                attributedTitle: NSAttributedString(string: title, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: presentationData.theme.list.itemPrimaryTextColor),
                label: value,
                labelStyle: .multilineDetailText,
                sectionId: self.section,
                style: .blocks,
                disclosureStyle: .none,
                action: nil
            )

        case let .telemetryToggle(_, _, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                value: value,
                maximumNumberOfLines: 0,
                sectionId: self.section,
                style: .blocks,
                updated: { enabled in
                    jgrmSetTelemetryEnabled(enabled)
                },
                action: { jgrmSetTelemetryEnabled(!value) }
            )

        case let .ghostDisclosure(_, _, title, expanded, enabled):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                attributedTitle: NSAttributedString(string: title, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: enabled ? presentationData.theme.list.itemPrimaryTextColor : presentationData.theme.list.itemDisabledTextColor),
                enabled: enabled,
                label: "",
                sectionId: self.section,
                style: .blocks,
                action: {
                    guard enabled else { return }
                    if expanded != nil {
                        arguments.toggleInlineDisclosure("settings2.ghostOtherActions")
                    } else {
                        arguments.runResearchAction("settings2GhostExceptions")
                    }
                },
                inlineDisclosureExpanded: expanded
            )
        case let .inlineToggle(_, _, key, title, value, expanded):
            let isRussian = presentationData.strings.jgrm.languageCode.hasPrefix("ru")
            return ItemListSwitchItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                value: value,
                maximumNumberOfLines: 0,
                sectionId: self.section,
                style: .blocks,
                updated: { newValue in arguments.updateBool(key, newValue) },
                action: { arguments.updateBool(key, !value) },
                inlineDisclosureExpanded: expanded,
                inlineDisclosureAction: { arguments.toggleInlineDisclosure(key) },
                inlineDisclosureAccessibilityLabel: expanded
                    ? (isRussian ? "Свернуть параметры" : "Collapse options")
                    : (isRussian ? "Раскрыть параметры" : "Expand options")
            )
        case let .toggle(_, _, key, title, value, enabled):
            return ItemListSwitchItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                value: value,
                enabled: enabled,
                maximumNumberOfLines: 0,
                sectionId: self.section,
                style: .blocks,
                updated: { updatedValue in
                    guard enabled else { return }
                    arguments.updateBool(key, updatedValue)
                },
                action: { guard enabled else { return }; arguments.updateBool(key, !value) }
            )

        case let .disclosure(_, _, title, iconName, page):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                systemStyle: .glass,
                icon: jgrmSettingsMenuIcon(iconName),
                title: title,
                attributedTitle: NSAttributedString(string: title, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: presentationData.theme.list.itemPrimaryTextColor),
                label: "",
                labelStyle: .text,
                sectionId: self.section,
                style: .blocks,
                disclosureStyle: .arrow,
                action: {
                    arguments.openPage(page)
                }
            )

        case let .downloadBoost(_, _, value, enabled):
            let strings = presentationData.strings.jgrm
            let label = value == "maximum" ? strings.downloadBoostMaximum : (value == "medium" ? strings.downloadBoostMedium : strings.downloadBoostOff)
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: strings.downloadBoost, attributedTitle: NSAttributedString(string: strings.downloadBoost, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: enabled ? presentationData.theme.list.itemPrimaryTextColor : presentationData.theme.list.itemDisabledTextColor), enabled: enabled, label: label, labelStyle: .multilineDetailText, sectionId: self.section, style: .blocks, disclosureStyle: .arrow, action: { arguments.openDownloadBoost() })

        case let .selector(_, _, title, value):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                attributedTitle: NSAttributedString(string: title, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: presentationData.theme.list.itemPrimaryTextColor),
                label: "",
                attributedLabel: ghostBaseSendStyleAttributedText(
                    style: value == "spoiler" ? "normal" : value,
                    text: ghostBaseSendTextStyleTitle(
                    value,
                    strings: presentationData.strings.jgrm
                ),
                    color: presentationData.theme.list.itemSecondaryTextColor,
                    size: 15.0
                ),
                labelStyle: .text,
                sectionId: self.section,
                style: .blocks,
                disclosureStyle: .arrow,
                action: {
                    arguments.openSendTextStyle()
                },
                tag: GhostBaseSettingsEntryTag.sendTextStyle
            )

        case let .stylePreview(_, _, value):
            let line = NSMutableAttributedString(
                string: presentationData.strings.jgrm.sendStyleExamplePrefix,
                attributes: [
                    .font: UIFont.systemFont(ofSize: 15.0),
                    .foregroundColor:
                        presentationData.theme.list.itemPrimaryTextColor
                ]
            )

            line.append(
                ghostBaseSendStyleAttributedText(
                    style: value,
                    text: presentationData.strings.jgrm.sendStyleExampleBody,
                    color: presentationData.theme.list.itemPrimaryTextColor,
                    size: 15.0
                )
            )

            return ItemListDisclosureItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: "",
                attributedTitle: line,
                label: "",
                labelStyle: .text,
                sectionId: self.section,
                style: .blocks,
                disclosureStyle: .none,
                action: nil
            )

        case let .aboutChannel(_, _, title, peer, preview, _):
            if let peer {
                return ItemListPeerItem(
                    presentationData: presentationData,
                    systemStyle: .glass,
                    dateTimeFormat: PresentationDateTimeFormat(),
                    nameDisplayOrder: .firstLast,
                    context: arguments.context,
                    peer: peer,
                    height: .peerList,
                    aliasHandling: .standard,
                    nameStyle: .plain,
                    presence: nil,
                    text: .text(preview, .secondary),
                    label: .none,
                    editing: ItemListPeerItemEditing(
                        editable: false,
                        editing: false,
                        revealed: false
                    ),
                    switchValue: nil,
                    enabled: true,
                    selectable: true,
                    sectionId: self.section,
                    action: {
                        arguments.openAboutChannel(peer)
                    },
                    setPeerIdWithRevealedOptions: { _, _ in },
                    removePeer: { _ in }
                )
            } else {
                return ItemListDisclosureItem(
                    presentationData: presentationData,
                    systemStyle: .glass,
                    title: title,
                    label: preview,
                    labelStyle: .text,
                    sectionId: self.section,
                    style: .blocks,
                    disclosureStyle: .none,
                    action: nil
                )
            }

        case let .researchAction(_, _, title, actionId):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                attributedTitle: NSAttributedString(string: title, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: presentationData.theme.list.itemPrimaryTextColor),
                label: "",
                labelStyle: .text,
                sectionId: self.section,
                style: .blocks,
                disclosureStyle: (actionId.hasPrefix("https://") || actionId == "appFontPicker") ? .arrow : .none,
                action: {
                    arguments.runResearchAction(actionId)
                }
            )

        case let .researchInfo(_, _, text):
            return JgrmSettingsStatusItem(presentationData: presentationData, text: text, sectionId: self.section)

        case let .valueDisclosure(_, _, title, value, iconName, page):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                systemStyle: .glass,
                icon: iconName.flatMap { name in
                    switch name {
                    case "jgrm/NativeStars": return PresentationResourcesSettings.stars
                    case "jgrm/NativeGram": return PresentationResourcesSettings.ton
                    case "jgrm/NativePremium": return PresentationResourcesSettings.premium
                    default: return UIImage(bundleImageName: name)
                    }
                },
                title: title,
                attributedTitle: NSAttributedString(string: title, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: presentationData.theme.list.itemPrimaryTextColor),
                label: value,
                labelStyle: .multilineDetailText,
                sectionId: self.section,
                style: .blocks,
                disclosureStyle: .arrow,
                action: {
                    arguments.openPage(page)
                }
            )

        case let .info(_, text):
            return JgrmSettingsStatusItem(presentationData: presentationData, text: text, sectionId: self.section)
        }
    }
}



private let ghostBaseHiddenGiftItems: [(String, Int64)] = [
    ("New Year Bear", 5956217000635139069),
    ("Christmas Tree", 5922558454332916696),
    ("Valentine Bear", 5800655655995968830),
    ("March 8 Bear", 5866352046986232958),
    ("Valentine Card", 5801108895304779062),
    ("Leprechaun Bear", 5893356958802511476),
    ("April 1 Bear", 5935895822435615975),
    ("Easter Bear", 5969796561943660080),
    ("Builder Bear", 6026193266406327981)
]

private let ghostBaseHiddenGiftsPrefix =
    "jgrm.Research.HiddenGifts."

private struct GhostBaseHiddenGiftFormProbeResult {
    let total: Int64?
    let text: String
}

private func ghostBaseHiddenGiftCheckText(
    _ result: CanSendGiftResult
) -> String {
    switch result {
    case .available:
        return "available"
    case let .unavailable(text, _):
        return text.isEmpty
            ? "unavailable"
            : "unavailable: \(text)"
    case .failed:
        return "failed"
    }
}

private func ghostBaseHiddenGiftPaymentErrorText(
    _ error: BotPaymentFormRequestError
) -> String {
    switch error {
    case .generic:
        return "generic"
    case .alreadyActive:
        return "alreadyActive"
    case .noPaymentNeeded:
        return "noPaymentNeeded"
    case .disallowedStarGift:
        return "disallowedStarGift"
    case let .starGiftResellTooEarly(timeout):
        return "starGiftResellTooEarly(\(timeout))"
    case .starGiftUserLimit:
        return "starGiftUserLimit"
    }
}

private func ghostBaseHiddenGiftDateText(
    _ value: Int32?
) -> String {
    guard let value else {
        return "nil"
    }

    let date = Date(timeIntervalSince1970: TimeInterval(value))
    return "\(value) / \(ISO8601DateFormatter().string(from: date))"
}

private func ghostBaseHiddenGiftCatalogText(
    index: Int,
    gift: StarGift.Gift
) -> String {
    var flags: [String] = []

    if gift.flags.contains(.isBirthdayGift) {
        flags.append("birthday")
    }
    if gift.flags.contains(.requiresPremium) {
        flags.append("requiresPremium")
    }
    if gift.flags.contains(.peerColorAvailable) {
        flags.append("peerColorAvailable")
    }
    if gift.flags.contains(.isAuction) {
        flags.append("auction")
    }

    let availability: String
    if let value = gift.availability {
        availability = """
        remains=\(value.remains)
        total=\(value.total)
        resale=\(value.resale)
        minResaleStars=\(value.minResaleStars.map(String.init) ?? "nil")
        """
    } else {
        availability = "nil"
    }

    let soldOut: String
    if let value = gift.soldOut {
        soldOut = """
        firstSale=\(ghostBaseHiddenGiftDateText(value.firstSale))
        lastSale=\(ghostBaseHiddenGiftDateText(value.lastSale))
        """
    } else {
        soldOut = "nil"
    }

    let perUserLimit: String
    if let value = gift.perUserLimit {
        perUserLimit =
            "remains=\(value.remains), total=\(value.total)"
    } else {
        perUserLimit = "nil"
    }

    let background: String
    if let value = gift.background {
        background = """
        center=\(value.centerColor)
        edge=\(value.edgeColor)
        text=\(value.textColor)
        """
    } else {
        background = "nil"
    }

    return """
    catalog: present
    catalogIndex: \(index)
    title: \(gift.title ?? "nil")
    fileId: \(gift.file.fileId.id)
    fileNamespace: \(gift.file.fileId.namespace)
    price: \(gift.price)
    convertStars: \(gift.convertStars)
    flags: \(flags.isEmpty ? "none" : flags.joined(separator: ","))
    availability:
    \(availability)
    soldOut:
    \(soldOut)
    upgradeStars: \(gift.upgradeStars.map(String.init) ?? "nil")
    upgradeVariantsCount: \(gift.upgradeVariantsCount.map(String.init) ?? "nil")
    releasedBy: \(gift.releasedBy.map { String(describing: $0) } ?? "nil")
    perUserLimit: \(perUserLimit)
    lockedUntilDate: \(ghostBaseHiddenGiftDateText(gift.lockedUntilDate))
    auctionSlug: \(gift.auctionSlug ?? "nil")
    auctionGiftsPerRound: \(gift.auctionGiftsPerRound.map(String.init) ?? "nil")
    auctionStartDate: \(ghostBaseHiddenGiftDateText(gift.auctionStartDate))
    background:
    \(background)
    """
}

private func ghostBaseHiddenGiftsReport() -> String {
    let defaults = UserDefaults.standard

    let status = defaults.string(
        forKey: ghostBaseHiddenGiftsPrefix + "Status"
    ) ?? "not tested"

    let target = defaults.string(
        forKey: ghostBaseHiddenGiftsPrefix + "Target"
    ) ?? "none"

    let updated = defaults.string(
        forKey: ghostBaseHiddenGiftsPrefix + "Updated"
    ) ?? "none"

    let report = defaults.string(
        forKey: ghostBaseHiddenGiftsPrefix + "Report"
    ) ?? "Результатов пока нет."

    return """
    Status: \(status)
    Target: \(target)
    Updated: \(updated)

    \(report)
    """
}


private struct GhostBaseHiddenGiftSendState {
    var giftName: String?
    var giftId: Int64?
    var targetPeerId: EnginePeer.Id?
    var targetLabel: String?
    var hideName: Bool = false
    var firstConfirmed: Bool = false
    var isSending: Bool = false
    var status: String = "Выберите подарок и получателя."
}

private var ghostBaseHiddenGiftSendState =
    GhostBaseHiddenGiftSendState()

private func ghostBaseHiddenGiftSendSummary() -> String {
    let state = ghostBaseHiddenGiftSendState

    let gift: String
    if let giftName = state.giftName,
       let giftId = state.giftId {
        gift = "\(giftName)\nID: \(giftId)"
    } else {
        gift = "не выбран"
    }

    let target =
        state.targetLabel
        ?? "не выбран"

    let anonymity =
        state.hideName
        ? "имя отправителя скрыто"
        : "имя отправителя открыто"

    let confirmation: String
    if state.isSending {
        confirmation = "выполняется платёжный запрос"
    } else if state.firstConfirmed {
        confirmation =
            "первое подтверждение принято; требуется списание"
    } else {
        confirmation = "не подтверждено"
    }

    return """
    Подарок:
    \(gift)

    Получатель:
    \(target)

    Цена:
    строго 50 XTR

    Отправитель:
    \(anonymity)

    Подтверждение:
    \(confirmation)

    Статус:
    \(state.status)
    """
}

private func ghostBaseHiddenGiftSendErrorText(
    _ error: SendBotPaymentFormError
) -> String {
    switch error {
    case .generic:
        return "generic"
    case .precheckoutFailed:
        return "precheckoutFailed"
    case .paymentFailed:
        return "paymentFailed"
    case .alreadyPaid:
        return "alreadyPaid"
    case .starGiftOutOfStock:
        return "starGiftOutOfStock"
    case .disallowedStarGift:
        return "disallowedStarGift"
    case .starGiftUserLimit:
        return "starGiftUserLimit"
    case let .serverProvided(value):
        return "serverProvided: \(value)"
    }
}

private func ghostBaseHiddenGiftSendResultText(
    _ result: SendBotPaymentResult
) -> String {
    switch result {
    case .done:
        return "SUCCESS: подарок отправлен, 50 Stars списаны."
    case let .externalVerificationRequired(url):
        return """
        externalVerificationRequired
        URL не открыт автоматически:
        \(url)
        """
    }
}


private let ghostBaseBotCapabilityPrefix =
    "jgrm.Research.BotCapability."

private func ghostBaseBotCapabilityReport() -> String {
    let defaults = UserDefaults.standard

    let status = defaults.string(
        forKey: ghostBaseBotCapabilityPrefix + "Status"
    ) ?? "not tested"

    let updated = defaults.string(
        forKey: ghostBaseBotCapabilityPrefix + "Updated"
    ) ?? "none"

    let report = defaults.string(
        forKey: ghostBaseBotCapabilityPrefix + "Report"
    ) ?? "Результатов пока нет."

    return """
    Status: \(status)
    Updated: \(updated)

    \(report)
    """
}


private let ghostBaseBotDifferencePrefix =
    "jgrm.Research.BotDifference."

private func ghostBaseBotDifferenceReport() -> String {
    let defaults = UserDefaults.standard

    let status = defaults.string(
        forKey: ghostBaseBotDifferencePrefix + "Status"
    ) ?? "not tested"

    let updated = defaults.string(
        forKey: ghostBaseBotDifferencePrefix + "Updated"
    ) ?? "none"

    let report = defaults.string(
        forKey: ghostBaseBotDifferencePrefix + "Report"
    ) ?? "Результатов пока нет."

    return """
    Status: \(status)
    Updated: \(updated)

    \(report)
    """
}


private func ghostBaseProfileIntel1ScopedPrefix(token: JgrmLegacyProfileHistoryToken) -> String {
    return token.defaultsPrefix + "Research.ProfileIntel1.\(token.accountPeerId)."
}

private func ghostBaseProfileIntelReport(token: JgrmLegacyProfileHistoryToken) -> String {
    guard JgrmLegacyProfileHistoryLifecycle.shared.isCurrent(token) else { return "" }
    let ghostBaseProfileIntelPrefix = ghostBaseProfileIntel1ScopedPrefix(token: token)
    let defaults = UserDefaults.standard

    let target = defaults.string(
        forKey: ghostBaseProfileIntelPrefix + "Target"
    ) ?? "none"

    let status = defaults.string(
        forKey: ghostBaseProfileIntelPrefix + "Status"
    ) ?? "not tested"

    let updated = defaults.string(
        forKey: ghostBaseProfileIntelPrefix + "Updated"
    ) ?? "none"

    let current = defaults.string(
        forKey: ghostBaseProfileIntelPrefix + "Report"
    ) ?? "Результатов пока нет."

    let previousUpdated = defaults.string(
        forKey: ghostBaseProfileIntelPrefix + "PreviousUpdated"
    ) ?? "none"

    let previous = defaults.string(
        forKey: ghostBaseProfileIntelPrefix + "PreviousReport"
    ) ?? "Предыдущего результата нет."

    return """
    Target: \(target)
    Status: \(status)
    Updated: \(updated)

    CURRENT
    \(current)

    PREVIOUS
    Updated: \(previousUpdated)
    \(previous)
    """
}


private func ghostBaseProfileIntel2ScopedPrefix(token: JgrmLegacyProfileHistoryToken) -> String {
    return token.defaultsPrefix + "Research.ProfileIntel2.\(token.accountPeerId)."
}

private func ghostBaseProfileIntel2Report(token: JgrmLegacyProfileHistoryToken) -> String {
    guard JgrmLegacyProfileHistoryLifecycle.shared.isCurrent(token) else { return "" }
    let ghostBaseProfileIntel2Prefix = ghostBaseProfileIntel2ScopedPrefix(token: token)
    let defaults = UserDefaults.standard
    let target = defaults.string(
        forKey: ghostBaseProfileIntel2Prefix + "Target"
    ) ?? "none"
    let status = defaults.string(
        forKey: ghostBaseProfileIntel2Prefix + "Status"
    ) ?? "not tested"
    let updated = defaults.string(
        forKey: ghostBaseProfileIntel2Prefix + "Updated"
    ) ?? "none"
    let report = defaults.string(
        forKey: ghostBaseProfileIntel2Prefix + "Report"
    ) ?? "Снимков пока нет."

    return """
    Target: \(target)
    Status: \(status)
    Updated: \(updated)

    \(report)
    """
}



private enum JgrmAboutChannelState: Equatable {
    case loading
    case available(peer: EnginePeer, preview: String)
    case unavailable
}

// Keep the initial list state ready before appearance. Hidden controllers retain
// their last preview while mapToSignal disposes channel history and polling.
private func jgrmVisibleFeed<T>(visible: Signal<Bool, NoError>, initial: T, source: @escaping () -> Signal<T, NoError>) -> Signal<T, NoError> {
    return .single(initial)
    |> then(visible |> distinctUntilChanged |> mapToSignal { visible -> Signal<T, NoError> in
        return visible ? source() : .never()
    })
}

private func jgrmAboutChannelState(
    context: AccountContext,
    enabled: Bool,
    username: String
) -> Signal<JgrmAboutChannelState, NoError> {
    guard enabled else {
        return .single(.unavailable)
    }

    return context.engine.peers.resolvePeerByName(name: username, referrer: nil)
    |> mapToSignal { result -> Signal<JgrmAboutChannelState, NoError> in
        switch result {
        case .progress:
            return .single(.loading)
        case let .result(peer):
            guard let peer else {
                return .single(.unavailable)
            }

            let history = context.account.postbox
                .aroundMessageHistoryViewForLocation(
                    .peer(peerId: peer.id, threadId: nil),
                    anchor: .upperBound,
                    ignoreMessagesInTimestampRange: nil,
                    ignoreMessageIds: Set(),
                    count: 10,
                    clipHoles: false,
                    fixedCombinedReadStates: nil,
                    topTaggedMessageIdNamespaces: Set(),
                    tag: nil,
                    appendMessagesFromTheSameGroup: false,
                    namespaces: .not(Namespaces.Message.allNonRegular),
                    orderStatistics: []
                )
            let poll: Signal<Void, NoError> = .single(Void())
            |> then(
                context.account.viewTracker.polledChannel(peerId: peer.id)
            )

            return combineLatest(history, poll)
            |> map { viewData, _ -> JgrmAboutChannelState in
                let (view, _, _) = viewData
                let raw = view.entries.last?.message.text ?? ""
                let compact = raw
                    .split(whereSeparator: { $0.isWhitespace })
                    .joined(separator: " ")
                return .available(
                    peer: peer,
                    preview: String(compact.prefix(160))
                )
            }
        }
    }
    |> distinctUntilChanged
}

private let jgrmSettingsDidImportNotification = Notification.Name("JgrmSettingsDidImport")

func jgrmNotifySettingsImported(accountPeerId: Int64) {
    NotificationCenter.default.post(
        name: jgrmSettingsDidImportNotification,
        object: nil,
        userInfo: ["accountPeerId": NSNumber(value: accountPeerId)]
    )
}

private func jgrmSettingsImportRefreshSignal(
    accountPeerId: Int64,
    reload: @escaping () -> Void
) -> Signal<Void, NoError> {
    return Signal { subscriber in
        // Seed combineLatest immediately. The observer itself is retained only
        // by the controller state signal and is removed with that subscription.
        subscriber.putNext(())
        let observer = NotificationCenter.default.addObserver(
            forName: jgrmSettingsDidImportNotification,
            object: nil,
            queue: OperationQueue.main,
            using: { notification in
                guard let rawAccountPeerId = notification.userInfo?["accountPeerId"] as? NSNumber,
                      rawAccountPeerId.int64Value == accountPeerId else {
                    return
                }
                reload()
            }
        )
        return ActionDisposable {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}

private func ghostBaseSettingsEntries(
    state: GhostBaseSettingsState,
    context: AccountContext,
    page: GhostBaseSettingsPage,
    isBotAccount: Bool,
    strings: JgrmStrings,
    aboutChannelState: JgrmAboutChannelState,
    aboutCommunityState: JgrmAboutChannelState,
    inlineExpanded: Set<String>,
    dateTimeFormat: PresentationDateTimeFormat
) -> [GhostBaseSettingsEntry] {
    // A direct route must honor the same capability as the root destination.
    if isBotAccount && page == .ghostMode { return [] }
    var entries: [GhostBaseSettingsEntry] = []

    let ghost = GhostBaseSettingsSection.ghostMode.rawValue
    let protected = GhostBaseSettingsSection.protectedContent.rawValue
    let stars = GhostBaseSettingsSection.stars.rawValue
    let debug = GhostBaseSettingsSection.debug.rawValue
    let footer = GhostBaseSettingsSection.footer.rawValue

    if page == .debugResearch {
        entries.append(.header(debug, strings.researchHiddenGiftsProbe))
        entries.append(.researchAction(
            debug,
            900,
            strings.researchCheckNineGiftsSelf,
            "hiddenGiftsSelf"
        ))
        entries.append(.researchAction(
            debug,
            901,
            strings.researchCheckUserGifts,
            "hiddenGiftsOther"
        ))
        entries.append(.researchInfo(
            debug,
            902,
            ghostBaseHiddenGiftsReport()
        ))
    }

    if page == .debugResearch {
        entries.append(
            .header(
                debug,
                strings.researchHiddenGiftsSend
            )
        )

        entries.append(.researchAction(
            debug,
            920,
            "New Year Bear · ID 5956217000635139069",
            "hiddenGiftSendSelect0"
        ))
        entries.append(.researchAction(
            debug,
            921,
            "Christmas Tree · ID 5922558454332916696",
            "hiddenGiftSendSelect1"
        ))
        entries.append(.researchAction(
            debug,
            922,
            "Valentine Bear · ID 5800655655995968830",
            "hiddenGiftSendSelect2"
        ))
        entries.append(.researchAction(
            debug,
            923,
            "March 8 Bear · ID 5866352046986232958",
            "hiddenGiftSendSelect3"
        ))
        entries.append(.researchAction(
            debug,
            924,
            "Valentine Card · ID 5801108895304779062",
            "hiddenGiftSendSelect4"
        ))
        entries.append(.researchAction(
            debug,
            925,
            "Leprechaun Bear · ID 5893356958802511476",
            "hiddenGiftSendSelect5"
        ))
        entries.append(.researchAction(
            debug,
            926,
            "April 1 Bear · ID 5935895822435615975",
            "hiddenGiftSendSelect6"
        ))
        entries.append(.researchAction(
            debug,
            927,
            "Easter Bear · ID 5969796561943660080",
            "hiddenGiftSendSelect7"
        ))
        entries.append(.researchAction(
            debug,
            928,
            "Builder Bear · ID 6026193266406327981",
            "hiddenGiftSendSelect8"
        ))

        entries.append(.researchAction(
            debug,
            929,
            strings.researchSendToSelf,
            "hiddenGiftSendSelf"
        ))

        entries.append(.researchAction(
            debug,
            930,
            strings.researchSelectAnotherRecipient,
            "hiddenGiftSendRecipient"
        ))

        entries.append(.researchAction(
            debug,
            931,
            ghostBaseHiddenGiftSendState.hideName
                ? strings.researchHideSenderNameOn
                : strings.researchHideSenderNameOff,
            "hiddenGiftSendToggleHideName"
        ))

        if ghostBaseHiddenGiftSendState.giftId != nil,
           ghostBaseHiddenGiftSendState.targetPeerId != nil,
           !ghostBaseHiddenGiftSendState.firstConfirmed,
           !ghostBaseHiddenGiftSendState.isSending {
            entries.append(.researchAction(
                debug,
                932,
                strings.researchConfirmGiftRecipient,
                "hiddenGiftSendConfirm"
            ))
        }

        if ghostBaseHiddenGiftSendState.firstConfirmed,
           !ghostBaseHiddenGiftSendState.isSending {
            entries.append(.researchAction(
                debug,
                933,
                strings.researchPayAndSend,
                "hiddenGiftSendPay"
            ))
        }

        if !ghostBaseHiddenGiftSendState.isSending {
            entries.append(.researchAction(
                debug,
                934,
                strings.researchResetSelection,
                "hiddenGiftSendReset"
            ))
        }

        entries.append(.researchInfo(
            debug,
            935,
            ghostBaseHiddenGiftSendSummary()
        ))
    }

    if page == .debugResearch {
        entries.append(.header(
            debug,
            strings.researchBotCapabilityHeader
        ))
        entries.append(.researchAction(
            debug,
            940,
            strings.researchBotCapability,
            "botCapabilityProbe"
        ))
        entries.append(.researchInfo(
            debug,
            941,
            ghostBaseBotCapabilityReport()
        ))


        entries.append(.researchAction(
            debug,
            942,
            strings.researchBotDifference,
            "botDifferenceProbe"
        ))
        entries.append(.researchInfo(
            debug,
            943,
            ghostBaseBotDifferenceReport()
        ))




    }

    if page == .root {
        // Keep the agreed Telegram-native destination list. Presentation work
        // belongs inside destinations, not in a new root hero card.
        var rootEntries: [GhostBaseSettingsEntry] = [
            .header(0, strings.features),
            .disclosure(0, 1, strings.basicFunctions, "jgrm/Settings/Airplane", .home),
            .disclosure(0, 3, strings.messages, "Chat/Context Menu/MessageBubble", .messages),
            .disclosure(0, 4, strings.protectedContent, "Premium/CopyProtection/NoForward", .protectedContent),
            .disclosure(0, 5, strings.mediaAndStories, "Item List/Icons/Stories", .mediaStories),
            .disclosure(0, 6, strings.interface, "Chat/Context Menu/ApplyTheme", .appearance),
            .disclosure(0, 8, strings.dataAndBackup, "Item List/Icons/Data", .dataAndBackup),
            .disclosure(0, 9, strings.about, "Chat/Context Menu/Info", .about)
        ]
        if !isBotAccount {
            rootEntries.insert(.disclosure(0, 2, strings.ghostMode, "Chat/Context Menu/Eye", .ghostMode), at: 2)
        }
        if jgrmResearchSettingsVisible {
            rootEntries.append(.disclosure(0, 7, strings.debugResearch, "Chat/Context Menu/FormatCode", .debugResearch))
        }
        return rootEntries
    }

    if page == .home {
        let balance = state.localStarsAmount.isEmpty
            ? "0"
            : state.localStarsAmount

        var entries: [GhostBaseSettingsEntry] = [
            .header(0, strings.profileInformation),
            .inlineToggle(0, 1, GhostBaseKey.profileEnabled, strings.showProfileInformation, state.profileEnabled, inlineExpanded.contains(GhostBaseKey.profileEnabled))
        ]
        if inlineExpanded.contains(GhostBaseKey.profileEnabled) {
            entries.append(contentsOf: [
                .toggle(0, 2, GhostBaseKey.showIds, strings.telegramId, state.showIds, enabled: state.profileEnabled),
                .toggle(0, 3, GhostBaseKey.showDCs, strings.jgrm.languageCode.hasPrefix("ru") ? "Дата-центр" : "Data Center", state.showDCs, enabled: state.profileEnabled),
                .toggle(0, 4, GhostBaseKey.showRegistration, strings.registrationDate, state.showRegistration, enabled: state.profileEnabled)
            ])
        }
        entries.append(contentsOf: [
            .header(1, strings.jgrm.languageCode.hasPrefix("ru") ? "Локальные возможности" : "Local Features"),
            .valueDisclosure(1, 50, strings.starsBalance, JgrmLocalBalancePresentation.summary(enabled: state.localStarsEnabled, raw: balance, dateTimeFormat: dateTimeFormat, languageCode: strings.jgrm.languageCode), "jgrm/NativeStars", .stars),
            .valueDisclosure(1, 51, strings.gramBalance, JgrmLocalBalancePresentation.summary(enabled: state.localGramEnabled, raw: state.localGramAmount, dateTimeFormat: dateTimeFormat, languageCode: strings.jgrm.languageCode), "jgrm/NativeGram", .gram),
            .disclosure(1, 52, strings.localPremium, "jgrm/NativePremium", .localPremium),
            .header(2, strings.jgrm.languageCode.hasPrefix("ru") ? "Данные" : "Data"),
            .disclosure(2, 1, strings.jgrm.languageCode.hasPrefix("ru") ? "Хранение и перенос данных" : "Storage and Data Transfer", "Item List/Icons/Data", .dataAndBackup)
        ])
        return entries
    }

    if page == .localPremium {
        let ru = strings.jgrm.languageCode.hasPrefix("ru")
        let masterEnabled = JgrmLocalPremiumPolicy.enabled
        let appearance = context.jgrmLocalAppearance.snapshot
        var result: [GhostBaseSettingsEntry] = [
            .header(0, strings.localPremium),
            .toggle(0, 1, JgrmLocalPremiumPolicy.preferenceKey, ru ? "Включить локальный Premium" : "Enable Local Premium", JgrmLocalPremiumPolicy.enabled),
            .header(1, strings.appearance),
            .toggle(1, 1, JgrmAppIconAccess.preferenceKey, JgrmAppIconAccess.title(languageCode: strings.jgrm.languageCode), JgrmAppIconAccess.storedUnlockEnabled, enabled: masterEnabled),
            .header(2, ru ? "Загрузки" : "Downloads"),
            .downloadBoost(2, 1, state.downloadBoost, enabled: masterEnabled),
            .info(2, strings.downloadBoostHint),
            .header(3, strings.messages),
            .toggle(3, 1, JgrmSponsoredContentPolicy.preferenceKey, strings.removeSponsored, state.removeSponsored, enabled: masterEnabled),
            .toggle(3, 2, JgrmTranslationSettings.preferenceKey, strings.localTranslation, state.enhancedTranslation, enabled: masterEnabled),
            .toggle(3, 3, JgrmLocalPremiumPolicy.savedTagsKey, ru ? "Локальные теги Избранного" : "Local Saved Messages Tags", JgrmLocalPremiumPolicy.storedTagsEnabled(accountPeerId: context.account.peerId.toInt64()), enabled: masterEnabled),
            .info(3, strings.localPremiumScopeHint)
        ]
        if !isBotAccount {
            result.insert(.toggle(1, 2, "jgrm.LocalPremium.EmojiStatus", ru ? "Эмодзи-статусы" : "Emoji Statuses", appearance.settings.emojiEnabled, enabled: masterEnabled), at: 5)
            result.insert(.toggle(1, 3, "jgrm.LocalPremium.ProfileColors", ru ? "Цвета профиля, имени и фоновые эмодзи" : "Profile and name colors, background emoji", appearance.settings.colorsEnabled, enabled: masterEnabled), at: 6)
        }
        return result
    }

    if page == .stars {
        let balance = state.localStarsAmount.isEmpty ? "0" : state.localStarsAmount
        return [
            .header(0, strings.starsBalance),
            .toggle(
                0, 1,
                GhostBaseKey.localStarsEnabled,
                strings.localStarsBalance,
                state.localStarsEnabled
            ),
            .info(0, strings.starsOverrideSummary(state.localStarsEnabled, balance)),
            .header(1, strings.change),
            .input(
                1, 1,
                GhostBaseKey.localStarsAmount,
                strings.starsBalance,
                state.localStarsAmount
            ),
            .info(1, strings.starsEditorHint)
        ]
    }

    if page == .ghostMode {
        let ru = strings.jgrm.languageCode.hasPrefix("ru")
        let expanded = inlineExpanded.contains("settings2.ghostOtherActions")
        var result: [GhostBaseSettingsEntry] = [
            .header(0, strings.ghostMode),
            .toggle(0, 1, GhostBaseKey.ghostEnabled, ru ? "Включить режим призрака" : "Enable Ghost Mode", state.ghostEnabled),
            .header(1, ru ? "Действия" : "Actions"),
            .toggle(1, 1, GhostBaseKey.readMessages, (ru ? "Скрывать прочтение сообщений" : "Hide read receipts"), state.readMessages, enabled: state.ghostEnabled),
            .toggle(1, 2, GhostBaseKey.typingActions, (ru ? "Скрывать набор текста" : "Hide typing"), state.typingActions, enabled: state.ghostEnabled),
            .toggle(1, 3, GhostBaseKey.recordingActions, (ru ? "Скрывать запись голоса и видео" : "Hide voice and video recording"), state.recordingActions, enabled: state.ghostEnabled),
            .toggle(1, 4, GhostBaseKey.uploadingActions, (ru ? "Скрывать загрузку медиа и файлов" : "Hide media and file uploads"), state.uploadingActions, enabled: state.ghostEnabled),
            .ghostDisclosure(1, 5, ru ? "Другие действия" : "Other Actions", expanded, state.ghostEnabled)
        ]
        if expanded {
            result.append(.toggle(1, 6, GhostBaseKey.stickerActivity, (ru ? "Скрывать выбор стикеров" : "Hide sticker activity"), state.stickerActivity, enabled: state.ghostEnabled))
            result.append(.toggle(1, 7, GhostBaseKey.gameActivity, (ru ? "Скрывать игровую активность" : "Hide game activity"), state.gameActivity, enabled: state.ghostEnabled))
            result.append(.toggle(1, 8, GhostBaseKey.emojiActivity, (ru ? "Скрывать действия с эмодзи" : "Hide emoji interactions"), state.emojiActivity, enabled: state.ghostEnabled))
        }
        result.append(contentsOf: [
            .header(2, ru ? "Присутствие" : "Presence"),
            .toggle(2, 1, GhostBaseKey.presence, strings.hideOnline, state.presence, enabled: state.ghostEnabled),
            .header(3, ru ? "Отправка" : "Sending"),
            .toggle(3, 1, GhostBaseKey.scheduledSend, strings.scheduledSend, state.scheduledSend, enabled: state.ghostEnabled),
            .info(3, ru ? "Текст отправляется через 13 секунд, а медиа — с небольшой задержкой в зависимости от загрузки. Так отправка меньше раскрывает ваше присутствие." : "Text is sent after 13 seconds; media has a short delay that depends on its upload. This helps keep your presence private while sending."),
            .header(4, ru ? "Исключения" : "Exceptions"),
            .ghostDisclosure(4, 1, ru ? "Исключения" : "Exceptions", nil, state.ghostEnabled)
        ])
        if !JgrmGhostModePolicy.shared.isReady(accountPeerId: context.account.peerId.toInt64()) {
            result.insert(.info(0, ru ? "Настройки режима призрака не готовы или повреждены. Действия могут отправляться как обычно в Telegram; проверьте настройки." : "Ghost Mode settings are unavailable or invalid. Actions may be sent as in Telegram; check your settings."), at: 2)
        }
        return result
    }

    if page == .messages {
        let ru = strings.jgrm.languageCode.hasPrefix("ru")
        let retainExcluded = JgrmRetentionRuntime.configuration(accountPeerId: context.account.peerId.toInt64()).accountPolicy.retainExcludedChats
        let showingHistory = state.showEditHistory && inlineExpanded.contains("messages.history")
        var preview: [GhostBaseSettingsEntry] = [
            .header(0, showingHistory ? strings.messageHistory : (ru ? "Пример сообщений" : "Message Preview"))
        ]
        preview.append(.messagesPreview(0, state.showDeleted, state.showEditHistory, state.deletedPortableReplies, showingHistory, jgrmPreviewStyleToken()))
        if !showingHistory {
            preview.append(.info(0, ru ? "Удерживайте изменённое сообщение, чтобы открыть историю изменений." : "Touch and hold the edited message to open its edit history."))
        }
        return preview + [
            .header(1, strings.deletedMessages),
            .toggle(1, 1, GhostBaseKey.saveDeleted, strings.saveDeletedMessages, state.saveDeleted),
            .toggle(1, 2, GhostBaseKey.showDeleted, ru ? strings.showDeletedMessages : strings.deletedMessages, state.showDeleted),
            .toggle(1, 3, GhostBaseKey.preserveDeletedMedia, strings.saveDeletedMedia, state.preserveDeletedMedia),
            .info(1, strings.savedDataHint),
            .header(2, strings.editHistory),
            .toggle(2, 1, GhostBaseKey.saveEditHistory, strings.saveEditHistory, state.saveEditHistory),
            .toggle(2, 2, GhostBaseKey.showEditHistory, strings.editHistory, state.showEditHistory),
            .header(3, strings.textSending),
            .selector(3, 1, strings.sendStyle, state.sendTextStyle),
            .info(3, strings.sendStyleHint),
            .header(4, strings.deletedReplies),
            .toggle(4, 1, GhostBaseKey.deletedPortableReplies, strings.portableReply, state.deletedPortableReplies),
            .info(4, strings.portableReplyHint),
            .header(5, ru ? "Чаты" : "Chats"),
            .toggle(5, 1, "settings2.retainedChats", ru ? "Оставлять чаты после исключения" : "Keep Chats After Removal", retainExcluded),
            .header(7, ru ? "Жесты" : "Gestures"),
            .toggle(7, 1, GhostBaseKey.doubleTapEdit, ru ? "Двойной тап — изменение своего сообщения" : "Double tap edits your message", state.doubleTapEdit),
            .header(8, ru ? "Интерфейс" : "Interface"),
            .toggle(8, 1, GhostBaseKey.storiesHidden, ru ? "Скрыть истории" : "Hide Stories", state.storiesHidden),
            .toggle(8, 2, GhostBaseKey.hideVoiceButton, ru ? "Убрать кнопку записи голосовых" : "Hide the voice recording button", state.hideVoiceButton),
            .toggle(8, 3, GhostBaseKey.hidePickerCamera, ru ? "Убрать камеру в выборе фото" : "Hide the camera in the photo picker", state.hidePickerCamera),
            .toggle(8, 4, GhostBaseKey.hideCameraSwipe, ru ? "Убрать свайп камеры в списке чатов" : "Hide the chat-list camera swipe", state.hideCameraSwipe),
            .toggle(8, 5, GhostBaseKey.wideChannelPosts, ru ? "Широкие посты в каналах" : "Wide posts in channels", state.wideChannelPosts),
            .header(10, ru ? "Подтверждения" : "Confirmations"),
            .toggle(10, 1, GhostBaseKey.confirmVoiceSend, ru ? "Спрашивать перед отправкой голосового" : "Ask before sending a voice message", state.confirmVoiceSend),
            .toggle(10, 2, GhostBaseKey.confirmRoundVideo, ru ? "Спрашивать перед отправкой кружка" : "Ask before sending a video message", state.confirmRoundVideo),
            .toggle(10, 3, GhostBaseKey.confirmCalls, ru ? "Спрашивать перед звонком" : "Ask before calling", state.confirmCalls),
            .header(11, ru ? "Меню настроек" : "Settings Menu"),
            .toggle(11, 1, GhostBaseKey.hidePremiumSection, ru ? "Скрыть Premium и Stars" : "Hide Premium and Stars", state.hidePremiumSection),
            .toggle(11, 2, GhostBaseKey.hideDevicesSection, ru ? "Скрыть устройства" : "Hide Devices", state.hideDevicesSection),
            .toggle(11, 3, GhostBaseKey.hideSavedMessagesSection, ru ? "Скрыть «Избранное»" : "Hide Saved Messages", state.hideSavedMessagesSection),
            .toggle(11, 4, GhostBaseKey.hideInviteFriendsSection, ru ? "Скрыть «Пригласить друзей»" : "Hide Invite Friends", state.hideInviteFriendsSection),
            .header(12, ru ? "Скрыть лишнее" : "Hide Extras"),
            .toggle(12, 1, GhostBaseKey.hideProxySponsor, ru ? "Скрыть спонсора прокси" : "Hide the proxy sponsor", state.hideProxySponsor),
            .toggle(12, 2, GhostBaseKey.hideEmptyStatePromo, ru ? "Скрыть заглушку пустого списка чатов" : "Hide the empty chat list promo", state.hideEmptyStatePromo),
            .toggle(12, 3, GhostBaseKey.hideAddToContacts, ru ? "Скрыть «Добавить в контакты» в профиле" : "Hide Add to Contacts on profiles", state.hideAddToContacts),
            .toggle(12, 4, GhostBaseKey.hideGiftOrbits, ru ? "Скрыть подарки вокруг аватара" : "Hide gift orbits around the avatar", state.hideGiftOrbits),
            .toggle(12, 5, GhostBaseKey.hideBoost, ru ? "Скрыть бусты каналов" : "Hide channel boosts", state.hideBoost),
            .toggle(12, 6, GhostBaseKey.hideTranslateBar, ru ? "Скрыть панель перевода в чате" : "Hide the in-chat translation bar", state.hideTranslateBar),
            .toggle(12, 7, GhostBaseKey.hideSupportRows, ru ? "Скрыть «Помощь» и советы в настройках" : "Hide Help and tips in Settings", state.hideSupportRows),
            .toggle(12, 8, GhostBaseKey.hideSuggestions, ru ? "Скрыть карточку-подсказку в настройках" : "Hide the Settings suggestion card", state.hideSuggestions),
            .header(13, ru ? "Скрыть лишнее ещё" : "Hide More"),
            .toggle(13, 1, GhostBaseKey.hideServiceRows, ru ? "Скрыть сервисные строки «Premium»/«Stars»" : "Hide the Premium/Stars rows in the chat list", state.hideServiceRows),
            .toggle(13, 2, GhostBaseKey.hideRecentSearch, ru ? "Скрыть недавние поисковые запросы" : "Hide recent search suggestions", state.hideRecentSearch),
            .toggle(13, 3, GhostBaseKey.hideGiftsTab, ru ? "Скрыть вкладку «Подарки» в профиле" : "Hide the Gifts tab on profiles", state.hideGiftsTab),
            .toggle(13, 4, GhostBaseKey.hideStoryRing, ru ? "Скрыть кольцо истории в профиле" : "Hide the profile story ring", state.hideStoryRing),
            .toggle(13, 5, GhostBaseKey.hideMentions, ru ? "Скрыть упоминания в чате" : "Hide mentions in chats", state.hideMentions),
            .toggle(13, 6, GhostBaseKey.hideStoryBar, ru ? "Скрыть полосу историй в списке чатов" : "Hide the stories bar in the chat list", state.hideStoryBar),
            .header(14, ru ? "Папки" : "Folders"),
            .toggle(14, 1, JgrmDefaultFolderSettings.preferenceKey, ru ? "Открывать папку по умолчанию по Face ID" : "Open the default folder with Face ID", state.unlockDefaultChatFolder),
            .info(14, ru ? "Папка по умолчанию будет открываться после кода папки или Face ID." : "The default folder opens only after its code or Face ID."),
            .header(9, ru ? "Кружки (видеосообщения)" : "Video Messages"),
            .info(9, (ru ? "Битрейт записи: " : "Recording bitrate: ") + "\(jgrmRoundVideoBitrateKbps()) " + (ru ? "кбит/с" : "kbps")),
            .researchAction(9, 1, (jgrmRoundVideoBitrateKbps() == 600 ? "✓ " : "") + (ru ? "Низкое — 600 кбит/с" : "Low — 600 kbps"), "roundVideoKbps:600"),
            .researchAction(9, 2, (jgrmRoundVideoBitrateKbps() == 1200 ? "✓ " : "") + (ru ? "Обычное — 1200 кбит/с" : "Normal — 1200 kbps"), "roundVideoKbps:1200"),
            .researchAction(9, 3, (jgrmRoundVideoBitrateKbps() == 2500 ? "✓ " : "") + (ru ? "Высокое — 2500 кбит/с" : "High — 2500 kbps"), "roundVideoKbps:2500"),
            .researchAction(9, 4, (jgrmRoundVideoBitrateKbps() == 5000 ? "✓ " : "") + (ru ? "Максимум — 5000 кбит/с" : "Maximum — 5000 kbps"), "roundVideoKbps:5000"),
            .info(9, ru ? "Больше битрейт — чище картинка и больше размер файла." : "Higher bitrate means a cleaner picture and a larger file."),
            .header(6, strings.blockedUsers),
            .toggle(6, 1, GhostBaseKey.hideBlockedMessages, strings.hideBlockedMessages, state.hideBlockedMessages),
            .toggle(6, 2, GhostBaseKey.hideBlockedReactions, strings.hideBlockedReactions, state.hideBlockedReactions),
        ]
    }

    if page == .protectedContent {
        let ru = strings.jgrm.languageCode.hasPrefix("ru")
        return [
            .header(0, strings.protectedContent),
            .toggle(0, 1, GhostBaseKey.protectedEnabled, strings.protectionEnabled, state.protectedEnabled),
            .header(1, ru ? "В галерее" : "Gallery"),
            .toggle(1, 1, GhostBaseKey.protectedGalleryShare, strings.shareFromGallery, state.protectedGalleryShare, enabled: state.protectedEnabled),
            .toggle(1, 2, GhostBaseKey.protectedGallerySave, strings.saveFromGallery, state.protectedGallerySave, enabled: state.protectedEnabled),
            .toggle(1, 3, GhostBaseKey.protectedGalleryCopy, strings.copyFromGallery, state.protectedGalleryCopy, enabled: state.protectedEnabled),
            .header(2, ru ? "В чате" : "Chat"),
            .toggle(2, 1, GhostBaseKey.chatSave, strings.saveFromChat, state.chatSave, enabled: state.protectedEnabled),
            .toggle(2, 2, GhostBaseKey.chatCopy, strings.copyFromChat, state.chatCopy, enabled: state.protectedEnabled),
            .toggle(2, 3, GhostBaseKey.chatForward, strings.forwardFromChat, state.chatForward, enabled: state.protectedEnabled),
            .header(3, ru ? "Снимки и запись экрана" : "Screenshots and Recording"),
            .toggle(3, 1, GhostBaseKey.allowScreenshots, strings.allowScreenshots, state.allowScreenshots, enabled: state.protectedEnabled),
            .toggle(3, 2, GhostBaseKey.allowScreenRecording, strings.allowScreenRecording, state.allowScreenRecording, enabled: state.protectedEnabled)
        ]
    }

    if page == .mediaStories {
        return [
            .mediaAnimation(0),
            .header(0, strings.jgrm.languageCode.hasPrefix("ru") ? "Одноразовые медиа" : "View-Once Media"),
            .toggle(0, 2, GhostBaseKey.oneTimeScreenshots, strings.oneTimeScreenshots, state.oneTimeScreenshots),
            .toggle(0, 3, GhostBaseKey.oneTimeScreenRecording, strings.oneTimeScreenRecording, state.oneTimeScreenRecording),
            .toggle(0, 4, GhostBaseKey.oneTimeSave, strings.oneTimeSave, state.oneTimeSave),
            .header(2, strings.jgrm.languageCode.hasPrefix("ru") ? "Истории" : "Stories"),
            .toggle(2, 1, GhostBaseKey.storySave, strings.storySave, state.storySave),
        ]
    }

    if page == .appearance {
        return [
            .header(20, strings.jgrm.languageCode.hasPrefix("ru") ? "Превью" : "Preview"),
            .messagesPreview(20, false, false, false, false, jgrmPreviewStyleToken()),
            .header(0, strings.profileBackground),
            .toggle(0, 1, GhostBaseKey.glassEnabled, strings.profileBackgroundEffect, state.glassEnabled),
            .toggle(0, 2, GhostBaseKey.profileAvatarBlur, strings.preferAvatarAsBackground, state.profileAvatarBlur),
            .toggle(0, 3, GhostBaseKey.profileAnimatedBackground, strings.animatedBackground, state.profileAnimatedBackground),
            .toggle(0, 4, GhostBaseKey.profileBlurTint, strings.colorTint, state.profileBlurTint),
            .toggle(0, 5, GhostBaseKey.profileBlurReduced, strings.reducedBlur, state.profileBlurReduced),
            .header(1, strings.interface),
            .toggle(1, 4, GhostBaseKey.settingsTranslucency, strings.translucentSettings, state.settingsTranslucency),
            .toggle(1, 8, GhostBaseKey.plainGlass, strings.jgrm.languageCode.hasPrefix("ru") ? "Выключить Liquid Glass — простой максимальный блюр" : "Disable Liquid Glass — plain maximum blur", state.plainGlass),
            .toggle(1, 9, GhostBaseKey.oledMode, strings.jgrm.languageCode.hasPrefix("ru") ? "OLED-тема — истинно чёрные поверхности" : "OLED theme — true-black surfaces", state.oledMode),
            .info(1, strings.jgrm.languageCode.hasPrefix("ru") ? "OLED работает с тёмной темой: фон списков и чатов становится чисто чёрным." : "OLED applies to the dark theme: list and chat backgrounds become pure black."),
            .info(1, strings.jgrm.languageCode.hasPrefix("ru") ? "Liquid Glass заменяется обычным блюром. Если панели не обновились — перезапустите приложение." : "Liquid Glass is replaced with a plain blur. Restart the app if panels did not update."),
            .toggle(1, 5, GhostBaseKey.messageSeconds, strings.messageSeconds, state.messageSeconds),
            .toggle(1, 6, GhostBaseKey.hideOwnPhone, strings.hideMyPhone, state.hideOwnPhone),
            .toggle(
                1,
                7,
                GhostBaseKey.showRamUnderClock,
                strings.showRamUnderClock,
                state.showRamUnderClock
            ),
            .info(1, strings.hidePhoneHint),
            .header(2, strings.jgrm.languageCode.hasPrefix("ru") ? "Шрифт" : "Font"),
            .researchAction(2, 1, jgrmAppFontRowTitle(strings: strings), "appFontPicker"),
            .info(2, strings.jgrm.languageCode.hasPrefix("ru")
                ? "Шрифт для всего приложения: встроенный или свой файл .ttf/.otf."
                : "The app-wide font: a built-in family or your own .ttf/.otf file."),
            .header(3, strings.backdropDiagnostics),
            .researchAction(3, 1, strings.startBackdropRecording, "performanceStart"),
            .researchAction(3, 2, strings.stopBackdropRecording, "performanceStop"),
            .researchAction(3, 3, strings.copyBackdropReport, "performanceCopy"),
            .researchAction(3, 4, strings.shareBackdropReport, "performanceShare"),
            .header(4, strings.jgrm.languageCode.hasPrefix("ru") ? "Аккаунты" : "Accounts"),
            .researchAction(4, 1, strings.jgrm.languageCode.hasPrefix("ru") ? "Импорт аккаунтов из tdata" : "Import Accounts from tdata", "tdataImport"),
            .info(4, strings.jgrm.languageCode.hasPrefix("ru")
                ? "Добавление аккаунтов из папки Telegram Desktop tdata без входа по коду."
                : "Add accounts from a Telegram Desktop tdata folder without signing in with a code."),
        ]
    }

    if page == .about {
        // Settings 2.0: navigation is independent of optional channel history.
        // Telegram's native URL resolver owns progress, peer fetching and errors.
        return [
            .aboutIdentity(0),
            .researchAction(0, 1, strings.jgrm.languageCode.hasPrefix("ru") ? "Канал jgrm" : "jgrm Channel", "https://t.me/JgrmApp"),
            .researchAction(0, 2, strings.jgrm.languageCode.hasPrefix("ru") ? "Сообщество" : "Community", "https://t.me/JgrmCommunity"),
            .researchAction(0, 3, "GitHub", "https://github.com/jgrm/jgrm-iOS"),
            .researchAction(0, 4, strings.jgrm.languageCode.hasPrefix("ru") ? "Поддержать проект" : "Support the Project", "settings2Support"),
            .header(2, strings.privacy),
            .telemetryToggle(2, 1, strings.anonymousAnalytics, jgrmTelemetryEnabled()),
            .info(2, strings.anonymousAnalyticsDescription),
        ]
    }

    if page == .debugResearch {
        return [
            .researchAction(0, 0, strings.copyExtensionDiagnostics, "copyExtensionDiagnostics")
        ]
    }


    entries.append(.header(ghost, strings.ghostMode))
    entries.append(.toggle(ghost, 1, GhostBaseKey.readMessages, strings.readGhost, state.readMessages))
    entries.append(.toggle(ghost, 2, GhostBaseKey.typingActions, "Hide Typing", state.typingActions))
    entries.append(.toggle(ghost, 3, GhostBaseKey.recordingActions, "Hide Recording", state.recordingActions))
    entries.append(.toggle(ghost, 4, GhostBaseKey.uploadingActions, "Hide Uploading", state.uploadingActions))
    entries.append(.toggle(ghost, 5, GhostBaseKey.stickerActivity, "Hide Sticker Activity", state.stickerActivity))
    entries.append(.toggle(ghost, 6, GhostBaseKey.gameActivity, "Hide Game Activity", state.gameActivity))
    entries.append(.toggle(ghost, 7, GhostBaseKey.emojiActivity, "Hide Emoji Activity", state.emojiActivity))
    entries.append(.toggle(ghost, 8, GhostBaseKey.presence, "Hide Online", state.presence))
    entries.append(.toggle(ghost, 9, GhostBaseKey.scheduledSend, strings.scheduledSend, state.scheduledSend))

    entries.append(.header(protected, strings.protectedContent))
    entries.append(.toggle(protected, 1, GhostBaseKey.protectedEnabled, "Protected Content Bypass", state.protectedEnabled))
    entries.append(.toggle(protected, 2, GhostBaseKey.protectedGalleryShare, "Gallery Share", state.protectedGalleryShare))
    entries.append(.toggle(protected, 3, GhostBaseKey.protectedGallerySave, "Gallery Save", state.protectedGallerySave))
    entries.append(.toggle(protected, 4, GhostBaseKey.protectedGalleryCopy, "Gallery Copy", state.protectedGalleryCopy))
    entries.append(.toggle(protected, 5, GhostBaseKey.chatSave, "Chat Save", state.chatSave))
    entries.append(.toggle(protected, 6, GhostBaseKey.chatCopy, "Chat Copy", state.chatCopy))
    entries.append(.toggle(protected, 7, GhostBaseKey.chatForward, "Chat Forward", state.chatForward))
    entries.append(.toggle(protected, 8, GhostBaseKey.allowScreenshots, strings.allowScreenshots, state.allowScreenshots))
    entries.append(.toggle(protected, 9, GhostBaseKey.allowScreenRecording, strings.allowScreenRecording, state.allowScreenRecording))
    entries.append(.toggle(protected, 10, GhostBaseKey.oneTimeScreenshots, "Allow One-Time Screenshots", state.oneTimeScreenshots))
    entries.append(.toggle(protected, 11, GhostBaseKey.oneTimeScreenRecording, "One-Time Recording", state.oneTimeScreenRecording))
    entries.append(.toggle(protected, 12, GhostBaseKey.oneTimeSave, "Allow One-Time Save", state.oneTimeSave))
    entries.append(.toggle(protected, 13, GhostBaseKey.storySave, "Story Save", state.storySave))

    entries.append(.header(stars, "Stars"))
    entries.append(.toggle(stars, 1, GhostBaseKey.localStarsEnabled, "Enable Local Stars Balance", state.localStarsEnabled))
    let ghostBaseStarsDisplay = state.localStarsAmount.isEmpty ? "0" : state.localStarsAmount
    entries.append(.input(stars, 2, GhostBaseKey.localStarsAmount, strings.localStarsBalance, state.localStarsAmount))
    entries.append(.info(stars, "Current visual balance: \(ghostBaseStarsDisplay) ⭐"))
            let telegramId = String(context.account.peerId.id._internalGetInt64Value())
    let bundleId = Bundle.main.bundleIdentifier ?? "unknown"

    entries.append(.header(debug, "Debug"))
    let ghostBasePushPrefix = "jgrm.V10E.Push."
    let ghostBasePushDefaults = JgrmPushProbe.snapshot()

    entries.append(.info(debug, """
Main Push Registration Probe (current process only):
Total: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "Total"))
Last: \(ghostBasePushDefaults.string(forKey: ghostBasePushPrefix + "Last") ?? "none") x\(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "LastAmount")) @ \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "LastTime"))s uptime
settingsRead: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "notificationSettingsRead.Count"))
authTrue: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "requestAuthorizationTrue.Count"))
authFalse: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "requestAuthorizationFalse.Count"))
authorizedRegister: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "authorizedRegisterForRemoteNotifications.Count"))
invalidationRegister: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "invalidationRegisterForRemoteNotifications.Count"))
didRegisterToken: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "didRegisterDeviceToken.Count"))
didFailToken: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "didFailRegisterDeviceToken.Count"))
registerDeviceEntry: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "registerDeviceEntry.Count"))
registerDeviceRequest: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "registerDeviceRequest.Count"))
registerDeviceSuccess: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "registerDeviceSuccess.Count"))
registerDeviceInvalidated: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "registerDeviceInvalidated.Count"))
registerDeviceError: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "registerDeviceError.Count"))
didReceiveRemote: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "didReceiveRemoteNotification.Count"))
remoteEncryptedPayload: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "remoteEncryptedPayload.Count"))
pushRegistryEncrypted: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "pushRegistryEncryptedPayload.Count"))
pushRegistryKeyId: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "pushRegistryKeyId.Count"))
pushRegistryKeyFound: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "pushRegistryNotificationKeyFound.Count"))
pushRegistryDecryptFailed: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "pushRegistryDecryptFailed.Count"))
pushRegistryDecrypted: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "pushRegistryDecryptedPayload.Count"))
pushRegistryJson: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "pushRegistryJson.Count"))
pushRegistryMsgId: \(ghostBasePushDefaults.integer(forKey: ghostBasePushPrefix + "pushRegistryMsgId.Count"))
LastAuthorizationStatus: \(ghostBasePushDefaults.string(forKey: ghostBasePushPrefix + "LastAuthorizationStatus") ?? "none")
LastRegisterFail: \(ghostBasePushDefaults.string(forKey: ghostBasePushPrefix + "LastRegisterFail") ?? "none")
LastRegisterDeviceType: \(ghostBasePushDefaults.string(forKey: ghostBasePushPrefix + "LastRegisterDeviceType") ?? "none")
LastRegisterDeviceSandbox: \(ghostBasePushDefaults.string(forKey: ghostBasePushPrefix + "LastRegisterDeviceSandbox") ?? "none")
LastRegisterDeviceError: \(ghostBasePushDefaults.string(forKey: ghostBasePushPrefix + "LastRegisterDeviceError") ?? "none")
LastUserInfoKeys: \(ghostBasePushDefaults.string(forKey: ghostBasePushPrefix + "LastUserInfoKeys") ?? "none")
LastAPSKeys: \(ghostBasePushDefaults.string(forKey: ghostBasePushPrefix + "LastAPSKeys") ?? "none")
LastPushRegistryKeys: \(ghostBasePushDefaults.string(forKey: ghostBasePushPrefix + "LastPushRegistryKeys") ?? "none")
LastPushRegistryPayloadKeys: \(ghostBasePushDefaults.string(forKey: ghostBasePushPrefix + "LastPushRegistryPayloadKeys") ?? "none")
Public main-app path: YES
NSE required: NO
"""))

    let ghostBaseNsePrefix = "jgrm.V10D.NSE."
    let ghostBaseNseDefaults = UserDefaults(suiteName: "group.com.jgrm.ios") ?? UserDefaults.standard

    entries.append(.info(debug, """
Capture Mesh / NSE Probe:
AppGroup: \(ghostBaseNseDefaults.string(forKey: ghostBaseNsePrefix + "AppGroup") ?? "none")
Total: \(ghostBaseNseDefaults.integer(forKey: ghostBaseNsePrefix + "Total"))
Last: \(ghostBaseNseDefaults.string(forKey: ghostBaseNsePrefix + "Last") ?? "none") x\(ghostBaseNseDefaults.integer(forKey: ghostBaseNsePrefix + "LastAmount")) @ \(ghostBaseNseDefaults.integer(forKey: ghostBaseNsePrefix + "LastTime"))
didReceive: \(ghostBaseNseDefaults.integer(forKey: ghostBaseNsePrefix + "didReceive.Count"))
decryptedPayload: \(ghostBaseNseDefaults.integer(forKey: ghostBaseNsePrefix + "decryptedPayload.Count"))
payloadMsgId: \(ghostBaseNseDefaults.integer(forKey: ghostBaseNsePrefix + "payloadMsgId.Count"))
payloadPeerId: \(ghostBaseNseDefaults.integer(forKey: ghostBaseNsePrefix + "payloadPeerId.Count"))
initialBody: \(ghostBaseNseDefaults.integer(forKey: ghostBaseNsePrefix + "initialBody.Count"))
initialGenericBody: \(ghostBaseNseDefaults.integer(forKey: ghostBaseNsePrefix + "initialGenericBody.Count"))
finalBody: \(ghostBaseNseDefaults.integer(forKey: ghostBaseNsePrefix + "finalBody.Count"))
finalGenericBody: \(ghostBaseNseDefaults.integer(forKey: ghostBaseNsePrefix + "finalGenericBody.Count"))
LastLocKey: \(ghostBaseNseDefaults.string(forKey: ghostBaseNsePrefix + "LastLocKey") ?? "none")
LastPayloadKeys: \(ghostBaseNseDefaults.string(forKey: ghostBaseNsePrefix + "LastPayloadKeys") ?? "none")
LastFinalTitle: \(ghostBaseNseDefaults.string(forKey: ghostBaseNsePrefix + "LastFinalTitle") ?? "none")
LastFinalBody: \(ghostBaseNseDefaults.string(forKey: ghostBaseNsePrefix + "LastFinalBody") ?? "none")
"""))

    let ghostBaseCorePrefixV10C = "jgrm.V10C.Core."
    let ghostBaseCoreDefaultsV10C = UserDefaults.standard

    entries.append(.info(debug, """
Core Difference Deep Probe:
Total: \(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "Total"))
Last: \(ghostBaseCoreDefaultsV10C.string(forKey: ghostBaseCorePrefixV10C + "Last") ?? "none") x\(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "LastAmount")) @ \(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "LastTime"))
diffRuns: \(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "differenceRuns.Count"))
diffNewMessages: \(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "differenceNewMessages.Count"))
diffOtherUpdates: \(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "differenceOtherUpdates.Count"))
deleteEvents: \(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "deleteMessagesEvents.Count"))
deleteIds: \(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "deleteMessageIds.Count"))
lastDeleteIds: \(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "LastDeleteIdsCount"))
lastDiffNewMessages: \(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "LastDifferenceNewMessagesCount"))
lastDiffOtherUpdates: \(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "LastDifferenceOtherUpdatesCount"))
lastDiffDeleteIds: \(ghostBaseCoreDefaultsV10C.integer(forKey: ghostBaseCorePrefixV10C + "LastDifferenceDeleteMessageIdsCount"))
"""))


    let ghostBaseRawPrefixV10F = "jgrm.V10F.Raw."
    let ghostBaseRawDefaultsV10F = UserDefaults.standard

    entries.append(.info(debug, """
v1.0Q Raw Delete Mapping:
QRawDeleteEvents: \(UserDefaults.standard.integer(forKey: "jgrm.V10Q.RawDeleteEvents"))
QLastRawDeleteSource: \(UserDefaults.standard.string(forKey: "jgrm.V10Q.LastRawDeleteSource") ?? "none")
QLastRawDeleteIdCount: \(UserDefaults.standard.integer(forKey: "jgrm.V10Q.LastRawDeleteIdCount"))
QLastMappedDeleteIdCount: \(UserDefaults.standard.integer(forKey: "jgrm.V10Q.LastMappedDeleteIdCount"))
QLastRawDeleteIds: \(UserDefaults.standard.string(forKey: "jgrm.V10Q.LastRawDeleteIds") ?? "none")
QLastMappedDeleteIds: \(UserDefaults.standard.string(forKey: "jgrm.V10Q.LastMappedDeleteIds") ?? "none")
QVerdict: \(UserDefaults.standard.string(forKey: "jgrm.V10Q.Verdict") ?? "none")

SH2 Standalone Share Scheduled:
SH2StandaloneScheduledIntercept: \(UserDefaults.standard.integer(forKey: "jgrm.SH2.StandaloneScheduledIntercept.Count"))
SH2LastStandalonePeerId: \(UserDefaults.standard.string(forKey: "jgrm.SH2.LastStandalonePeerId") ?? "none")
SH2LastStandaloneScheduleTime: \(UserDefaults.standard.integer(forKey: "jgrm.SH2.LastStandaloneScheduleTime"))

OT2 ViewOnce Visual Keep:
OT2ViewOnceVisibleKeep: \(UserDefaults.standard.integer(forKey: "jgrm.OT2.ViewOnceVisibleKeep.Count"))
OT2LastViewOnceVisibleId: \(UserDefaults.standard.string(forKey: "jgrm.OT2.LastViewOnceVisibleId") ?? "none")

v1.0P Pre-delete Shadow Trace:
PDeleteEvents: \(UserDefaults.standard.integer(forKey: "jgrm.V10P.DeleteEvents"))
PLastDeleteSource: \(UserDefaults.standard.string(forKey: "jgrm.V10P.LastDeleteSource") ?? "none")
PLastDeleteIdCount: \(UserDefaults.standard.integer(forKey: "jgrm.V10P.LastDeleteIdCount"))
PPreDeleteMessageHits: \(UserDefaults.standard.integer(forKey: "jgrm.V10P.PreDeleteMessageHits"))
PPreDeleteTextHits: \(UserDefaults.standard.integer(forKey: "jgrm.V10P.PreDeleteTextHits"))
PLastPreDeleteId: \(UserDefaults.standard.string(forKey: "jgrm.V10P.LastPreDeleteId") ?? "none")
PLastPreDeletePeer: \(UserDefaults.standard.string(forKey: "jgrm.V10P.LastPreDeletePeer") ?? "none")
PLastPreDeleteTextLength: \(UserDefaults.standard.integer(forKey: "jgrm.V10P.LastPreDeleteTextLength"))
PLastPreDeleteText: \(UserDefaults.standard.string(forKey: "jgrm.V10P.LastPreDeleteText") ?? "none")
PVerdict: \(UserDefaults.standard.string(forKey: "jgrm.V10P.Verdict") ?? "none")

SH1 Share Scheduled Send:
SH1ShareScheduledIntercept: \(UserDefaults.standard.integer(forKey: "jgrm.SH1.ShareScheduledIntercept.Count"))
SH1LastSharePeerId: \(UserDefaults.standard.string(forKey: "jgrm.SH1.LastSharePeerId") ?? "none")
SH1LastShareMessageCount: \(UserDefaults.standard.integer(forKey: "jgrm.SH1.LastShareMessageCount"))
SH1LastShareScheduleTime: \(UserDefaults.standard.integer(forKey: "jgrm.SH1.LastShareScheduleTime"))

OT1 Timer Media Local Keep:
OT1OutgoingKeepBlocked: \(UserDefaults.standard.integer(forKey: "jgrm.OT1.OutgoingKeepBlocked.Count"))
OT1AutoremoveKeepBlocked: \(UserDefaults.standard.integer(forKey: "jgrm.OT1.AutoremoveKeepBlocked.Count"))
OT1OutgoingKeepPath: \(UserDefaults.standard.string(forKey: "jgrm.OT1.OutgoingKeepPath") ?? "none")

v1.0O Persistent SourcePeer Candidate:
OSourcePeerPersistedRaw: \(UserDefaults.standard.object(forKey: "jgrm.V10O.Persistent.SourcePeerIdRaw") as? Int64 ?? 0)
OSourcePeerPersistedId: \(UserDefaults.standard.string(forKey: "jgrm.V10O.Persistent.SourcePeerId") ?? "none")
OSourcePeerPersistedSource: \(UserDefaults.standard.string(forKey: "jgrm.V10O.Persistent.SourcePeerSource") ?? "none")
OSourcePeerRuntimeRaw: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "OSourcePeerRuntimeRaw") ?? "none")
OSourcePeerPersistedRawLastUse: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "OSourcePeerPersistedRaw") ?? "none")
OSourcePeerUsedRaw: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "OSourcePeerUsedRaw") ?? "none")
OSourcePeerCandidateStatus: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "OSourcePeerCandidateStatus") ?? "none")

READ3 Runtime Probe:
R3UIPeerIdRaw: \(UserDefaults.standard.object(forKey: "jgrm.READ3.UI.PeerIdRaw") as? Int64 ?? 0)
R3UIMessageId: \(UserDefaults.standard.object(forKey: "jgrm.READ3.UI.MessageId") as? Int32 ?? 0)
R3UIPeerType: \(UserDefaults.standard.string(forKey: "jgrm.READ3.UI.PeerType") ?? "none")
R3UIParticipantCount: \(UserDefaults.standard.object(forKey: "jgrm.READ3.UI.ParticipantCount") as? Int ?? -2)
R3UIThreshold: \(UserDefaults.standard.object(forKey: "jgrm.READ3.UI.Threshold") as? Int ?? -1)
R3UIAction: \(UserDefaults.standard.string(forKey: "jgrm.READ3.UI.Action") ?? "none")
R3LastPeerIdRaw: \(UserDefaults.standard.object(forKey: "jgrm.READ3.LastPeerIdRaw") as? Int64 ?? 0)
R3LastMessageId: \(UserDefaults.standard.object(forKey: "jgrm.READ3.LastMessageId") as? Int32 ?? 0)
R3LastApi: \(UserDefaults.standard.string(forKey: "jgrm.READ3.LastApi") ?? "none")
R3LastResponse: \(UserDefaults.standard.string(forKey: "jgrm.READ3.LastResponse") ?? "none")
R3ForcedApiRawCount: \(UserDefaults.standard.object(forKey: "jgrm.READ3.ForcedApiRawCount") as? Int ?? -1)
R3ForcedCount: \(UserDefaults.standard.object(forKey: "jgrm.READ3.ForcedCount") as? Int ?? -1)
R3FirstUserId: \(UserDefaults.standard.object(forKey: "jgrm.READ3.FirstUserId") as? Int64 ?? 0)
R3FirstReadDate: \(UserDefaults.standard.object(forKey: "jgrm.READ3.FirstReadDate") as? Int32 ?? 0)
R3LastErrorRaw: \(UserDefaults.standard.string(forKey: "jgrm.READ3.LastErrorRaw") ?? "none")
R3FinalVerdict: \(UserDefaults.standard.string(forKey: "jgrm.READ3.FinalVerdict") ?? "none")

v1.0O SourcePeer Verdict:
NSourcePeerVerdict: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "NSourcePeerVerdict") ?? "none")
NLastSourcePeerId: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "NLastSourcePeerId") ?? "none")
NLastSourcePeerIdRaw: \(ghostBaseRawDefaultsV10F.object(forKey: ghostBaseRawPrefixV10F + "NLastSourcePeerIdRaw") as? Int64 ?? 0)
NLastSourcePeerSource: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "NLastSourcePeerSource") ?? "none")
NSourcePeerSaved: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "nSourcePeerSaved.Count"))

NSourcePeerCandidateStatus: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "NSourcePeerCandidateStatus") ?? "none")
NSourcePeerPresent: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "nSourcePeerPresent.Count"))
NSourcePeerMissing: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "nSourcePeerMissing.Count"))
NSourcePeerInStatePeers: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "nSourcePeerInStatePeers.Count"))
NSourcePeerMissingFromStatePeers: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "nSourcePeerMissingFromStatePeers.Count"))

NSourcePeerHistoryResponse: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "nSourcePeerHistoryResponse.Count"))
NSourcePeerLastRequestedId: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "NSourcePeerLastRequestedId") ?? "none")
NSourcePeerLastApiMessageCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "NSourcePeerLastApiMessageCount") ?? "none")

NSourcePeerTargetHit: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "nSourcePeerTargetHit.Count"))
NSourcePeerNonExactTargetHit: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "nSourcePeerNonExactTargetHit.Count"))
NSourcePeerTargetMarker: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "NSourcePeerTargetMarker") ?? "none")
NSourcePeerTargetText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "NSourcePeerTargetText") ?? "none")

NSourcePeerExactMessage: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "nSourcePeerExactMessage.Count"))
NSourcePeerExactEmpty: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "nSourcePeerExactEmpty.Count"))
NSourcePeerExactService: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "nSourcePeerExactService.Count"))
NSourcePeerExactTextLength: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "NSourcePeerExactTextLength") ?? "none")
NSourcePeerExactText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "NSourcePeerExactText") ?? "none")

v1.0M Current Test Verdict:
MTargetVerdict: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MTargetVerdict") ?? "none")
MCurrentMarker: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MCurrentMarker") ?? "none")

MTargetSnapshotHit: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "mTargetSnapshotHit.Count"))
MTargetHistoryHit: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "mTargetHistoryHit.Count"))
MTargetExactHit: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "mTargetExactHit.Count"))
MTargetText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MTargetText") ?? "none")
MTargetSnapshotText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MTargetSnapshotText") ?? "none")

MFetchShapeCase: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MLastFetchShapeCase") ?? "none")
MFetchShapeId: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MLastFetchShapeId") ?? "none")
MFetchShapePeer: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MLastFetchShapePeer") ?? "none")
MFetchShapeTextLength: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MLastFetchShapeTextLength") ?? "none")

MExactHitWithText: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "mExactHitWithText.Count"))
MExactHitWithoutText: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "mExactHitWithoutText.Count"))
MExactCollisionCount: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "mExactIdCollision.Count"))
MExactCollisionRequestedId: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MExactCollisionRequestedId") ?? "none")
MExactCollisionPeer: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MExactCollisionPeer") ?? "none")
MExactCollisionCase: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MExactCollisionCase") ?? "none")
MExactCollisionId: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MExactCollisionId") ?? "none")
MExactCollisionText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MExactCollisionText") ?? "none")

MExactCollisionList:
\(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "MExactCollisionList") ?? "none")

v1.0L Target Verdict:
TargetVerdict: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "TargetVerdict") ?? "none")
TargetMarker: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "TargetMarker") ?? "none")
TargetSnapshotHit: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "targetSnapshotHit.Count"))
TargetHistoryHit: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "targetHistoryHit.Count"))
TargetExactHit: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "targetExactHit.Count"))
TargetText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "TargetText") ?? "none")
TargetSnapshotText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "TargetSnapshotText") ?? "none")

ExactHitCount: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "exactHitCount.Count"))
ExactHitMessage: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "exactHitMessage.Count"))
ExactHitEmpty: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "exactHitEmpty.Count"))
ExactHitService: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "exactHitService.Count"))
ExactHitWithText: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "exactHitWithText.Count"))
ExactHitWithoutText: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "exactHitWithoutText.Count"))

ExactHitRequestedId: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "ExactHitRequestedId") ?? "none")
ExactHitPeer: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "ExactHitPeer") ?? "none")
ExactHitCase: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "ExactHitCase") ?? "none")
ExactHitId: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "ExactHitId") ?? "none")
ExactHitTextLength: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "ExactHitTextLength") ?? "none")
ExactHitText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "ExactHitText") ?? "none")
ExactHitMedia: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "ExactHitMedia") ?? "none")

ExactHitList:
\(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "ExactHitList") ?? "none")

Raw Difference Snapshot Probe:
Total: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "Total"))
Last: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "Last") ?? "none") x\(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "LastAmount")) @ \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "LastTime"))
snapshotSeen: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "snapshotSeen.Count"))
snapshotSaved: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "snapshotSaved.Count"))
snapshotWithText: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "snapshotWithText.Count"))
snapshotEmptyText: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "snapshotEmptyText.Count"))
snapshotWithGlobalId: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "snapshotWithGlobalId.Count"))
fromDifference: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "snapshotFromDifference.Count"))
fromUpdateNewMessage: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "snapshotFromUpdateNewMessage.Count"))
fromUpdateNewChannelMessage: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "snapshotFromUpdateNewChannelMessage.Count"))
fromChannelDifference: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "snapshotFromChannelDifference.Count"))
deleteDirectSeen: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteDirectSeen.Count"))
deleteDirectIds: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteDirectIds.Count"))
deleteGlobalSeen: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteGlobalSeen.Count"))
deleteGlobalIds: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteGlobalIds.Count"))
deleteSnapshotHit: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteSnapshotHit.Count"))
deleteSnapshotMiss: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteSnapshotMiss.Count"))
deleteGlobalSnapshotHit: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteGlobalSnapshotHit.Count"))
deleteGlobalSnapshotMiss: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteGlobalSnapshotMiss.Count"))
deleteGlobalResolverSeen: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteGlobalResolverSeen.Count"))
deleteGlobalResolvedIds: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteGlobalResolvedIds.Count"))
deleteGlobalResolverMiss: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteGlobalResolverMiss.Count"))
deleteResolvedCurrentText: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "deleteResolvedCurrentText.Count"))
fetchRaceStarted: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "fetchRaceStarted.Count"))
fetchRaceIds: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "fetchRaceIds.Count"))
fetchRaceResponse: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "fetchRaceResponse.Count"))
fetchRaceEmpty: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "fetchRaceEmpty.Count"))
fetchRaceWithText: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "fetchRaceWithText.Count"))
fetchRaceStoreMessage: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "fetchRaceStoreMessage.Count"))
fetchRaceError: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "fetchRaceError.Count"))
fetchShapeSeen: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "fetchShapeSeen.Count"))
fetchShapeMessage: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "fetchShapeMessage.Count"))
fetchShapeMessageEmpty: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "fetchShapeMessageEmpty.Count"))
fetchShapeMessageService: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "fetchShapeMessageService.Count"))
historyProbeStarted: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeStarted.Count"))
historyProbeInputIds: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeInputIds.Count"))
historyProbeChatListResponse: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeChatListResponse.Count"))
historyProbeCandidatePeers: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeCandidatePeers.Count"))
historyProbeNoCandidates: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeNoCandidates.Count"))
historyProbePeerTried: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbePeerTried.Count"))
historyProbeResponse: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeResponse.Count"))
historyProbeEmpty: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeEmpty.Count"))
historyProbeMessage: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeMessage.Count"))
historyProbeMessageEmpty: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeMessageEmpty.Count"))
historyProbeMessageService: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeMessageService.Count"))
historyProbeExactId: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeExactId.Count"))
historyProbeExactEmptyId: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeExactEmptyId.Count"))
historyProbeWithText: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeWithText.Count"))
historyProbeError: \(ghostBaseRawDefaultsV10F.integer(forKey: ghostBaseRawPrefixV10F + "historyProbeError.Count"))
LastSnapshotSource: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastSnapshotSource") ?? "none")
LastSnapshotKey: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastSnapshotKey") ?? "none")
LastSnapshotGlobalId: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastSnapshotGlobalId") ?? "none")
LastSnapshotText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastSnapshotText") ?? "none")
LastDeleteSource: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastDeleteSource") ?? "none")
LastDeleteIdsCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastDeleteIdsCount") ?? "none")
LastDeleteGlobalIdsCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastDeleteGlobalIdsCount") ?? "none")
LastDeleteGlobalInputIdsCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastDeleteGlobalInputIdsCount") ?? "none")
LastDeleteGlobalResolvedIdsCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastDeleteGlobalResolvedIdsCount") ?? "none")
LastDeleteResolvedKey: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastDeleteResolvedKey") ?? "none")
LastDeleteResolvedText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastDeleteResolvedText") ?? "none")
LastFetchRaceSource: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchRaceSource") ?? "none")
LastFetchRaceIdsCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchRaceIdsCount") ?? "none")
LastFetchRaceApiMessageCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchRaceApiMessageCount") ?? "none")
LastFetchRaceMessageKey: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchRaceMessageKey") ?? "none")
LastFetchRaceText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchRaceText") ?? "none")
LastFetchRaceError: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchRaceError") ?? "none")
LastFetchShapeSource: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapeSource") ?? "none")
LastFetchShapeCase: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapeCase") ?? "none")
LastFetchShapeId: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapeId") ?? "none")
LastFetchShapeFlags: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapeFlags") ?? "none")
LastFetchShapeFlags2: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapeFlags2") ?? "none")
LastFetchShapePeer: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapePeer") ?? "none")
LastFetchShapeFrom: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapeFrom") ?? "none")
LastFetchShapeDate: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapeDate") ?? "none")
LastFetchShapeTextLength: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapeTextLength") ?? "none")
LastFetchShapeTextPreview: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapeTextPreview") ?? "none")
LastFetchShapeMedia: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapeMedia") ?? "none")
LastFetchShapeAction: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastFetchShapeAction") ?? "none")
LastHistoryProbeInputIdsCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeInputIdsCount") ?? "none")
LastHistoryProbeStateCandidateCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeStateCandidateCount") ?? "none")
LastHistoryProbeChatListCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeChatListCount") ?? "none")
LastHistoryProbeCandidateCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeCandidateCount") ?? "none")
LastHistoryProbeCandidatePeers: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeCandidatePeers") ?? "none")
LastHistoryProbePeer: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbePeer") ?? "none")
LastHistoryProbeRequestedId: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeRequestedId") ?? "none")
LastHistoryProbeApiMessageCount: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeApiMessageCount") ?? "none")
LastHistoryProbeCase: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeCase") ?? "none")
LastHistoryProbeId: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeId") ?? "none")
LastHistoryProbePeerFromMessage: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbePeerFromMessage") ?? "none")
LastHistoryProbeDate: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeDate") ?? "none")
LastHistoryProbeTextLength: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeTextLength") ?? "none")
LastHistoryProbeText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeText") ?? "none")
LastHistoryProbeMedia: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeMedia") ?? "none")
LastHistoryProbeAction: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeAction") ?? "none")
LastHistoryProbeError: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastHistoryProbeError") ?? "none")

TestEpoch: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "TestEpoch") ?? "none")
EpochStartedAt: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "EpochStartedAt") ?? "none")
ResetMode: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "ResetMode") ?? "none")

Timeline:
\(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "Timeline") ?? "none")

LastDeleteSnapshotKey: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastDeleteSnapshotKey") ?? "none")
LastDeleteSnapshotText: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastDeleteSnapshotText") ?? "none")
LastDeleteSnapshotTexts: \(ghostBaseRawDefaultsV10F.string(forKey: ghostBaseRawPrefixV10F + "LastDeleteSnapshotTexts") ?? "none")
"""))

    let ghostBaseCorePrefix = "jgrm.V10B.Core."
    let ghostBaseCoreDefaults = UserDefaults.standard
    let ghostBaseCoreTotal = ghostBaseCoreDefaults.integer(forKey: ghostBaseCorePrefix + "Total")
    let ghostBaseCoreLast = ghostBaseCoreDefaults.string(forKey: ghostBaseCorePrefix + "Last") ?? "none"
    let ghostBaseCoreLastTime = ghostBaseCoreDefaults.integer(forKey: ghostBaseCorePrefix + "LastTime")

    entries.append(.info(debug, """
Core Difference Probe:
Total: \(ghostBaseCoreTotal)
Last: \(ghostBaseCoreLast) @ \(ghostBaseCoreLastTime)
newMessage: \(ghostBaseCoreDefaults.integer(forKey: ghostBaseCorePrefix + "newMessage.Count"))
deleteMessages: \(ghostBaseCoreDefaults.integer(forKey: ghostBaseCorePrefix + "deleteMessages.Count"))
editMessage: \(ghostBaseCoreDefaults.integer(forKey: ghostBaseCorePrefix + "editMessage.Count"))
newChannelMessage: \(ghostBaseCoreDefaults.integer(forKey: ghostBaseCorePrefix + "newChannelMessage.Count"))
deleteChannelMessages: \(ghostBaseCoreDefaults.integer(forKey: ghostBaseCorePrefix + "deleteChannelMessages.Count"))
editChannelMessage: \(ghostBaseCoreDefaults.integer(forKey: ghostBaseCorePrefix + "editChannelMessage.Count"))
"""))

    entries.append(.info(debug, """
Telegram ID: \(telegramId)
Bundle ID: \(bundleId)
AppGroup: group.com.jgrm.ios
Base: Official Telegram 12.9.2
KeychainFix: sideloadKeychainFix.dylib
Version: v1.1G-unified-recovery
"""))

    entries.append(.info(footer, "Profile Blur settings apply when a profile is opened. Activity Ghost hides typing, recording, uploading, sticker, game and emoji activity when enabled. v0.5C adds a lower-layer activity guard. Hide Online is active in v0.6A. Read Ghost is active in v0.6B. Read Ghost Extras are active in v0.6C. Scheduled Send is active in v0.7D. Protected Content controls and Internal ShareController Scheduled Send are active in v0.8C."))

    if page == .debugResearch {
        return entries.filter {
            $0.section == debug
        }
    }

    return entries
}

public func ghostBaseSettingsController(
    context: AccountContext
) -> ViewController {
    let rawPage = UserDefaults.standard.string(
        forKey: "jgrm.Settings.InitialPage"
    ) ?? "home"

    UserDefaults.standard.removeObject(
        forKey: "jgrm.Settings.InitialPage"
    )

    return ghostBaseSettingsController(context: context, initialPage: rawPage)
}

public func ghostBaseSettingsController(context: AccountContext, initialPage: String) -> ViewController {
    let page: GhostBaseSettingsPage

    switch initialPage {
    case "ghostMode":
        page = .ghostMode
    case "messages":
        page = .messages
    case "protectedContent":
        page = .protectedContent
    case "mediaStories":
        page = .mediaStories
    case "appearance":
        page = .appearance
    case "debugResearch":
        page = jgrmResearchSettingsVisible ? .debugResearch : .home
    case "about":
        page = .about
    default:
        page = .home
    }

    return ghostBaseSettingsPageController(
        context: context,
        page: page
    )
}

private final class GhostBaseSendStylePageArguments {
    let context: AccountContext
    let select: (String) -> Void

    init(context: AccountContext, select: @escaping (String) -> Void) {
        self.context = context
        self.select = select
    }
}

private enum GhostBaseSendStylePageEntry: ItemListNodeEntry {
    case preview(String)
    case option(Int32, String, String, Bool)

    var section: ItemListSectionId {
        switch self { case .preview: return 0; case .option: return 1 }
    }

    var stableId: Int32 {
        switch self {
        case .preview: return -1
        case let .option(index, _, _, _):
            return index
        }
    }

    static func ==(
        lhs: GhostBaseSendStylePageEntry,
        rhs: GhostBaseSendStylePageEntry
    ) -> Bool {
        switch (lhs, rhs) {
        case let (.preview(lhs), .preview(rhs)): return lhs == rhs
        case let (
            .option(li, lv, lt, ls),
            .option(ri, rv, rt, rs)
        ):
            return li == ri
                && lv == rv
                && lt == rt
                && ls == rs
        default: return false
        }
    }

    static func <(
        lhs: GhostBaseSendStylePageEntry,
        rhs: GhostBaseSendStylePageEntry
    ) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(
        presentationData: ItemListPresentationData,
        arguments: Any
    ) -> ListViewItem {
        let arguments =
            arguments as! GhostBaseSendStylePageArguments

        switch self {
        case let .preview(style):
            return JgrmSendStylePreviewItem(context: arguments.context,
                presentationData: arguments.context.sharedContext.currentPresentationData.with { $0 }.withUpdated(theme: presentationData.theme), style: style, sectionId: self.section)
        case let .option(_, value, title, selected):
            return ItemListCheckboxItem(
                presentationData: presentationData, systemStyle: .glass,
                title: title, style: .right, checked: selected,
                zeroSeparatorInsets: false, sectionId: self.section,
                action: { arguments.select(value) },
                attributedTitle: ghostBaseSendStyleAttributedText(style: value, text: title, color: presentationData.theme.list.itemPrimaryTextColor, size: presentationData.fontSize.itemListBaseFontSize)
            )
        }
    }
}

private func ghostBaseSendStylePageEntries(
    selected: String,
    strings: JgrmStrings
) -> [GhostBaseSendStylePageEntry] {
    let styles: [(String, String)] = [
        ("normal", strings.sendStyleNormal),
        ("bold", strings.sendStyleBold),
        ("italic", strings.sendStyleItalic),
        ("monospace", strings.sendStyleMonospace),
        ("strikethrough", strings.sendStyleStrikethrough),
        ("underline", strings.sendStyleUnderline),
        ("spoiler", strings.sendStyleSpoiler)
    ]

    return [.preview(selected)] + styles.enumerated().map { index, item in
        return .option(
            Int32(index),
            item.0,
            item.1,
            selected == item.0
        )
    }
}

private func ghostBaseSendStylePageController(
    context: AccountContext,
    selected: String,
    select: @escaping (String) -> Void
) -> ViewController {
    let selectedValue = Atomic(value: selected)
    let selectedPromise = ValuePromise(
        selected,
        ignoreRepeated: true
    )

    let arguments = GhostBaseSendStylePageArguments(
        context: context,
        select: { value in
            let updated = selectedValue.modify { _ in value }
            selectedPromise.set(updated)
            select(value)
        }
    )

    let signal = combineLatest(
        context.sharedContext.presentationData,
        selectedPromise.get()
    )
    |> deliverOnMainQueue
    |> map { presentationData, value
        -> (ItemListControllerState, (ItemListNodeState, Any)) in

        let itemPresentationData =
            ItemListPresentationData(presentationData)

        let controllerState = ItemListControllerState(
            presentationData: itemPresentationData,
            title: .text(presentationData.strings.jgrm.sendStyle),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(
                title: presentationData.strings.Common_Back
            ),
            animateChanges: false
        )

        let listState = ItemListNodeState(
            presentationData: itemPresentationData,
            entries: ghostBaseSendStylePageEntries(
                selected: value,
                strings: presentationData.strings.jgrm
            ),
            style: .blocks,
            ensureVisibleItemTag: nil,
            emptyStateItem: nil,
            animateChanges: false
        )

        return (
            controllerState,
            (listState, arguments as Any)
        )
    }

    let controller = ItemListController(context: context, state: signal)
    controller.alwaysSynchronous = true
    return controller
}

private func jgrmDownloadBoostController(context: AccountContext, selected: String, select: @escaping (String) -> Void) -> ViewController {
    let selectedPromise = ValuePromise(selected, ignoreRepeated: true)
    let arguments = GhostBaseSendStylePageArguments(context: context, select: { value in
        selectedPromise.set(value)
        select(value)
    })
    let signal = combineLatest(context.sharedContext.presentationData, selectedPromise.get())
    |> deliverOnMainQueue
    |> map { presentationData, value -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let strings = presentationData.strings.jgrm
        let options = [("off", strings.downloadBoostOff), ("medium", strings.downloadBoostMedium), ("maximum", strings.downloadBoostMaximum)]
        let entries: [GhostBaseSendStylePageEntry] = options.enumerated().map { index, option in
            return .option(Int32(index), option.0, option.1, value == option.0)
        }
        let state = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(strings.downloadBoost), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back), animateChanges: false)
        let list = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, ensureVisibleItemTag: nil, emptyStateItem: nil, animateChanges: false)
        return (state, (list, arguments as Any))
    }
    return ItemListController(context: context, state: signal)
}

private func ghostBaseSettingsPageController(
    context: AccountContext,
    page: GhostBaseSettingsPage
) -> ViewController {
    JgrmGhostModePolicy.shared.reload(accountPeerId: context.account.peerId.toInt64())
    let initialState = GhostBaseSettingsState.load(accountPeerId: context.account.peerId.toInt64())

    let statePromise = ValuePromise(initialState, ignoreRepeated: false)
    // Transient per-screen UI state: no account storage or runtime policy changes.
    // Default expanded: preserve all original visible Telegram settings rows.
    let initialInlineExpanded: Set<String> = [GhostBaseKey.profileEnabled]
    let inlineExpandedValue = Atomic(value: initialInlineExpanded)
    let inlineExpandedPromise = ValuePromise(initialInlineExpanded, ignoreRepeated: true)
    let stateValue = Atomic(value: initialState)
    let accountPeerId = context.account.peerId.toInt64()
    // Each pushed page owns a snapshot. Refresh it on appearance so retained
    // aliases display current values after back navigation without publishing
    // imports, polling, or writing settings merely by opening a page.
    let reloadSettings: () -> Void = {
        let refreshed = GhostBaseSettingsState.load(accountPeerId: accountPeerId)
        _ = stateValue.modify { _ in refreshed }
        statePromise.set(refreshed)
    }
    let jgrmImportRefreshSignal = jgrmSettingsImportRefreshSignal(
        accountPeerId: accountPeerId,
        reload: reloadSettings
    )
    // Retain the import observer through the controller's existing state
    // subscription without changing the arity or closure shape of whatever
    // combineLatest the release chain already uses.
    let premiumChanges: Signal<Void, NoError> = page == .localPremium ? Signal { subscriber in
        let observer = NotificationCenter.default.addObserver(forName: JgrmLocalPremiumPolicy.changed, object: nil, queue: .main) { _ in subscriber.putNext(()) }
        subscriber.putNext(())
        return ActionDisposable { NotificationCenter.default.removeObserver(observer) }
    } : .single(())
    // The Appearance preview is not a peer of the theme pipeline: the OLED and
    // plain-glass switches post their own notifications, so the page subscribes
    // to both, bumps the preview's update token and rebuilds, which rebuilds the
    // preview row with the switch applied. The observers live exactly as long as
    // this signal and are removed with it.
    let previewStyleChanges: Signal<Void, NoError> = page == .appearance ? Signal { subscriber in
        var observers: [NSObjectProtocol] = []
        for name in [JgrmOledTheme.didChangeNotification, JgrmPlainGlassPolicy.didChangeNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                jgrmInvalidatePreviewStyle()
                subscriber.putNext(())
            })
        }
        subscriber.putNext(())
        return ActionDisposable {
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
        }
    } : .single(())
    let jgrmImportRefreshStateSignal = combineLatest(
        combineLatest(combineLatest(statePromise.get(), context.jgrmLocalAppearance.updates, premiumChanges) |> map { state, _, _ in state }, previewStyleChanges) |> map { state, _ in state },
        jgrmImportRefreshSignal
    )
    |> map { (state: GhostBaseSettingsState, _: Void) -> GhostBaseSettingsState in state }

    let updateState: ((GhostBaseSettingsState) -> GhostBaseSettingsState) -> Void = { f in
        let updated = stateValue.modify { current in
            let next = f(current)

            jgrmPersistChangedSettings(
                accountPeerId: context.account.peerId.toInt64(),
                previous: current,
                current: next
            )

            return next
        }

        statePromise.set(updated)
    }

    var pushController: ((ViewController) -> Void)?

    var openDownloadBoostImpl: (() -> Void)?
    var openSendTextStyleImpl: (() -> Void)?

    let ghostBaseHiddenGiftsDisposable = MetaDisposable()
    let ghostBaseBotCapabilityDisposable = MetaDisposable()
    let ghostBaseBotDifferenceDisposable = MetaDisposable()
    let ghostBaseProfileIntelDisposable = MetaDisposable()
    let ghostBaseProfileIntel2Disposable = MetaDisposable()

    let ghostBaseHiddenGiftFormDisposable = MetaDisposable()
    let ghostBaseHiddenGiftPaymentDisposable = MetaDisposable()

    let refreshResearchPage: () -> Void = {
        statePromise.set(stateValue.with { $0 })
    }

    let runHiddenGiftsProbe: (
        EnginePeer.Id,
        String
    ) -> Void = { targetPeerId, targetLabel in
        let defaults = UserDefaults.standard

        defaults.set(
            "running",
            forKey: ghostBaseHiddenGiftsPrefix + "Status"
        )
        defaults.set(
            targetLabel,
            forKey: ghostBaseHiddenGiftsPrefix + "Target"
        )
        defaults.set(
            "",
            forKey: ghostBaseHiddenGiftsPrefix + "Report"
        )
        refreshResearchPage()

        let catalogSignal =
            context.engine.payments
            .ghostBaseFetchStarGiftsCatalogDirect()

        ghostBaseHiddenGiftsDisposable.set((
            catalogSignal
            |> mapToSignal {
                catalogResult -> Signal<[String], NoError> in

                var catalogById: [
                    Int64: (index: Int, gift: StarGift.Gift)
                ] = [:]

                let catalogHeader: String

                switch catalogResult {
                case let .catalog(list):
                    catalogHeader = """
                    DIRECT_CATALOG: success
                    hash: \(list.hashValue)
                    totalItems: \(list.items.count)
                    """

                    for (index, item) in list.items.enumerated() {
                        if case let .generic(gift) = item {
                            catalogById[gift.id] = (
                                index: index,
                                gift: gift
                            )
                        }
                    }

                case .notModified:
                    catalogHeader = """
                    DIRECT_CATALOG: notModified
                    hashRequested: 0
                    """

                case let .failed(error):
                    catalogHeader = """
                    DIRECT_CATALOG: failed
                    error: \(error)
                    """
                }

                let signals: [Signal<String, NoError>] =
                    ghostBaseHiddenGiftItems.map { name, giftId in

                        let checkSignal =
                            context.engine.payments
                            .checkCanSendStarGift(giftId: giftId)
                            |> map {
                                ghostBaseHiddenGiftCheckText($0)
                            }

                        let formProbe: (
                            Bool
                        ) -> Signal<
                            GhostBaseHiddenGiftFormProbeResult,
                            NoError
                        > = { includeUpgrade in
                            return context.engine.payments
                            .fetchBotPaymentForm(
                                source: .starGift(
                                    hideName: false,
                                    includeUpgrade: includeUpgrade,
                                    peerId: targetPeerId,
                                    giftId: giftId,
                                    text: nil,
                                    entities: nil
                                ),
                                themeParams: nil
                            )
                            |> map { form in
                                let prices =
                                    form.invoice.prices.map {
                                        "\($0.label)=\($0.amount)"
                                    }.joined(separator: ", ")

                                let total =
                                    form.invoice.prices.reduce(
                                        Int64(0),
                                        { $0 + $1.amount }
                                    )

                                let paymentBot =
                                    form.paymentBotId.map {
                                        String(describing: $0)
                                    } ?? "nil"

                                let provider =
                                    form.providerId.map {
                                        String(describing: $0)
                                    } ?? "nil"

                                let nativeProvider =
                                    form.nativeProvider?.name ?? "nil"

                                return GhostBaseHiddenGiftFormProbeResult(
                                    total: total,
                                    text: """
                                    success
                                    formId: \(form.id)
                                    currency: \(form.invoice.currency)
                                    total: \(total)
                                    prices: \(prices)
                                    isTest: \(form.invoice.isTest)
                                    passwordMissing: \(form.passwordMissing)
                                    canSaveCredentials: \(form.canSaveCredentials)
                                    paymentBotId: \(paymentBot)
                                    providerId: \(provider)
                                    nativeProvider: \(nativeProvider)
                                    urlPresent: \(form.url != nil)
                                    additionalMethods: \(form.additionalPaymentMethods.count)
                                    """
                                )
                            }
                            |> `catch` {
                                error -> Signal<
                                    GhostBaseHiddenGiftFormProbeResult,
                                    NoError
                                > in

                                return .single(
                                    GhostBaseHiddenGiftFormProbeResult(
                                        total: nil,
                                        text:
                                            ghostBaseHiddenGiftPaymentErrorText(
                                                error
                                            )
                                    )
                                )
                            }
                        }

                        let plainForm = formProbe(false)
                        let upgradedForm = formProbe(true)

                        return combineLatest(
                            checkSignal,
                            plainForm,
                            upgradedForm
                        )
                        |> map { check, plain, upgraded in
                            let catalogText: String

                            if let entry = catalogById[giftId] {
                                catalogText =
                                    ghostBaseHiddenGiftCatalogText(
                                        index: entry.index,
                                        gift: entry.gift
                                    )
                            } else {
                                catalogText = "catalog: absent"
                            }

                            let delta: String
                            if let plainTotal = plain.total,
                               let upgradedTotal = upgraded.total {
                                delta = String(
                                    upgradedTotal - plainTotal
                                )
                            } else {
                                delta = "n/a"
                            }

                            return """
                            \(name)
                            giftId: \(giftId)
                            \(catalogText)
                            checkCanSendGift: \(check)

                            plainForm:
                            \(plain.text)

                            includeUpgradeForm:
                            \(upgraded.text)

                            upgradeDelta: \(delta)
                            """
                        }
                    }

                return combineLatest(signals)
                |> map { lines in
                    return [catalogHeader] + lines
                }
            }
            |> deliverOnMainQueue
        ).start(next: { lines in
            defaults.set(
                "completed",
                forKey: ghostBaseHiddenGiftsPrefix + "Status"
            )
            defaults.set(
                lines.joined(separator: "\n\n"),
                forKey: ghostBaseHiddenGiftsPrefix + "Report"
            )
            defaults.set(
                ISO8601DateFormatter().string(from: Date()),
                forKey: ghostBaseHiddenGiftsPrefix + "Updated"
            )
            refreshResearchPage()
        }))
    }

    let selectHiddenGiftForSend: (
        Int
    ) -> Void = { index in
        guard !ghostBaseHiddenGiftSendState.isSending else {
            return
        }

        guard index >= 0,
              index < ghostBaseHiddenGiftItems.count else {
            ghostBaseHiddenGiftSendState.status =
                "Ошибка: индекс подарка вне диапазона."
            refreshResearchPage()
            return
        }

        let item = ghostBaseHiddenGiftItems[index]

        ghostBaseHiddenGiftSendState.giftName = item.0
        ghostBaseHiddenGiftSendState.giftId = item.1
        ghostBaseHiddenGiftSendState.firstConfirmed = false
        ghostBaseHiddenGiftSendState.status =
            "Подарок выбран: \(item.0), ID \(item.1)."

        refreshResearchPage()
    }

    let runHiddenGiftRealSend: () -> Void = {
        guard !ghostBaseHiddenGiftSendState.isSending else {
            return
        }

        guard ghostBaseHiddenGiftSendState.firstConfirmed,
              let giftName =
                ghostBaseHiddenGiftSendState.giftName,
              let giftId =
                ghostBaseHiddenGiftSendState.giftId,
              let targetPeerId =
                ghostBaseHiddenGiftSendState.targetPeerId else {
            ghostBaseHiddenGiftSendState.status =
                "Отправка заблокирована: нет полного подтверждения."
            refreshResearchPage()
            return
        }

        let hideName =
            ghostBaseHiddenGiftSendState.hideName

        let source: BotPaymentInvoiceSource = .starGift(
            hideName: hideName,
            includeUpgrade: false,
            peerId: targetPeerId,
            giftId: giftId,
            text: nil,
            entities: nil
        )

        ghostBaseHiddenGiftSendState.isSending = true
        ghostBaseHiddenGiftSendState.status =
            "Повторно получаем платёжную форму для \(giftName)…"
        refreshResearchPage()

        ghostBaseHiddenGiftFormDisposable.set((
            context.engine.payments.fetchBotPaymentForm(
                source: source,
                themeParams: nil
            )
            |> take(1)
            |> deliverOnMainQueue
        ).start(
            next: { form in
                let total = form.invoice.prices.reduce(
                    Int64(0),
                    { current, price in
                        current + price.amount
                    }
                )

                guard form.invoice.currency == "XTR" else {
                    ghostBaseHiddenGiftSendState.isSending = false
                    ghostBaseHiddenGiftSendState.firstConfirmed = false
                    ghostBaseHiddenGiftSendState.status =
                        "ОТМЕНЕНО: currency=\(form.invoice.currency), ожидалось XTR."
                    refreshResearchPage()
                    return
                }

                guard total == 50 else {
                    ghostBaseHiddenGiftSendState.isSending = false
                    ghostBaseHiddenGiftSendState.firstConfirmed = false
                    ghostBaseHiddenGiftSendState.status =
                        "ОТМЕНЕНО: сервер запросил \(total) Stars вместо 50."
                    refreshResearchPage()
                    return
                }

                guard !form.invoice.isTest else {
                    ghostBaseHiddenGiftSendState.isSending = false
                    ghostBaseHiddenGiftSendState.firstConfirmed = false
                    ghostBaseHiddenGiftSendState.status =
                        "ОТМЕНЕНО: сервер вернул тестовую форму."
                    refreshResearchPage()
                    return
                }

                ghostBaseHiddenGiftSendState.status =
                    "Форма подтверждена: 50 XTR. Выполняется единственный payment RPC."
                refreshResearchPage()

                ghostBaseHiddenGiftPaymentDisposable.set((
                    context.engine.payments.sendStarsPaymentForm(
                        formId: form.id,
                        source: source
                    )
                    |> take(1)
                    |> deliverOnMainQueue
                ).start(
                    next: { result in
                        ghostBaseHiddenGiftSendState.isSending = false
                        ghostBaseHiddenGiftSendState.firstConfirmed = false
                        ghostBaseHiddenGiftSendState.status =
                            ghostBaseHiddenGiftSendResultText(result)
                        refreshResearchPage()
                    },
                    error: { error in
                        ghostBaseHiddenGiftSendState.isSending = false
                        ghostBaseHiddenGiftSendState.firstConfirmed = false
                        ghostBaseHiddenGiftSendState.status =
                            "PAYMENT ERROR: "
                            + ghostBaseHiddenGiftSendErrorText(error)
                        refreshResearchPage()
                    }
                ))
            },
            error: { error in
                ghostBaseHiddenGiftSendState.isSending = false
                ghostBaseHiddenGiftSendState.firstConfirmed = false
                ghostBaseHiddenGiftSendState.status =
                    "FORM ERROR: "
                    + ghostBaseHiddenGiftPaymentErrorText(error)
                refreshResearchPage()
            }
        ))
    }

    let aboutVisibility = ValuePromise(false, ignoreRepeated: true)
    func aboutFeed(_ username: String) -> Signal<JgrmAboutChannelState, NoError> {
        // Project links do not subscribe to history views or channel polling.
        return .single(.unavailable)
    }
    let aboutChannelSignal = aboutFeed("JgrmApp")
    let aboutCommunitySignal = aboutFeed("JgrmCommunity")
    var openAboutChannelImpl: ((EnginePeer) -> Void)?
    var openProjectLinkImpl: ((String) -> Void)?
    var openSupportImpl: (() -> Void)?
    var presentPreviewImpl: ((ViewController) -> Void)?
    var sharePerformanceImpl: (() -> Void)?

    let arguments = GhostBaseSettingsArguments(
        context: context,
        openAboutChannel: { peer in
            openAboutChannelImpl?(peer)
        },
        runResearchAction: { action in
            if action == "settings2Support" { openSupportImpl?(); return }
            if action == "settings2GhostExceptions" { pushController?(jgrmGhostExceptionsController(context: context)); return }
            if action.hasPrefix("roundVideoKbps:") {
                if let value = Int(action.dropFirst("roundVideoKbps:".count)) {
                    UserDefaults.standard.set(value, forKey: "jgrm.RoundVideo.BitrateKbps")
                    reloadSettings()
                }
                return
            }
            if action == "appFontPicker" {
                pushController?(jgrmFontSettingsController(context: context))
                return
            }
            if action == "tdataImport" {
                pushController?(jgrmTdataImportController(context: context))
                return
            }
            if action == "https://t.me/JgrmApp" || action == "https://t.me/JgrmCommunity" || action == "https://github.com/jgrm/jgrm-iOS" {
                openProjectLinkImpl?(action)
                return
            }
            switch action {
            case "performanceStart":
                JgrmPerformanceDiagnostics.shared.start()
                JgrmRefreshIntervalProbe.shared.start()
            case "performanceStop":
                JgrmPerformanceDiagnostics.shared.stop()
            case "performanceCopy":
                UIPasteboard.general.string = JgrmPerformanceDiagnostics.shared.report()
            case "performanceShare":
                sharePerformanceImpl?()
            case "copyExtensionDiagnostics":
                UIPasteboard.general.string = BuildConfig.jgrmExtensionDiagnosticsReport()

            case "hiddenGiftsSelf":
                runHiddenGiftsProbe(
                    context.account.peerId,
                    "self: \(String(describing: context.account.peerId))"
                )

            case "hiddenGiftsOther":
                let controller =
                    context.sharedContext.makePeerSelectionController(
                        PeerSelectionControllerParams(
                            context: context,
                            filter: [
                                .onlyPrivateChats,
                                .excludeSavedMessages,
                                .removeSearchHeader,
                                .excludeRecent,
                                .doNotSearchMessages
                            ],
                            title: "Получатель Hidden Gifts"
                        )
                    )

                controller.peerSelected = {
                    [weak controller] peer, _ in
                    controller?.dismiss()
                    runHiddenGiftsProbe(
                        peer.id,
                        "user: \(String(describing: peer.id))"
                    )
                }

                pushController?(controller)

            case "hiddenGiftSendSelect0":
                selectHiddenGiftForSend(0)

            case "hiddenGiftSendSelect1":
                selectHiddenGiftForSend(1)

            case "hiddenGiftSendSelect2":
                selectHiddenGiftForSend(2)

            case "hiddenGiftSendSelect3":
                selectHiddenGiftForSend(3)

            case "hiddenGiftSendSelect4":
                selectHiddenGiftForSend(4)

            case "hiddenGiftSendSelect5":
                selectHiddenGiftForSend(5)

            case "hiddenGiftSendSelect6":
                selectHiddenGiftForSend(6)

            case "hiddenGiftSendSelect7":
                selectHiddenGiftForSend(7)

            case "hiddenGiftSendSelect8":
                selectHiddenGiftForSend(8)

            case "hiddenGiftSendSelf":
                guard !ghostBaseHiddenGiftSendState.isSending else {
                    break
                }

                ghostBaseHiddenGiftSendState.targetPeerId =
                    context.account.peerId
                ghostBaseHiddenGiftSendState.targetLabel =
                    "self: \(String(describing: context.account.peerId))"
                ghostBaseHiddenGiftSendState.firstConfirmed = false
                ghostBaseHiddenGiftSendState.status =
                    "Получатель выбран: собственный аккаунт."
                refreshResearchPage()

            case "hiddenGiftSendToggleHideName":
                guard !ghostBaseHiddenGiftSendState.isSending else {
                    break
                }

                ghostBaseHiddenGiftSendState.hideName.toggle()
                ghostBaseHiddenGiftSendState.firstConfirmed = false

                ghostBaseHiddenGiftSendState.status =
                    ghostBaseHiddenGiftSendState.hideName
                    ? "Имя отправителя будет скрыто."
                    : "Имя отправителя будет открыто."

                refreshResearchPage()

            case "hiddenGiftSendRecipient":
                guard !ghostBaseHiddenGiftSendState.isSending else {
                    break
                }

                let controller =
                    context.sharedContext.makePeerSelectionController(
                        PeerSelectionControllerParams(
                            context: context,
                            filter: [
                                .onlyPrivateChats,
                                .excludeSavedMessages,
                                .removeSearchHeader,
                                .excludeRecent,
                                .doNotSearchMessages
                            ],
                            title: "Получатель сезонного подарка"
                        )
                    )

                controller.peerSelected = {
                    [weak controller] peer, _ in
                    controller?.dismiss()

                    ghostBaseHiddenGiftSendState.targetPeerId =
                        peer.id
                    ghostBaseHiddenGiftSendState.targetLabel =
                        "user: \(String(describing: peer.id))"
                    ghostBaseHiddenGiftSendState.firstConfirmed =
                        false
                    ghostBaseHiddenGiftSendState.status =
                        "Получатель выбран: \(String(describing: peer.id))."

                    refreshResearchPage()
                }

                pushController?(controller)

            case "hiddenGiftSendConfirm":
                guard !ghostBaseHiddenGiftSendState.isSending,
                      ghostBaseHiddenGiftSendState.giftId != nil,
                      ghostBaseHiddenGiftSendState.targetPeerId != nil else {
                    ghostBaseHiddenGiftSendState.status =
                        "Сначала выберите подарок и получателя."
                    refreshResearchPage()
                    break
                }

                ghostBaseHiddenGiftSendState.firstConfirmed = true
                ghostBaseHiddenGiftSendState.status =
                    "Первое подтверждение принято. Проверьте данные и нажмите кнопку списания 50 Stars."
                refreshResearchPage()

            case "hiddenGiftSendPay":
                runHiddenGiftRealSend()

            case "hiddenGiftSendReset":
                guard !ghostBaseHiddenGiftSendState.isSending else {
                    break
                }

                ghostBaseHiddenGiftSendState =
                    GhostBaseHiddenGiftSendState()
                refreshResearchPage()

            case "botCapabilityProbe":
                let defaults = UserDefaults.standard

                defaults.set(
                    "running",
                    forKey:
                        ghostBaseBotCapabilityPrefix + "Status"
                )
                defaults.set(
                    "",
                    forKey:
                        ghostBaseBotCapabilityPrefix + "Report"
                )
                refreshResearchPage()

                ghostBaseBotCapabilityDisposable.set((
                    context.engine.peers
                    .ghostBaseBotCapabilityProbe()
                    |> take(1)
                    |> deliverOnMainQueue
                ).start(next: { report in
                    defaults.set(
                        "completed",
                        forKey:
                            ghostBaseBotCapabilityPrefix + "Status"
                    )
                    defaults.set(
                        report,
                        forKey:
                            ghostBaseBotCapabilityPrefix + "Report"
                    )
                    defaults.set(
                        ISO8601DateFormatter()
                            .string(from: Date()),
                        forKey:
                            ghostBaseBotCapabilityPrefix + "Updated"
                    )
                    refreshResearchPage()
                }))

            case "botDifferenceProbe":
                let defaults = UserDefaults.standard

                defaults.set(
                    "running",
                    forKey: ghostBaseBotDifferencePrefix + "Status"
                )
                defaults.set(
                    "",
                    forKey: ghostBaseBotDifferencePrefix + "Report"
                )
                refreshResearchPage()

                ghostBaseBotDifferenceDisposable.set((
                    context.engine.peers
                    .ghostBaseBotDifferenceProbe()
                    |> take(1)
                    |> deliverOnMainQueue
                ).start(next: { report in
                    defaults.set(
                        "completed",
                        forKey:
                            ghostBaseBotDifferencePrefix + "Status"
                    )
                    defaults.set(
                        report,
                        forKey:
                            ghostBaseBotDifferencePrefix + "Report"
                    )
                    defaults.set(
                        ISO8601DateFormatter()
                            .string(from: Date()),
                        forKey:
                            ghostBaseBotDifferencePrefix + "Updated"
                    )
                    refreshResearchPage()
                }))

            case "profileIntel1Probe", "profileIntel2Snapshot":
                // Research reports contain profile history too. They share the
                // exact account and deletion generation; old unbound research
                // keys are preserved but never assigned to an arbitrary account.
                guard let historyToken = jgrmLegacyProfileHistoryToken(account: context.account) else { break }
                let isSnapshot = action == "profileIntel2Snapshot"
                let prefix = isSnapshot ? ghostBaseProfileIntel2ScopedPrefix(token: historyToken) : ghostBaseProfileIntel1ScopedPrefix(token: historyToken)
                let target = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                JgrmLegacyProfileHistoryLifecycle.shared.enqueue(historyToken) { token in
                    guard let token else { return }
                    let defaults = UserDefaults.standard
                    if target.isEmpty {
                        defaults.set("failed: clipboard empty", forKey: prefix + "Status")
                    } else {
                        if !isSnapshot, let current = defaults.string(forKey: prefix + "Report"), !current.isEmpty {
                            defaults.set(current, forKey: prefix + "PreviousReport")
                            defaults.set(defaults.string(forKey: prefix + "Updated") ?? "none", forKey: prefix + "PreviousUpdated")
                        }
                        defaults.set(target, forKey: prefix + "Target")
                        defaults.set("running", forKey: prefix + "Status")
                        if !isSnapshot { defaults.set("", forKey: prefix + "Report") }
                    }
                    DispatchQueue.main.async {
                        if JgrmLegacyProfileHistoryLifecycle.shared.isCurrent(token) { refreshResearchPage() }
                    }
                }
                guard !target.isEmpty else { break }
                let signal = isSnapshot ? context.engine.peers.ghostBaseProfileIntel2Snapshot(username: target) : context.engine.peers.ghostBaseProfileIntelProbe(username: target)
                let disposable = isSnapshot ? ghostBaseProfileIntel2Disposable : ghostBaseProfileIntelDisposable
                disposable.set((signal |> take(1)).start(next: { report in
                    JgrmLegacyProfileHistoryLifecycle.shared.enqueue(historyToken) { token in
                        guard let token else { return }
                        let defaults = UserDefaults.standard
                        defaults.set("completed", forKey: prefix + "Status")
                        defaults.set(report, forKey: prefix + "Report")
                        defaults.set(ISO8601DateFormatter().string(from: Date()), forKey: prefix + "Updated")
                        DispatchQueue.main.async {
                            if JgrmLegacyProfileHistoryLifecycle.shared.isCurrent(token) { refreshResearchPage() }
                        }
                    }
                }))

            default:
                break
            }
        },
        updateBool: { key, value in
        if key == "settings2.retainedChats" {
            var configuration = JgrmRetentionRuntime.configuration(accountPeerId: context.account.peerId.toInt64())
            configuration.accountPolicy.retainExcludedChats = value
            do {
                try JgrmRetentionRuntime.save(configuration)
                statePromise.set(stateValue.with { $0 })
            } catch {
                // Keep the last persisted setting visible when a write fails.
                reloadSettings()
            }
            return
        }
        let premiumKeys: Set<String> = [JgrmAppIconAccess.preferenceKey, JgrmSponsoredContentPolicy.preferenceKey, JgrmTranslationSettings.preferenceKey, JgrmLocalPremiumPolicy.savedTagsKey, "jgrm.LocalPremium.EmojiStatus", "jgrm.LocalPremium.ProfileColors"]
        guard !premiumKeys.contains(key) || JgrmLocalPremiumPolicy.enabled else { return }
        updateState { state in
            var updated = state
            guard state.ghostEnabled || !jgrmGhostConfiguredFlags(state).keys.contains(key) else { return updated }

            switch key {
            case GhostBaseKey.ghostEnabled:
                updated.ghostEnabled = value
            case JgrmLocalPremiumPolicy.preferenceKey:
                UserDefaults.standard.set(value, forKey: JgrmLocalPremiumPolicy.preferenceKey)
                JgrmLocalPremiumPolicy.update(masterEnabled: value)
            case JgrmLocalPremiumPolicy.savedTagsKey:
                guard JgrmLocalPremiumPolicy.enabled else { return updated }
                UserDefaults.standard.set(value, forKey: JgrmLocalPremiumPolicy.scopedTagsKey(accountPeerId: accountPeerId))
                JgrmLocalPremiumPolicy.updateTags(accountPeerId: accountPeerId, enabled: value)
            case "jgrm.LocalPremium.EmojiStatus":
                guard JgrmLocalPremiumPolicy.enabled else { return updated }
                context.jgrmLocalAppearance.update { $0.emojiEnabled = value }
            case "jgrm.LocalPremium.ProfileColors":
                guard JgrmLocalPremiumPolicy.enabled else { return updated }
                context.jgrmLocalAppearance.update { $0.colorsEnabled = value }
            case JgrmAppIconAccess.preferenceKey:
                UserDefaults.standard.set(value, forKey: JgrmAppIconAccess.preferenceKey)
            case JgrmDefaultFolderSettings.preferenceKey:
                updated.unlockDefaultChatFolder = value
            case JgrmTranslationSettings.preferenceKey:
                updated.enhancedTranslation = value
            case GhostBaseKey.profileEnabled:
                updated.profileEnabled = value
            case GhostBaseKey.showIds:
                updated.showIds = value
                if value {
                    updated.profileEnabled = true
                }
            case GhostBaseKey.showDCs:
                updated.showDCs = value
                if value {
                    updated.profileEnabled = true
                }
            case GhostBaseKey.showRegistration:
                updated.showRegistration = value
                if value {
                    updated.profileEnabled = true
                }

            case GhostBaseKey.saveDeleted:
                updated.saveDeleted = value
            case GhostBaseKey.showDeleted:
                updated.showDeleted = value
            case GhostBaseKey.saveEditHistory:
                updated.saveEditHistory = value
            case GhostBaseKey.showEditHistory:
                updated.showEditHistory = value
            case GhostBaseKey.hideBlockedMessages:
                updated.hideBlockedMessages = value
            case GhostBaseKey.hideBlockedReactions:
                updated.hideBlockedReactions = value

            case GhostBaseKey.settingsTranslucency:
                updated.settingsTranslucency = value
            case GhostBaseKey.glassEnabled:
                updated.glassEnabled = value
            case GhostBaseKey.plainGlass:
                updated.plainGlass = value
                JgrmPlainGlassPolicy.setEnabled(value)
            case GhostBaseKey.oledMode:
                updated.oledMode = value
                JgrmOledTheme.setEnabled(value)
            case GhostBaseKey.wideChannelPosts:
                updated.wideChannelPosts = value
            case GhostBaseKey.confirmVoiceSend:
                updated.confirmVoiceSend = value
            case GhostBaseKey.confirmRoundVideo:
                updated.confirmRoundVideo = value
            case GhostBaseKey.confirmCalls:
                updated.confirmCalls = value
            case GhostBaseKey.hidePremiumSection:
                updated.hidePremiumSection = value
            case GhostBaseKey.hideDevicesSection:
                updated.hideDevicesSection = value
            case GhostBaseKey.hideSavedMessagesSection:
                updated.hideSavedMessagesSection = value
            case GhostBaseKey.hideInviteFriendsSection:
                updated.hideInviteFriendsSection = value
            case GhostBaseKey.hideProxySponsor:
                updated.hideProxySponsor = value
            case GhostBaseKey.hideEmptyStatePromo:
                updated.hideEmptyStatePromo = value
            case GhostBaseKey.hideAddToContacts:
                updated.hideAddToContacts = value
            case GhostBaseKey.hideGiftOrbits:
                updated.hideGiftOrbits = value
            case GhostBaseKey.hideBoost:
                updated.hideBoost = value
            case GhostBaseKey.hideTranslateBar:
                updated.hideTranslateBar = value
            case GhostBaseKey.hideSupportRows:
                updated.hideSupportRows = value
            case GhostBaseKey.hideSuggestions:
                updated.hideSuggestions = value
            case GhostBaseKey.hideServiceRows:
                updated.hideServiceRows = value
            case GhostBaseKey.hideRecentSearch:
                updated.hideRecentSearch = value
            case GhostBaseKey.hideGiftsTab:
                updated.hideGiftsTab = value
            case GhostBaseKey.hideStoryRing:
                updated.hideStoryRing = value
            case GhostBaseKey.hideMentions:
                updated.hideMentions = value
            case GhostBaseKey.hideStoryBar:
                updated.hideStoryBar = value
            case GhostBaseKey.doubleTapEdit:
                updated.doubleTapEdit = value
            case GhostBaseKey.storiesHidden:
                updated.storiesHidden = value
            case GhostBaseKey.hideVoiceButton:
                updated.hideVoiceButton = value
            case GhostBaseKey.hidePickerCamera:
                updated.hidePickerCamera = value
            case GhostBaseKey.hideCameraSwipe:
                updated.hideCameraSwipe = value

            case GhostBaseKey.profileAvatarBlur:
                updated.profileAvatarBlur = value

            case GhostBaseKey.profileAnimatedBackground:
                updated.profileAnimatedBackground = value
            case GhostBaseKey.profileBlurTint:
                updated.profileBlurTint = value

            case GhostBaseKey.profileBlurReduced:
                updated.profileBlurReduced = value

            case GhostBaseKey.deletedPortableReplies:
                updated.deletedPortableReplies = value

            case GhostBaseKey.preserveDeletedMedia:
                updated.preserveDeletedMedia = value

            case GhostBaseKey.showRamUnderClock:
                updated.showRamUnderClock = value

            case GhostBaseKey.messageSeconds:
                updated.messageSeconds = value

            case GhostBaseKey.hideOwnPhone:
                updated.hideOwnPhone = value

            case JgrmSponsoredContentPolicy.preferenceKey:
                updated.removeSponsored = value
            case GhostBaseKey.chatSave:
                updated.chatSave = value
            case GhostBaseKey.chatCopy:
                updated.chatCopy = value
            case GhostBaseKey.chatForward:
                updated.chatForward = value
            case GhostBaseKey.allowScreenshots:
                updated.allowScreenshots = value
            case GhostBaseKey.allowScreenRecording:
                updated.allowScreenRecording = value
            case GhostBaseKey.oneTimeScreenshots:
                updated.oneTimeScreenshots = value
            case GhostBaseKey.oneTimeScreenRecording:
                updated.oneTimeScreenRecording = value
            case GhostBaseKey.oneTimeSave:
                updated.oneTimeSave = value
            case GhostBaseKey.storySave:
                updated.storySave = value
            case GhostBaseKey.localStarsEnabled:
                updated.localStarsEnabled = value
            case GhostBaseKey.readMessages:
                updated.readMessages = value

            case GhostBaseKey.typingActions:
                updated.typingActions = value
            case GhostBaseKey.recordingActions:
                updated.recordingActions = value
            case GhostBaseKey.uploadingActions:
                updated.uploadingActions = value
            case GhostBaseKey.stickerActivity:
                updated.stickerActivity = value
            case GhostBaseKey.gameActivity:
                updated.gameActivity = value
            case GhostBaseKey.emojiActivity:
                updated.emojiActivity = value

            case GhostBaseKey.presence:
                updated.presence = value


            case GhostBaseKey.scheduledSend:
                updated.scheduledSend = value

            case GhostBaseKey.protectedEnabled:
                updated.protectedEnabled = value
                updated.protectedGalleryShare = value
                updated.protectedGallerySave = value
                updated.protectedGalleryCopy = value
                updated.chatSave = value
                updated.chatCopy = value
                updated.chatForward = value
                updated.allowScreenshots = value
                updated.allowScreenRecording = value
                updated.oneTimeScreenshots = value
                updated.oneTimeScreenRecording = value
                updated.oneTimeSave = value
                updated.storySave = value
            case GhostBaseKey.protectedGalleryShare:
                updated.protectedGalleryShare = value
                updated.protectedEnabled = updated.protectedGalleryShare || updated.protectedGallerySave || updated.protectedGalleryCopy

            case GhostBaseKey.protectedGallerySave:
                updated.protectedGallerySave = value
                updated.protectedEnabled = updated.protectedGalleryShare || updated.protectedGallerySave || updated.protectedGalleryCopy

            case GhostBaseKey.protectedGalleryCopy:
                updated.protectedGalleryCopy = value
                updated.protectedEnabled = updated.protectedGalleryShare || updated.protectedGallerySave || updated.protectedGalleryCopy

            default:
                break
            }

            if !updated.protectedGalleryShare && !updated.protectedGallerySave && !updated.protectedGalleryCopy && !updated.chatSave && !updated.chatCopy && !updated.chatForward && !updated.allowScreenshots && !updated.allowScreenRecording && !updated.oneTimeScreenshots && !updated.oneTimeScreenRecording && !updated.oneTimeSave && !updated.storySave {
                updated.protectedEnabled = false
            } else if updated.protectedGalleryShare || updated.protectedGallerySave || updated.protectedGalleryCopy || updated.chatSave || updated.chatCopy || updated.chatForward || updated.allowScreenshots || updated.allowScreenRecording || updated.oneTimeScreenshots || updated.oneTimeScreenRecording || updated.oneTimeSave || updated.storySave {
                updated.protectedEnabled = true
            }

            if updated.ghostEnabled != state.ghostEnabled || updated.presence != state.presence {
                context.account.shouldKeepOnlinePresence.set(.single(false))
                if !(updated.ghostEnabled && updated.presence) {
                    context.account.shouldKeepOnlinePresence.set(.single(true))
                }
            }
            return updated
        }
    }, openPage: { selectedPage in
        if selectedPage == .dataAndBackup {
            pushController?(jgrmDataAndBackupController(context: context))
        } else if selectedPage == .gram {
            pushController?(jgrmGramEditorController(context: context))
        } else if selectedPage == .stars {
            pushController?(jgrmStarsEditorController(context: context))

        } else {
            pushController?(
                ghostBaseSettingsPageController(
                    context: context,
                    page: selectedPage
                )
            )
        }
    }, openDownloadBoost: {
        openDownloadBoostImpl?()
    }, openSendTextStyle: {
        openSendTextStyleImpl?()
    }, toggleInlineDisclosure: { key in
        let next = inlineExpandedValue.modify { current -> Set<String> in
            var updated = current
            if updated.contains(key) { updated.remove(key) }
            else { updated.insert(key) }
            return updated
        }
        inlineExpandedPromise.set(next)
    }, presentPreviewController: { previewController in
        presentPreviewImpl?(previewController)
    })

    let performanceChanges: Signal<Int, NoError> = page == .about ? Signal { subscriber in
        let observer = NotificationCenter.default.addObserver(forName: JgrmPerformanceDiagnostics.snapshotChanged, object: nil, queue: .main) { _ in subscriber.putNext(0) }
        subscriber.putNext(0)
        return ActionDisposable { NotificationCenter.default.removeObserver(observer) }
    } : .single(0)

    if page == .localPremium {
        let presentation = context.sharedContext.currentPresentationData.with { $0 }
        let botPreference = UserDefaults.standard.bool(forKey: "jgrm.BotAccount.\(accountPeerId)")
        let initial = jgrmLocalPremiumSections(context: context, state: stateValue.with { $0 }, strings: presentation.strings.jgrm, isBotAccount: botPreference)
        let updates = combineLatest(context.sharedContext.presentationData, jgrmImportRefreshStateSignal,
            context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId)))
        |> map { presentation, state, peer -> [JgrmLocalPremiumSection] in
            let persistentBot = UserDefaults.standard.bool(forKey: "jgrm.BotAccount.\(accountPeerId)")
            let isBot: Bool
            if case let .user(user)? = peer { isBot = persistentBot || user.botInfo != nil }
            else { isBot = persistentBot }
            return jgrmLocalPremiumSections(context: context, state: state, strings: presentation.strings.jgrm, isBotAccount: isBot)
        }
        weak var screen: ViewController?
        let premium = jgrmLocalPremiumSettingsController(context: context,
            title: presentation.strings.jgrm.localPremium, initial: initial, updates: updates,
            onWillAppear: reloadSettings, action: { key, value in
                if let value {
                    arguments.updateBool(key, value)
                } else if key == "downloadBoost", JgrmLocalPremiumPolicy.enabled {
                    let picker = jgrmDownloadBoostController(context: context, selected: stateValue.with { $0.downloadBoost }, select: { mode in
                        guard JgrmLocalPremiumPolicy.enabled else { return }
                        updateState { current in var updated = current; updated.downloadBoost = mode; return updated }
                    })
                    screen?.push(picker)
                }
            })
        screen = premium
        return premium
    }

    let stateAndDisclosure = combineLatest(jgrmImportRefreshStateSignal, inlineExpandedPromise.get(), aboutVisibility.get())
    let signal = combineLatest(
        context.sharedContext.presentationData,
        stateAndDisclosure,
        aboutChannelSignal,
        aboutCommunitySignal,
        performanceChanges,
        context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
    )
    |> deliverOnMainQueue
    |> map { presentationData, stateAndInline, aboutChannelState, aboutCommunityState, _, ownPeer
        -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let state = stateAndInline.0
        let inlineExpanded = stateAndInline.1
        let persistentBotAccount = UserDefaults.standard.bool(forKey: "jgrm.BotAccount.\(context.account.peerId.toInt64())")
        let isBotAccount: Bool
        if case let .user(user)? = ownPeer {
            isBotAccount = user.botInfo != nil || persistentBotAccount
        } else {
            isBotAccount = persistentBotAccount
        }
        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text(page.localizedTitle(presentationData.strings.jgrm)),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
        )

        let listState = ItemListNodeState(
            presentationData: ItemListPresentationData(presentationData),
            entries: ghostBaseSettingsEntries(
                state: state,
                context: context,
                page: page,
                isBotAccount: isBotAccount,
                strings: presentationData.strings.jgrm,
                aboutChannelState: aboutChannelState,
                aboutCommunityState: aboutCommunityState,
                inlineExpanded: inlineExpanded,
                dateTimeFormat: presentationData.dateTimeFormat
            ),
            style: .blocks,
            headerItem: nil,
            animateChanges: page == .home || page == .ghostMode
        )

        return (controllerState, (listState, arguments))
    }

    let controller = JgrmDiagnosticSettingsController(
        context: context,
        state: signal
    )
    if page == .messages { controller.alwaysSynchronous = true }
    controller.refreshSettingsOnAppearance = reloadSettings
    controller.aboutVisibilityChanged = { visible in aboutVisibility.set(visible) }
    controller.diagnosticRoute = page == .about ? "about" : "settingsSubpage"
    sharePerformanceImpl = { [weak controller] in
        guard let root = controller?.view.window?.rootViewController else { return }
        var presenter = root
        while let next = presenter.presentedViewController { presenter = next }
        let activity = UIActivityViewController(activityItems: [JgrmPerformanceDiagnostics.shared.report()], applicationActivities: nil)
        if let popover = activity.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1.0, height: 1.0)
            popover.permittedArrowDirections = []
        }
        presenter.present(activity, animated: true)
    }

    presentPreviewImpl = { [weak controller] previewController in
        controller?.present(previewController, in: .window(.root))
    }

    openSupportImpl = { [weak controller] in
        controller?.present(jgrmDonationController(context: context), in: .window(.root))
    }

    openProjectLinkImpl = { [weak controller] url in
        guard let controller, let navigationController = controller.navigationController as? NavigationController else { return }
        context.sharedContext.openExternalUrl(
            context: context,
            urlContext: .generic,
            url: url,
            forceExternal: false,
            presentationData: context.sharedContext.currentPresentationData.with { $0 },
            navigationController: navigationController,
            dismissInput: { [weak controller] in controller?.view.endEditing(true) }
        )
    }

    openAboutChannelImpl = { [weak controller] peer in
        guard let navigationController = controller?.navigationController
            as? NavigationController else {
            return
        }
        context.sharedContext.navigateToChatController(
            NavigateToChatControllerParams(
                navigationController: navigationController,
                context: context,
                chatLocation: .peer(peer)
            )
        )
    }

    openDownloadBoostImpl = { [weak controller] in
        guard JgrmLocalPremiumPolicy.enabled else { return }
        let picker = jgrmDownloadBoostController(context: context, selected: stateValue.with { $0.downloadBoost }, select: { mode in
            guard JgrmLocalPremiumPolicy.enabled else { return }
            updateState { current in
                var updated = current
                updated.downloadBoost = mode
                return updated
            }
        })
        controller?.push(picker)
    }

    openSendTextStyleImpl = { [weak controller] in
        let selected = stateValue.with {
            $0.sendTextStyle
        }

        let styleController =
            ghostBaseSendStylePageController(
                context: context,
                selected: selected,
                select: { style in
                    updateState { current in
                        var updated = current
                        updated.sendTextStyle = style
                        return updated
                    }
                }
            )

        controller?.push(styleController)
    }

    pushController = { [weak controller] target in
        controller?.push(target)
    }

    return controller
}
