import Foundation
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData
import ChatListUI
import ChatListFilterTabContainerNode
import ChatListV2Model

// The folders' password protection ("double bottom"): a folder with a code set opens only after Face ID (when enabled
// and available) or its 4-digit code (`JerkgramFolderLock`, `JerkgramFolderLockPrompt` in ChatListUI). The lock state
// lives in UserDefaults and the prompt knows nothing about folders; this file ties both to the screen.
extension ChatListV2Screen {
    /// A folder with a code set that this app run has not unlocked yet.
    func jerkgramFolderNeedsUnlock(_ id: ChatListV2FolderId) -> Bool {
        guard let filterId = id.filterId else {
            return false
        }
        return JerkgramFolderLock.isLocked(filterId: filterId, accountPeerId: self.context.account.peerId)
    }

    /// Asks for the folder's code (Face ID first when it is on); `completion(true)` once the gate is passed.
    func jerkgramPresentFolderLockPrompt(filterId: Int32, completion: @escaping (Bool) -> Void) {
        JerkgramFolderLockFlow.presentUnlock(
            filterId: filterId,
            accountPeerId: self.context.account.peerId,
            presentationData: self.presentationData,
            present: { [weak self] controller in
                self?.present(controller, in: .window(.root))
            },
            completion: completion
        )
    }

    /// "Unlock default chat folder": the folder the chat list starts on opens through the same prompt as a tab's tap
    /// (Face ID first when it is switched on) instead of being left behind on All Chats. `reloadFolders` names the
    /// folder; this runs once the screen and its pager are on screen, and `viewDidAppear` asks again for a folder that
    /// arrived before that. A cancelled prompt leaves the user on All Chats.
    func jerkgramPresentPendingStartupUnlock() {
        guard let filterId = self.jerkgramPendingStartupUnlock else {
            return
        }
        guard case .chatList(groupId: .root) = self.location, !self.isSideList, !self.previewing, self.view.window != nil, self.shared.switchToFolder != nil else {
            return
        }
        self.jerkgramPendingStartupUnlock = nil
        guard JerkgramFolderLock.defaultFolderLockRequired(filterId: filterId, accountPeerId: self.context.account.peerId) else {
            return
        }
        self.selectTab(id: .filter(filterId), switchToChatsIfNeeded: false)
    }
}
