import Foundation
import UIKit
import Display
import TelegramUIPreferences

private func jgrmOledColor(_ value: UInt32) -> UIColor {
    return UIColor(red: CGFloat((value >> 16) & 0xFF) / 255.0, green: CGFloat((value >> 8) & 0xFF) / 255.0, blue: CGFloat(value & 0xFF) / 255.0, alpha: 1.0)
}

private enum JgrmOledThemeCache {
    static let lock = NSLock()
    static weak var base: PresentationTheme?
    static var transformed: PresentationTheme?
}

extension PresentationTheme {
    /// The true-black variant of the current dark theme. Applied only when the
    /// theme is actually dark, is enabled in settings and has not been transformed yet.
    public func jgrmOledThemeIfEnabled() -> PresentationTheme {
        guard JgrmOledTheme.isEnabled, self.overallDarkAppearance else {
            return self
        }
        JgrmOledThemeCache.lock.lock()
        defer { JgrmOledThemeCache.lock.unlock() }
        if JgrmOledThemeCache.base === self, let cached = JgrmOledThemeCache.transformed {
            return cached
        }

        let black = jgrmOledColor(0x000000)
        let elevated = jgrmOledColor(0x0a0a0a)
        let highlighted = jgrmOledColor(0x161616)

        let list = self.list.withUpdated(
            blocksBackgroundColor: black,
            modalBlocksBackgroundColor: black,
            plainBackgroundColor: black,
            modalPlainBackgroundColor: black,
            itemBlocksBackgroundColor: elevated,
            itemModalBlocksBackgroundColor: elevated,
            itemHighlightedBackgroundColor: highlighted
        )
        let chatList = self.chatList.withUpdated(
            backgroundColor: black,
            itemBackgroundColor: black,
            pinnedItemBackgroundColor: elevated,
            itemHighlightedBackgroundColor: highlighted,
            pinnedItemHighlightedBackgroundColor: highlighted,
            itemSelectedBackgroundColor: highlighted,
            pinnedSearchBarColor: elevated,
            regularSearchBarColor: elevated,
            sectionHeaderFillColor: black
        )
        let rootController = self.rootController.withUpdated(
            tabBar: self.rootController.tabBar.withUpdated(backgroundColor: black),
            navigationBar: self.rootController.navigationBar.withUpdated(
                blurredBackgroundColor: black,
                opaqueBackgroundColor: black,
                segmentedBackgroundColor: elevated
            )
        )
        let actionSheet = self.actionSheet.withUpdated(
            opaqueItemBackgroundColor: elevated,
            itemBackgroundColor: elevated,
            inputBackgroundColor: elevated
        )
        let contextMenu = self.contextMenu.withUpdated(
            backgroundColor: elevated,
            itemBackgroundColor: elevated
        )
        let inAppNotification = self.inAppNotification.withUpdated(fillColor: elevated)

        let theme = PresentationTheme(
            name: self.name,
            index: self.index,
            referenceTheme: self.referenceTheme,
            overallDarkAppearance: self.overallDarkAppearance,
            intro: self.intro,
            passcode: self.passcode,
            rootController: rootController,
            list: list,
            chatList: chatList,
            chat: self.chat,
            actionSheet: actionSheet,
            contextMenu: contextMenu,
            inAppNotification: inAppNotification,
            chart: self.chart,
            preview: self.preview
        )
        theme.forceSync = self.forceSync
        theme.starGift = self.starGift

        JgrmOledThemeCache.base = self
        JgrmOledThemeCache.transformed = theme
        return theme
    }
}
