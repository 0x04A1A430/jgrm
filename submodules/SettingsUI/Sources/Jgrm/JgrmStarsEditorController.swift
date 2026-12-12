import Foundation
import Dispatch
import Display
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI
import AccountContext

private let jgrmStarsEnabledKey = "jgrm.Stars.LocalBalance.Enabled"
private let jgrmStarsAmountKey = "jgrm.Stars.LocalBalance.Amount"

private struct JgrmStarsDraftState: Equatable {
    var enabled: Bool
    var amount: String
}

private final class JgrmStarsEditorArguments {
    let context: AccountContext
    let setEnabled: (Bool) -> Void
    let setAmount: (String) -> Void
    let applyPreset: (Int64) -> Void

    init(context: AccountContext, setEnabled: @escaping (Bool) -> Void, setAmount: @escaping (String) -> Void, applyPreset: @escaping (Int64) -> Void) {
        self.context = context
        self.setEnabled = setEnabled
        self.setAmount = setAmount
        self.applyPreset = applyPreset
    }
}

private enum JgrmStarsEditorEntry: ItemListNodeEntry {
    case balance(String, String)
    case toggle(Int32, String, Bool)
    case input(Int32, String, String)
    case preset(Int32, String, Int64)
    case info(Int32, String)

    var section: ItemListSectionId {
        switch self {
        case .balance: return 0
        case .toggle, .input: return 1
        case .preset: return 2
        case .info: return 3
        }
    }

