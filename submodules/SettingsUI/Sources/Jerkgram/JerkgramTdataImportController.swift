import Foundation
import UIKit
import Display
import SwiftSignalKit
import ItemListUI
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import LegacyMediaPickerUI

private final class JerkgramTdataImportPageArguments {
    let perform: (String) -> Void

    init(perform: @escaping (String) -> Void) {
        self.perform = perform
    }
}

private enum JerkgramTdataImportPageEntry: ItemListNodeEntry {
    case header(Int32, String)
    case action(Int32, Int32, String, String)
    case account(Int32, Int32, String)
    case info(Int32, Int32, String)

    var section: ItemListSectionId {
        switch self {
        case let .header(section, _), let .action(section, _, _, _), let .account(section, _, _), let .info(section, _, _):
            return section
        }
    }

    var stableId: Int32 {
        switch self {
        case let .header(section, _):
            return section * 1000
        case let .action(section, index, _, _):
            return section * 1000 + index
        case let .account(section, index, _):
            return section * 1000 + index
        case let .info(section, index, _):
            return section * 1000 + index
        }
    }

    static func ==(lhs: JerkgramTdataImportPageEntry, rhs: JerkgramTdataImportPageEntry) -> Bool {
        switch (lhs, rhs) {
        case let (.header(ls, lt), .header(rs, rt)):
            return ls == rs && lt == rt
        case let (.action(ls, li, lt, la), .action(rs, ri, rt, ra)):
            return ls == rs && li == ri && lt == rt && la == ra
        case let (.account(ls, li, lt), .account(rs, ri, rt)):
            return ls == rs && li == ri && lt == rt
        case let (.info(ls, li, lt), .info(rs, ri, rt)):
            return ls == rs && li == ri && lt == rt
        default:
            return false
        }
    }

