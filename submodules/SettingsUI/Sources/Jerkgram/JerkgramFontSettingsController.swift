import Foundation
import UIKit
import Display
import SwiftSignalKit
import ItemListUI
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import LegacyMediaPickerUI

private final class JerkgramFontPageArguments {
    let context: AccountContext
    let select: (String?) -> Void
    let importFont: () -> Void

    init(context: AccountContext, select: @escaping (String?) -> Void, importFont: @escaping () -> Void) {
        self.context = context
        self.select = select
        self.importFont = importFont
    }
}

/// One row of the app font screen: a named family, the import action, or a hint.
private enum JerkgramFontPageEntry: ItemListNodeEntry {
    case option(Int32, Int32, String, String, Bool)
    case importAction(Int32, Int32, String)
    case info(Int32, Int32, String)

    var section: ItemListSectionId {
        switch self {
        case let .option(section, _, _, _, _):
            return section
        case let .importAction(section, _, _):
            return section
        case let .info(section, _, _):
            return section
        }
    }

    var stableId: Int32 {
        switch self {
        case let .option(section, index, _, _, _):
            return section * 1000 + index
        case let .importAction(section, index, _):
            return section * 1000 + index
        case let .info(section, index, _):
            return section * 1000 + index
        }
    }

    static func ==(lhs: JerkgramFontPageEntry, rhs: JerkgramFontPageEntry) -> Bool {
        switch (lhs, rhs) {
        case let (.option(ls, li, lv, lt, lc), .option(rs, ri, rv, rt, rc)):
            return ls == rs && li == ri && lv == rv && lt == rt && lc == rc
        case let (.importAction(ls, li, lt), .importAction(rs, ri, rt)):
            return ls == rs && li == ri && lt == rt
        case let (.info(ls, li, lt), .info(rs, ri, rt)):
            return ls == rs && li == ri && lt == rt
        default:
            return false
        }
    }

    static func <(lhs: JerkgramFontPageEntry, rhs: JerkgramFontPageEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! JerkgramFontPageArguments
        switch self {
        case let .option(_, _, value, title, selected):
            let family = value.isEmpty ? nil : value
            return ItemListCheckboxItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                style: .right,
                checked: selected,
                zeroSeparatorInsets: false,
                sectionId: self.section,
                action: {
                    arguments.select(family)
                }
            )
        case let .importAction(_, _, title):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                attributedTitle: NSAttributedString(string: title, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: presentationData.theme.list.itemAccentColor),
                label: "",
                labelStyle: .text,
                sectionId: self.section,
                style: .blocks,
                disclosureStyle: .none,
                action: {
                    arguments.importFont()
                }
            )
        case let .info(_, _, text):
            return ItemListTextItem(
                presentationData: presentationData,
                text: .plain(text),
                sectionId: self.section
            )
        }
    }
}

private func jerkgramFontPageEntries(selected: String?, strings: PresentationStrings) -> [JerkgramFontPageEntry] {
    let ru = strings.jerkgram.languageCode.hasPrefix("ru")
    var entries: [JerkgramFontPageEntry] = []

    let selectedFamily = (selected?.isEmpty ?? true) ? nil : selected
    entries.append(.option(0, 0, "", ru ? "Системный" : "System", selectedFamily == nil))

    var index: Int32 = 1
    for family in JerkgramAppFont.availableFamilies {
        let title: String
        if JerkgramAppFont.supportsInterfaceScripts(family: family) {
            title = family
        } else {
            title = "\(family) ⚠︎"
        }
        entries.append(.option(0, index, family, title, selectedFamily == family))
        index += 1
    }

    entries.append(.importAction(1, 1, ru ? "Импортировать файл шрифта…" : "Import Font File…"))
    entries.append(.info(2, 1, ru
        ? "Поддерживаются файлы .ttf, .otf и .ttc. Шрифт копируется в приложение и остаётся доступен после перезапуска."
        : "Fonts in .ttf, .otf and .ttc are supported. The file is copied into the app and stays available after a restart."))
    entries.append(.info(2, 2, ru
        ? "⚠︎ — в шрифте нет кириллицы: часть текста может не отображаться."
        : "⚠︎ marks a font without Cyrillic coverage: some text may not be displayed."))
    entries.append(.info(2, 3, ru
        ? "Новый шрифт применяется к приложению сразу. Если какой-то экран остался со старым шрифтом, перезапустите приложение."
        : "The new font is applied immediately. If a screen still shows the old font, restart the app."))
    return entries
}

func jerkgramFontSettingsController(context: AccountContext) -> ViewController {
    let selectedPromise = ValuePromise<String?>(JerkgramAppFont.family, ignoreRepeated: true)
    var importImpl: (() -> Void)?

    let arguments = JerkgramFontPageArguments(
        context: context,
        select: { family in
            JerkgramAppFont.family = family
            selectedPromise.set(JerkgramAppFont.family)
        },
        importFont: {
            importImpl?()
        }
    )

    let signal = combineLatest(
        context.sharedContext.presentationData,
        selectedPromise.get()
    )
    |> deliverOnMainQueue
    |> map { presentationData, selected -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let ru = presentationData.strings.jerkgram.languageCode.hasPrefix("ru")
        let itemPresentationData = ItemListPresentationData(presentationData)
        let controllerState = ItemListControllerState(
            presentationData: itemPresentationData,
            title: .text(ru ? "Шрифт приложения" : "App Font"),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back),
            animateChanges: false
        )
        let listState = ItemListNodeState(
            presentationData: itemPresentationData,
            entries: jerkgramFontPageEntries(selected: selected, strings: presentationData.strings),
            style: .blocks,
            ensureVisibleItemTag: nil,
            emptyStateItem: nil,
            animateChanges: false
        )
        return (controllerState, (listState, arguments as Any))
    }

    let controller = ItemListController(context: context, state: signal)
    controller.alwaysSynchronous = true

    importImpl = { [weak controller] in
        guard let controller = controller else {
            return
        }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let picker = legacyICloudFilePicker(
            theme: presentationData.theme,
            mode: .import,
            documentTypes: ["public.truetype-font", "public.opentype-font", "public.data"],
            completionAfterDismissal: true,
            completion: { urls in
                guard let url = urls.first else {
                    return
                }
                do {
                    let family = try JerkgramAppFont.importFont(from: url)
                    JerkgramAppFont.family = family
                    selectedPromise.set(family)
                } catch {
                    let ru = context.sharedContext.currentPresentationData.with { $0 }.strings.jerkgram.languageCode.hasPrefix("ru")
                    let alert = textAlertController(
                        context: context,
                        title: ru ? "Не удалось добавить шрифт" : "Could Not Add Font",
                        text: ru
                            ? "Выберите файл .ttf, .otf или .ttc с корректным шрифтом."
                            : "Choose a valid .ttf, .otf or .ttc font file.",
                        actions: [
                            TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
                        ]
                    )
                    controller.present(alert, in: .window(.root), with: nil)
                }
            }
        )
        picker.jerkgramSettingsScope = false
        controller.present(picker, in: .window(.root), with: nil)
    }

    return controller
}