    var stableId: Int32 {
        switch self {
        case .balance: return -1
        case let .toggle(id, _, _), let .input(id, _, _), let .preset(id, _, _), let .info(id, _): return id
        }
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        return lhs.stableId == rhs.stableId && String(describing: lhs) == String(describing: rhs)
    }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.stableId < rhs.stableId }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! JgrmStarsEditorArguments
        switch self {
        case let .balance(amount, status):
            return JgrmLocalBalanceHeaderItem(presentationData: arguments.context.sharedContext.currentPresentationData.with { $0 }, currency: .stars, amount: amount, status: status)
        case let .toggle(_, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData, systemStyle: .glass, title: title, value: value,
                maximumNumberOfLines: 0, sectionId: self.section, style: .blocks,
                updated: { arguments.setEnabled($0) }, action: { arguments.setEnabled(!value) }
            )
        case let .input(_, title, value):
            return ItemListSingleLineInputItem(
                presentationData: presentationData, systemStyle: .glass,
                title: NSAttributedString(string: title, textColor: presentationData.theme.list.itemPrimaryTextColor),
                text: value, placeholder: "0", type: .regular(capitalization: false, autocorrection: false),
                returnKeyType: .done, alignment: .right, spacing: 16.0,
                clearType: .onFocus, maxLength: 20, selectAllOnFocus: true,
                sectionId: self.section,
                textUpdated: { arguments.setAmount(jgrmSanitizeStarsDraft($0)) },
                shouldUpdateText: { jgrmIsValidStarsDraft($0) }, action: {}
            )
        case let .preset(_, title, value):
            return ItemListActionItem(
                presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic,
                alignment: .center, sectionId: self.section, style: .blocks,
                action: { arguments.applyPreset(value) }
            )
        case let .info(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private func jgrmIsValidStarsDraft(_ text: String) -> Bool {
    let value = text.replacingOccurrences(of: ",", with: ".")
    guard value.count <= 20, value.filter({ $0 == "." }).count <= 1 else { return false }
    return value.allSatisfy { ("0"..."9").contains(String($0)) || $0 == "." || $0 == " " || $0 == "\u{00a0}" }
}

private func jgrmSanitizeStarsDraft(_ text: String) -> String {
    return text.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{00a0}", with: "").replacingOccurrences(of: ",", with: ".")
}

private func jgrmSavedStarsAmount(_ text: String) -> String? {
    let value = text.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{00a0}", with: "").replacingOccurrences(of: ",", with: ".")
    guard !value.isEmpty, value.count <= 20, !value.hasSuffix("."),
        value.allSatisfy({ ("0"..."9").contains(String($0)) || $0 == "." }) else { return nil }
    let parts = value.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count <= 2, let whole = Int64(parts[0].isEmpty ? "0" : String(parts[0])), whole >= 0 else { return nil }
    return String(whole) + (parts.count == 2 ? "." + String(parts[1].prefix(9)) : "")
}

private func jgrmStarsPreset(_ current: String, delta: Int64) -> String {
    let whole = current.split(separator: ".", maxSplits: 1).first.flatMap { Int64($0) } ?? 0
    let (next, overflow) = whole.addingReportingOverflow(delta)
    return String(overflow ? (delta >= 0 ? Int64.max : 0) : max(0, next))
}

private final class JgrmStarsAutosave {
    private var saved: JgrmStarsDraftState
    private var latest: JgrmStarsDraftState
    private var cancelPending: (() -> Void)?
    private var generation: UInt64 = 0
    private let commit: (JgrmStarsDraftState) -> Void
    private let schedule: (@escaping () -> Void) -> (() -> Void)

    init(initial: JgrmStarsDraftState, commit: @escaping (JgrmStarsDraftState) -> Void, schedule: @escaping (@escaping () -> Void) -> (() -> Void) = { action in
        let item = DispatchWorkItem(block: action)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
        return { item.cancel() }
    }) {
        self.saved = initial
        self.latest = initial
        self.commit = commit
        self.schedule = schedule
    }

    func update(_ draft: JgrmStarsDraftState) {
        let next = JgrmStarsDraftState(enabled: draft.enabled, amount: jgrmSavedStarsAmount(draft.amount) ?? self.latest.amount)
        guard next != self.latest else { return }
        self.latest = next
        self.generation &+= 1
        self.cancelPending?()
        self.cancelPending = nil
        guard next != self.saved else { return }
        let generation = self.generation
        self.cancelPending = self.schedule { [weak self] in
            guard let self, self.generation == generation else { return }
            self.flush()
        }
    }

    func flush() {
        self.generation &+= 1
        self.cancelPending?()
        self.cancelPending = nil
        guard self.latest != self.saved else { return }
        self.saved = self.latest
        self.commit(self.saved)
    }

    deinit {
        self.flush()
    }
}

private func jgrmCommitStarsDraft(accountPeerId: Int64, state: JgrmStarsDraftState) {
    let defaults = UserDefaults.standard
    let amount = jgrmSanitizeStarsDraft(state.amount)
    defaults.set(state.enabled, forKey: jgrmStarsEnabledKey)
    defaults.set(amount, forKey: jgrmStarsAmountKey)
    defaults.set(state.enabled, forKey: "jgrm.account.\(accountPeerId).setting.\(jgrmStarsEnabledKey)")
    defaults.set(amount, forKey: "jgrm.account.\(accountPeerId).setting.\(jgrmStarsAmountKey)")
}

public func jgrmStarsEditorController(context: AccountContext) -> ViewController {
    let accountPeerId = context.account.peerId.toInt64()
    let scopedEnabled = "jgrm.account.\(accountPeerId).setting.\(jgrmStarsEnabledKey)"
    let scopedAmount = "jgrm.account.\(accountPeerId).setting.\(jgrmStarsAmountKey)"
    let defaults = UserDefaults.standard
    let initial = JgrmStarsDraftState(
        enabled: (defaults.object(forKey: scopedEnabled) as? Bool) ?? defaults.bool(forKey: jgrmStarsEnabledKey),
        amount: (defaults.string(forKey: scopedAmount) ?? defaults.string(forKey: jgrmStarsAmountKey)).flatMap(jgrmSavedStarsAmount) ?? "0"
    )
    let autosave = JgrmStarsAutosave(initial: initial, commit: { value in
        jgrmCommitStarsDraft(accountPeerId: accountPeerId, state: value)
    })
    let stateValue = Atomic(value: initial)
    let statePromise = ValuePromise(initial, ignoreRepeated: true)
    var controller: ItemListController?

    func update(_ transform: (inout JgrmStarsDraftState) -> Void) {
        let value = stateValue.modify { current in
            var current = current
            transform(&current)
            return current
        }
        statePromise.set(value)
        autosave.update(value)
    }

    let arguments = JgrmStarsEditorArguments(
        context: context,
        setEnabled: { value in update { $0.enabled = value } },
        setAmount: { value in update { $0.amount = value } },
        applyPreset: { value in update { $0.amount = jgrmStarsPreset($0.amount, delta: value) } }
    )

    let signal = combineLatest(context.sharedContext.presentationData, statePromise.get())
    |> deliverOnMainQueue
    |> map { presentationData, state -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let strings = presentationData.strings.jgrm
        let amount = JgrmLocalBalancePresentation.formattedAmount(raw: state.amount, dateTimeFormat: presentationData.dateTimeFormat)
        let status = JgrmLocalBalancePresentation.status(enabled: state.enabled, languageCode: strings.jgrm.languageCode)
        let entries: [JgrmStarsEditorEntry] = [
            .balance(amount, status),
            .toggle(2, strings.localStarsBalance, state.enabled),
            .input(3, strings.starsBalance, state.amount),
            .preset(4, "+ 100 Stars", 100),
            .preset(5, "+ 1 000 Stars", 1000),
            .preset(6, "+ 10 000 Stars", 10000),
            .info(7, strings.starsEditorHint)
        ]
        return (
            ItemListControllerState(
                presentationData: ItemListPresentationData(presentationData), title: .text(strings.starsBalance),
                leftNavigationButton: nil, rightNavigationButton: nil,
                backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
            ),
            (ItemListNodeState(
                presentationData: ItemListPresentationData(presentationData), entries: entries,
                style: .blocks,
                animateChanges: false
            ), arguments as Any)
        )
    }
    controller = ItemListController(context: context, state: signal)
    controller?.jgrmPreparesInheritedSettingsSurface = true
    controller?.willDisappear = { _ in autosave.flush() }
    return controller!
}
