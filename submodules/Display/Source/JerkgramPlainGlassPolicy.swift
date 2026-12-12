import Foundation
import UIKit

/// Global switch that replaces every Liquid Glass surface (UIKit's iOS 26
/// `UIGlassEffect` and the mesh-displaced custom glass) with a plain, strongly
/// blurred backdrop.
public enum JerkgramPlainGlassPolicy {
    public static let key = "jerkgram.Appearance.PlainGlass"
    public static let didChangeNotification = Notification.Name("JerkgramPlainGlassChanged")

    /// The blur radius of the plain backdrop: the strongest the backdrop layer
    /// takes without turning the surface into an opaque wall.
    public static let maximumBlurRadius: Double = 30.0

    private static let lock = NSLock()
    private static var cachedValue: Bool?

    /// Default off: the app keeps its Liquid Glass surfaces.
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
        GhostBaseGlassStyle.invalidateVisualEnvironment()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: GhostBaseGlassStyle.settingsStyleDidChange, object: nil)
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
