import Foundation
import UIKit

/// Global switch that renders the dark appearance with true-black surfaces
/// (an OLED theme): pure black list/chat-list/navigation backgrounds instead of
/// the greys of the built-in dark theme.
public enum JerkgramOledTheme {
    public static let key = "jerkgram.Appearance.OledMode"
    public static let didChangeNotification = Notification.Name("JerkgramOledThemeChanged")

    private static let lock = NSLock()
    private static var cachedValue: Bool?

    /// Default off: the app keeps the stock dark surfaces.
    public static var isEnabled: Bool {
        self.lock.lock()
        if let cached = self.cachedValue {
            self.lock.unlock()
            return cached
        }
        self.lock.unlock()
        let value = UserDefaults.standard.bool(forKey: self.key)
        self.lock.lock()
        self.cachedValue = value
        self.lock.unlock()
        return value
    }

    public static func setEnabled(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: self.key)
        self.lock.lock()
        let changed = self.cachedValue != value
        self.cachedValue = value
        self.lock.unlock()
        guard changed else {
            return
        }
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: self.didChangeNotification, object: nil)
        }
    }

    /// Picks up a value written by another path (settings import, relocation).
    public static func reloadFromDefaults() {
        let value = UserDefaults.standard.bool(forKey: self.key)
        self.lock.lock()
        let changed = self.cachedValue != value
        self.cachedValue = value
        self.lock.unlock()
        guard changed else {
            return
        }
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: self.didChangeNotification, object: nil)
        }
    }
}
