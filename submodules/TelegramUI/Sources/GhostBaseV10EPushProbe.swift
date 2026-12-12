import Foundation
import TelegramCore

enum GhostBaseV10EPushProbe {
    static func record(_ name: String, amount: Int = 1) { JgrmPushProbe.record(name, amount: amount) }
    static func set(_ key: String, _ value: String) { JgrmPushProbe.set(key, value) }
    static func preview(_ value: String, limit: Int = 160) -> String { "error" }
}