    static func <(lhs: JerkgramTdataImportPageEntry, rhs: JerkgramTdataImportPageEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! JerkgramTdataImportPageArguments
        switch self {
        case let .header(_, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .action(_, _, title, actionId):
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
                    arguments.perform(actionId)
                }
            )
        case let .account(_, _, text):
            return ItemListTextItem(
                presentationData: presentationData,
                text: .plain(text),
                sectionId: self.section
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

private func jerkgramTdataImportPageEntries(accounts: [JerkgramTdataAccount], strings: PresentationStrings, status: String?) -> [JerkgramTdataImportPageEntry] {
    let ru = strings.jerkgram.languageCode.hasPrefix("ru")
    var entries: [JerkgramTdataImportPageEntry] = []

    entries.append(.header(0, ru ? "Папка tdata" : "tdata Folder"))
    entries.append(.action(0, 1, ru ? "Выбрать папку tdata…" : "Choose tdata Folder…", "choose"))
    entries.append(.info(0, 1, ru
        ? "Скопируйте папку tdata из Telegram Desktop на устройство (Файлы или iCloud Drive) и выберите её здесь."
        : "Copy the tdata folder from Telegram Desktop to the device (Files or iCloud Drive) and choose it here."))
    entries.append(.info(0, 2, ru
        ? "Поддерживается tdata без пароля, а также старый пароль (PBKDF2). Argon2id/scrypt-пароли пока не поддерживаются."
        : "tdata without a passcode is supported, as is the legacy PBKDF2 passcode. Argon2id/scrypt passcodes are not supported yet."))

    if let status = status {
        entries.append(.info(0, 3, status))
    }

    if !accounts.isEmpty {
        entries.append(.header(1, ru ? "Найденные аккаунты" : "Found Accounts"))
        var index: Int32 = 1
        for account in accounts {
            let title = ru
                ? "Аккаунт \(account.index + 1) · ID \(account.userId) · DC \(account.datacenterId)"
                : "Account \(account.index + 1) · ID \(account.userId) · DC \(account.datacenterId)"
            entries.append(.account(1, index, title))
            index += 1
        }
        entries.append(.action(2, 1, ru ? "Добавить аккаунты" : "Add Accounts", "import"))
        entries.append(.info(2, 1, ru
            ? "Аккаунты добавятся сразу. Переключиться на них можно в меню аккаунтов."
            : "The accounts are added right away. Switch to them from the account menu."))
    }

    return entries
}

func jerkgramTdataImportController(context: AccountContext) -> ViewController {
    let accountsPromise = ValuePromise<[JerkgramTdataAccount]>([], ignoreRepeated: true)
    let statusPromise = ValuePromise<String?>(nil, ignoreRepeated: true)
    var chooseFolderImpl: (() -> Void)?
    var importImpl: (() -> Void)?

    let arguments = JerkgramTdataImportPageArguments(perform: { action in
        if action == "choose" {
            chooseFolderImpl?()
        } else {
            importImpl?()
        }
    })

    let signal = combineLatest(
        context.sharedContext.presentationData,
        accountsPromise.get(),
        statusPromise.get()
    )
    |> deliverOnMainQueue
    |> map { presentationData, accounts, status -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let ru = presentationData.strings.jerkgram.languageCode.hasPrefix("ru")
        let itemPresentationData = ItemListPresentationData(presentationData)
        let controllerState = ItemListControllerState(
            presentationData: itemPresentationData,
            title: .text(ru ? "Импорт из tdata" : "Import from tdata"),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back),
            animateChanges: false
        )
        let listState = ItemListNodeState(
            presentationData: itemPresentationData,
            entries: jerkgramTdataImportPageEntries(accounts: accounts, strings: presentationData.strings, status: status),
            style: .blocks,
            ensureVisibleItemTag: nil,
            emptyStateItem: nil,
            animateChanges: true
        )
        return (controllerState, (listState, arguments as Any))
    }

    let controller = ItemListController(context: context, state: signal)
    controller.alwaysSynchronous = true

    var parsedAccounts: [JerkgramTdataAccount] = []
    var importDisposable: Disposable?

    chooseFolderImpl = { [weak controller] in
        guard let controller = controller else {
            return
        }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let picker = legacyICloudFilePicker(
            theme: presentationData.theme,
            mode: .import,
            documentTypes: ["public.folder", "public.item"],
            completionAfterDismissal: true,
            completion: { urls in
                guard let url = urls.first else {
                    return
                }
                statusPromise.set(presentationData.strings.jerkgram.languageCode.hasPrefix("ru") ? "Читаю tdata…" : "Reading tdata…")
                DispatchQueue.global(qos: .userInitiated).async {
                    let result = Result { try JerkgramTdataReader.readAccounts(directory: url) }
                    DispatchQueue.main.async {
                        switch result {
                        case let .success(accounts):
                            parsedAccounts = accounts
                            accountsPromise.set(accounts)
                            statusPromise.set(presentationData.strings.jerkgram.languageCode.hasPrefix("ru")
                                ? "Найдено аккаунтов: \(accounts.count)"
                                : "Accounts found: \(accounts.count)")
                        case let .failure(error):
                            parsedAccounts = []
                            accountsPromise.set([])
                            let ru = context.sharedContext.currentPresentationData.with { $0 }.strings.jerkgram.languageCode.hasPrefix("ru")
                            let message: String
                            if let error = error as? JerkgramTdataError {
                                switch error {
                                case .passcodeProtected:
                                    message = ru
                                        ? "Папка tdata защищена паролем. Импорт tdata с паролем пока не поддерживается."
                                        : "This tdata folder is passcode-protected. Passcode-protected import is not supported yet."
                                case .unsupportedPasscodeWrap:
                                    message = ru
                                        ? "Пароль tdata использует Argon2id/scrypt — такой вариант пока не поддерживается."
                                        : "The tdata passcode uses Argon2id/scrypt, which is not supported yet."
                                case .noKeyFile:
                                    message = ru
                                        ? "В папке нет key_datas. Выберите саму папку tdata, а не её содержимое."
                                        : "No key_datas in the folder. Choose the tdata folder itself, not its contents."
                                default:
                                    message = ru ? "Не удалось прочитать tdata: \(error.jerkgramDescription)" : "Could not read tdata: \(error.jerkgramDescription)"
                                }
                            } else {
                                message = ru ? "Не удалось прочитать tdata." : "Could not read tdata."
                            }
                            statusPromise.set(message)
                        }
                    }
                }
            }
        )
        picker.jerkgramSettingsScope = false
        controller.present(picker, in: .window(.root), with: nil)
    }

    importImpl = { [weak controller] in
        guard let controller = controller, !parsedAccounts.isEmpty else {
            return
        }
        let accounts = parsedAccounts
        importDisposable?.dispose()
        importDisposable = (JerkgramTdataImporter.importAccounts(context: context, accounts: accounts)
        |> deliverOnMainQueue).start(next: { result in
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let ru = presentationData.strings.jerkgram.languageCode.hasPrefix("ru")
            var text: String
            if result.addedCount > 0 {
                text = ru
                    ? "Добавлено: \(result.addedCount). Аккаунт появится в меню аккаунтов; переключитесь на него вручную."
                    : "Added: \(result.addedCount). The account will appear in the account menu; switch to it manually."
            } else {
                text = ru ? "Такие аккаунты уже добавлены." : "These accounts are already added."
            }
            if result.skippedCount > 0 {
                text += ru ? "\nПропущено уже добавленных: \(result.skippedCount)." : "\nSkipped already added: \(result.skippedCount)."
            }
            let alert = textAlertController(
                context: context,
                title: ru ? "Импорт аккаунтов" : "Account Import",
                text: text,
                actions: [
                    TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
                ]
            )
            controller.present(alert, in: .window(.root), with: nil)
        })
    }

    return controller
}
