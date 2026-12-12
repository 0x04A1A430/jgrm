import Foundation
import UIKit
import TelegramPresentationData

// MARK: Jgrm ANALYTICS_V3_BRIDGE
// Snapshot installation evidence before migration and account writes, but wait
// until migration completes before initializing the sole telemetry collector.
final class JgrmAnalyticsV3Bridge {
    static let shared = JgrmAnalyticsV3Bridge()
    private var bootstrapped = false
    private var initialized = false
    private var installationEvidence: JgrmAnalyticsV3.InstallationEvidence = .unknown
    private var preferenceObserver: NSObjectProtocol?
    private var preferenceWillDisableObserver: NSObjectProtocol?
    private static let enabledKey = "jgrm.telemetry.anonymous.enabled"
    private static let legacyKeys = [
        "jgrm.telemetry.secret.v1", "jgrm.telemetry.firstDate.v1",
        "jgrm.telemetry.installReceipt.v1", "jgrm.telemetry.installReported.v1",
        "jgrm.telemetry.lastSuccess.v1", "jgrm.telemetry.lastAttempt.v2",
        "jgrm.telemetry.opens.day", "jgrm.telemetry.opens.count",
        "jgrm.telemetry.anonymous.enabled", "jgrm.runtime.namespaceMigration.v1"
    ]

    private static var enabled: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: Self.enabledKey) == nil ? true : defaults.bool(forKey: Self.enabledKey)
    }

    func bootstrap(appGroupURL: URL?) {
        guard !self.bootstrapped else { return }
        self.bootstrapped = true
        let defaults = UserDefaults.standard
        let userDirectories = [FileManager.SearchPathDirectory.documentDirectory, .applicationSupportDirectory].compactMap {
            FileManager.default.urls(for: $0, in: .userDomainMask).first
        }
        self.installationEvidence = JgrmAnalyticsV3InstallationProbe.classify(
            bundleIdentityAvailable: Bundle.main.bundleIdentifier != nil,
            legacyEvidence: Self.legacyKeys.contains { defaults.object(forKey: $0) != nil },
            appGroupURL: appGroupURL,
            userDirectories: userDirectories
        )
        // Device model and region were optional fields in the existing v3
        // envelope; do not collect or submit them from the app.
        JgrmAnalyticsV3.shared.configure(metadata: JgrmAnalyticsV3.Metadata(
            appVersion: JgrmReleaseIdentity.technicalVersion,
            build: JgrmReleaseIdentity.build,
            osVersion: UIDevice.current.systemVersion,
            osMajor: ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        ))
    }

    // Called after the legacy defaults namespace migration, before lifecycle
    // events. No initialization or persistent collector writes before consent
    // migration (an old OFF must not transiently become ON).
    func synchronizeConsent() {
        if !self.initialized {
            self.initialized = true
            JgrmAnalyticsV3.shared.initialize(enabled: Self.enabled, evidence: self.installationEvidence)
            self.preferenceWillDisableObserver = NotificationCenter.default.addObserver(
                forName: Notification.Name("JgrmTelemetryPreferenceWillDisable"), object: nil, queue: nil
            ) { _ in
                JgrmAnalyticsV3.shared.stopSendingImmediately()
            }
            self.preferenceObserver = NotificationCenter.default.addObserver(
                forName: Notification.Name("JgrmTelemetryPreferenceChanged"), object: nil, queue: nil
            ) { _ in
                JgrmAnalyticsV3.shared.setEnabled(Self.enabled)
            }
        } else {
            JgrmAnalyticsV3.shared.setEnabled(Self.enabled)
        }
    }

    func didBecomeActive() { JgrmAnalyticsV3.shared.didBecomeActive() }
    func didResignActive() { JgrmAnalyticsV3.shared.didResignActive() }
    func didEnterBackground() { JgrmAnalyticsV3.shared.didEnterBackground() }
}
