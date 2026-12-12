import Foundation
import CryptoKit
import TelegramCore

// BEGIN JERKGRAM FOLDER LOCK
/// Password protection for chat folders ("double bottom"): a folder with a code set can only be entered after Face ID
/// (when enabled and available) or the 4-digit code. The code is stored as a salted SHA256 hex digest in
/// `UserDefaults.standard`; nothing secret is kept in memory beyond the per-session set of folders already unlocked.
///
/// Keys: `jerkgram.account.<peerId>.jerkgram.FolderLock.<filterId>.code` and `.biometrics`.
/// Every change posts `JerkgramFolderLock.changed` on the main thread.
public enum JerkgramFolderLock {
    /// A code or the Face ID switch of a folder changed.
    public static let changed = Notification.Name("JerkgramFolderLockChanged")

    private static let stateLock = NSLock()
    /// Folders unlocked for this app run (`markUnlocked`); a new run asks again.
    private static var unlockedFilters = Set<Int32>()

    private static func baseKey(filterId: Int32, accountPeerId: PeerId) -> String {
        return "jerkgram.account.\(accountPeerId.toInt64()).jerkgram.FolderLock.\(filterId)"
    }

    private static func codeKey(filterId: Int32, accountPeerId: PeerId) -> String {
        return baseKey(filterId: filterId, accountPeerId: accountPeerId) + ".code"
    }

    private static func biometricsKey(filterId: Int32, accountPeerId: PeerId) -> String {
        return baseKey(filterId: filterId, accountPeerId: accountPeerId) + ".biometrics"
    }

    /// The stored digest of `code`: SHA256 of `salt + ":" + code`, salt = "jerkgram.folder." + peerId + "." + filterId.
    private static func digest(_ code: String, filterId: Int32, accountPeerId: PeerId) -> String {
        let salt = "jerkgram.folder.\(accountPeerId.toInt64()).\(filterId)"
        let hash = SHA256.hash(data: Data((salt + ":" + code).utf8))
        return hash.map { String(format: "%02x", Int($0)) }.joined()
    }

    private static func postChanged() {
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// A folder with a code set.
    public static func hasLock(filterId: Int32, accountPeerId: PeerId) -> Bool {
        return UserDefaults.standard.string(forKey: codeKey(filterId: filterId, accountPeerId: accountPeerId)) != nil
    }

    /// A folder with a code set that this app run has not unlocked yet.
    public static func isLocked(filterId: Int32, accountPeerId: PeerId) -> Bool {
        return hasLock(filterId: filterId, accountPeerId: accountPeerId) && !gatePassed(filterId: filterId, accountPeerId: accountPeerId)
    }

    /// "Unlock default chat folder" (`JerkgramDefaultFolderSettings`): the folder the chat list starts on is protected
    /// by the code configured for it, so opening it goes through this lock flow (Face ID first when switched on).
    public static func defaultFolderLockRequired(filterId: Int32, accountPeerId: PeerId) -> Bool {
        guard JerkgramDefaultFolderSettings.enabled(accountPeerId: accountPeerId.toInt64()) else {
            return false
        }
        return isLocked(filterId: filterId, accountPeerId: accountPeerId)
    }

    /// Sets (or clears, with `nil`) the folder's 4-digit code. Setting a code relocks the folder; clearing the code
    /// also clears the Face ID switch.
    public static func setCode(_ code: String?, filterId: Int32, accountPeerId: PeerId) {
        let defaults = UserDefaults.standard
        if let code, !code.isEmpty {
            defaults.set(digest(code, filterId: filterId, accountPeerId: accountPeerId), forKey: codeKey(filterId: filterId, accountPeerId: accountPeerId))
            markRelocked(filterId: filterId)
        } else {
            defaults.removeObject(forKey: codeKey(filterId: filterId, accountPeerId: accountPeerId))
            defaults.removeObject(forKey: biometricsKey(filterId: filterId, accountPeerId: accountPeerId))
            markRelocked(filterId: filterId)
        }
        postChanged()
    }

    /// The entered code matches the stored one.
    public static func verify(code: String, filterId: Int32, accountPeerId: PeerId) -> Bool {
        guard let stored = UserDefaults.standard.string(forKey: codeKey(filterId: filterId, accountPeerId: accountPeerId)) else {
            return false
        }
        return stored == digest(code, filterId: filterId, accountPeerId: accountPeerId)
    }

    /// Face ID was switched on for the folder (only possible with a code set).
    public static func biometricsEnabled(filterId: Int32, accountPeerId: PeerId) -> Bool {
        guard hasLock(filterId: filterId, accountPeerId: accountPeerId) else {
            return false
        }
        return UserDefaults.standard.bool(forKey: biometricsKey(filterId: filterId, accountPeerId: accountPeerId))
    }

    public static func setBiometrics(_ enabled: Bool, filterId: Int32, accountPeerId: PeerId) {
        guard hasLock(filterId: filterId, accountPeerId: accountPeerId) else {
            return
        }
        let defaults = UserDefaults.standard
        if enabled {
            defaults.set(true, forKey: biometricsKey(filterId: filterId, accountPeerId: accountPeerId))
        } else {
            defaults.removeObject(forKey: biometricsKey(filterId: filterId, accountPeerId: accountPeerId))
        }
        postChanged()
    }

    /// The gate for `filterId` was passed this run.
    public static func gatePassed(filterId: Int32, accountPeerId: PeerId) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return unlockedFilters.contains(filterId)
    }

    /// The folder was opened after Face ID or its code.
    public static func markUnlocked(filterId: Int32) {
        stateLock.lock()
        let inserted = unlockedFilters.insert(filterId).inserted
        stateLock.unlock()
        if inserted {
            postChanged()
        }
    }

    /// Asks for the code again the next time the folder is entered.
    public static func relock(filterId: Int32) {
        markRelocked(filterId: filterId)
        postChanged()
    }

    private static func markRelocked(filterId: Int32) {
        stateLock.lock()
        unlockedFilters.remove(filterId)
        stateLock.unlock()
    }
}
// END JERKGRAM FOLDER LOCK
