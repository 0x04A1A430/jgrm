import Foundation

/// Bitrate of recorded video messages (round videos). Read by the CameraNeo
/// writer each time it prepares an output, so a change applies to the next
/// recording without a restart.
public enum JerkgramRoundVideoSettings {
    public static let bitrateKey = "jerkgram.RoundVideo.BitrateKbps"

    public static let minimumKbps = 200
    public static let maximumKbps = 20000

    /// Presets offered in the settings screen, in kbit/s.
    public static let presets: [Int] = [600, 1200, 2500, 5000]

    public static var bitrateKbps: Int {
        let stored = UserDefaults.standard.object(forKey: self.bitrateKey) as? Int ?? 1200
        return min(self.maximumKbps, max(self.minimumKbps, stored))
    }

    /// Bits per second, the unit `AVVideoAverageBitRateKey` takes.
    public static var bitrate: Int {
        return self.bitrateKbps * 1000
    }

    public static func setBitrateKbps(_ value: Int) {
        UserDefaults.standard.set(min(self.maximumKbps, max(self.minimumKbps, value)), forKey: self.bitrateKey)
    }
}

