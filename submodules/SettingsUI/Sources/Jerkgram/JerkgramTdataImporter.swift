import Foundation
import SwiftSignalKit
import AccountContext
import TelegramCore
import Postbox

struct JerkgramTdataImportResult {
    let addedCount: Int
    let skippedCount: Int
}

/// Turns a parsed `tdata` account into a regular authorized account record.
///
/// The app restores an authorized session from the `.backupData` record
/// attribute: on the first open of the new account's Postbox it writes the
/// `AuthorizedAccountState` and the `persistent:datacenterAuthInfoById`
/// keychain entry from the backup data.
enum JerkgramTdataImporter {
    static func importAccounts(context: AccountContext, accounts: [JerkgramTdataAccount]) -> Signal<JerkgramTdataImportResult, NoError> {
        let accountManager = context.sharedContext.accountManager
        return accountManager.transaction { transaction -> JerkgramTdataImportResult in
            let records = transaction.getRecords()
            var maxOrder: Int32 = 0
            var existingUserIds = Set<Int64>()
            for record in records {
                for attribute in record.attributes {
                    switch attribute {
                    case let .sortOrder(sortOrder):
                        maxOrder = max(maxOrder, sortOrder.order)
                    case let .backupData(backupData):
                        if let data = backupData.data {
                            existingUserIds.insert(data.peerId)
                        }
                    default:
                        break
                    }
                }
            }

            var addedCount = 0
            var skippedCount = 0
            for account in accounts {
                if existingUserIds.contains(account.userId) {
                    skippedCount += 1
                    continue
                }
                var additionalKeys: [Int32: AccountBackupData.DatacenterKey] = [:]
                for (datacenterId, key) in account.additionalKeys {
                    additionalKeys[datacenterId] = AccountBackupData.DatacenterKey(
                        id: datacenterId,
                        keyId: JerkgramTdataCrypto.keyId(for: key),
                        key: key
                    )
                }
                let backupData = AccountBackupData(
                    masterDatacenterId: account.datacenterId,
                    peerId: account.userId,
                    masterDatacenterKey: account.authKey,
                    masterDatacenterKeyId: account.keyId,
                    notificationEncryptionKeyId: nil,
                    notificationEncryptionKey: nil,
                    additionalDatacenterKeys: additionalKeys
                )
                maxOrder += 1
                let recordId = transaction.createRecord([
                    .environment(AccountEnvironmentAttribute(environment: .production)),
                    .sortOrder(AccountSortOrderAttribute(order: maxOrder)),
                    .backupData(AccountBackupDataAttribute(data: backupData))
                ])
                existingUserIds.insert(account.userId)
                if transaction.getCurrent() == nil {
                    transaction.setCurrentId(recordId)
                }
                addedCount += 1
            }
            return JerkgramTdataImportResult(addedCount: addedCount, skippedCount: skippedCount)
        }
    }
}
