import Foundation
import UIKit
import CoreText

/// App-wide font override (Jerkgram). A family chosen here replaces the system
/// font for regular-design text; serif, monospace and camera designs keep their
/// own faces. Fonts imported by the user are copied into the app's Documents
/// directory and registered persistently, so they survive relaunches.
public enum JerkgramAppFont {
    public static let familyKey = "jerkgram.Appearance.FontFamily"
    public static let importedFamiliesKey = "jerkgram.Appearance.ImportedFontFamilies"
    public static let changedNotification = Notification.Name("JerkgramAppFontChanged")

    /// Families offered by the picker, besides the system font and imported ones.
    public static let suggestedFamilies: [String] = [
        "Avenir Next",
        "Baskerville",
        "Charter",
        "Cochin",
        "Didot",
        "Futura",
        "Georgia",
        "Gill Sans",
        "Helvetica Neue",
        "Hoefler Text",
        "Menlo",
        "Optima",
        "Palatino",
        "Times New Roman",
        "Trebuchet MS",
        "Verdana"
    ]

    private static let fontsDirectoryName = "JerkgramFonts"
    private static let registrationLock = NSLock()
    private static var didRegisterImportedFonts = false
    private static let familyLock = NSLock()
    private static var cachedFamily: String?
    private static var didLoadFamily = false

    /// nil or an empty string means the system font.
    public static var family: String? {
        get {
            self.familyLock.lock()
            if !self.didLoadFamily {
                self.didLoadFamily = true
                let value = UserDefaults.standard.string(forKey: self.familyKey)
                self.cachedFamily = (value?.isEmpty ?? true) ? nil : value
            }
            let result = self.cachedFamily
            self.familyLock.unlock()
            return result
        }
        set {
            self.familyLock.lock()
            self.didLoadFamily = true
            self.cachedFamily = (newValue?.isEmpty ?? true) ? nil : newValue
            let stored = self.cachedFamily
            self.familyLock.unlock()

            if let stored = stored {
                UserDefaults.standard.set(stored, forKey: self.familyKey)
            } else {
                UserDefaults.standard.removeObject(forKey: self.familyKey)
            }
            Font.invalidateCache()
            NotificationCenter.default.post(name: self.changedNotification, object: nil)
        }
    }

    public static var importedFamilies: [String] {
        get {
            return UserDefaults.standard.stringArray(forKey: self.importedFamiliesKey) ?? []
        }
        set {
            UserDefaults.standard.set(newValue, forKey: self.importedFamiliesKey)
        }
    }

    public static var fontsDirectory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(self.fontsDirectoryName, isDirectory: true)
    }

    /// Every family the picker may offer: system, suggested and imported.
    public static var availableFamilies: [String] {
        let installed = Set(UIFont.familyNames)
        var result: [String] = []
        for family in self.suggestedFamilies where installed.contains(family) {
            result.append(family)
        }
        for family in self.importedFamilies where !result.contains(family) {
            result.append(family)
        }
        return result
    }

    public static func displayName(forFamily family: String) -> String {
        return family
    }

    /// Registers previously imported font files. Safe to call from any thread;
    /// only the first call does work.
    public static func registerImportedFontsIfNeeded() {
        self.registrationLock.lock()
        let needsRegistration = !self.didRegisterImportedFonts
        self.didRegisterImportedFonts = true
        self.registrationLock.unlock()
        guard needsRegistration else {
            return
        }

        let fileManager = FileManager.default
        guard let files = try? fileManager.contentsOfDirectory(at: self.fontsDirectory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return
        }
        for file in files {
            let ext = file.pathExtension.lowercased()
            guard ext == "ttf" || ext == "otf" || ext == "ttc" else {
                continue
            }
            var error: Unmanaged<CFError>?
            _ = CTFontManagerRegisterFontsForURL(file as CFURL, .persistent, &error)
        }
    }

    public enum ImportError: Error {
        case unsupportedFile
        case unreadableFont
        case registrationFailed
    }

    /// Copies a font file into the app and registers it. Returns its family name.
    public static func importFont(from url: URL) throws -> String {
        self.registerImportedFontsIfNeeded()

        let fileManager = FileManager.default
        let ext = url.pathExtension.lowercased()
        guard ext == "ttf" || ext == "otf" || ext == "ttc" else {
            throw ImportError.unsupportedFile
        }

        try fileManager.createDirectory(at: self.fontsDirectory, withIntermediateDirectories: true)
        let destination = self.fontsDirectory.appendingPathComponent(url.lastPathComponent)
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.copyItem(at: url, to: destination)

        guard let family = self.familyName(forFontAt: destination) else {
            try? fileManager.removeItem(at: destination)
            throw ImportError.unreadableFont
        }

        var error: Unmanaged<CFError>?
        if !CTFontManagerRegisterFontsForURL(destination as CFURL, .persistent, &error) {
            // Already registered in this process is not a failure.
            let code = error?.takeRetainedValue()
            if code == nil {
                throw ImportError.registrationFailed
            }
        }

        var imported = self.importedFamilies
        if !imported.contains(family) {
            imported.append(family)
            self.importedFamilies = imported
        }
        return family
    }

    /// True when the font covers Latin and Cyrillic, the two scripts the app's
    /// interface uses. Fonts that do not are still offered, with a warning.
    public static func supportsInterfaceScripts(family: String) -> Bool {
        let faces = UIFont.fontNames(forFamilyName: family)
        guard let firstFace = faces.first, let font = UIFont(name: firstFace, size: 16.0) else {
            return false
        }
        let characters = Array("AaАа".utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        return CTFontGetGlyphsForCharacters(font as CTFont, characters, &glyphs, characters.count)
    }

    /// The custom font for regular-design text, or nil to use the system font.
    public static func resolvedFont(size: CGFloat, weight: Font.Weight, italic: Bool, monospacedNumbers: Bool = false) -> UIFont? {
        self.registerImportedFontsIfNeeded()
        guard let family = self.family else {
            return nil
        }

        var font: UIFont?
        let faces = UIFont.fontNames(forFamilyName: family)
        if !faces.isEmpty {
            var bestFace: String?
            var bestScore = Int.min
            for face in faces {
                let score = self.faceScore(name: face, weight: weight, italic: italic)
                if score > bestScore {
                    bestScore = score
                    bestFace = face
                }
            }
            if let bestFace = bestFace {
                font = UIFont(name: bestFace, size: size)
            }
        }
        if font == nil {
            font = UIFont(name: family, size: size)
        }
        if font == nil {
            var attributes: [UIFontDescriptor.AttributeName: Any] = [.family: family]
            if weight != .regular || italic {
                attributes[.traits] = [UIFontDescriptor.TraitKey.weight: weight.weight]
            }
            var descriptor = UIFontDescriptor(fontAttributes: attributes)
            if italic, let italicDescriptor = descriptor.withSymbolicTraits(.traitItalic) {
                descriptor = italicDescriptor
            }
            font = UIFont(descriptor: descriptor, size: size)
        }

        guard let resolved = font, resolved.familyName == family else {
            // The family is gone (the font was removed or failed to register):
            // fall back to the system font rather than drawing nothing.
            return nil
        }

        if monospacedNumbers {
            let descriptor = resolved.fontDescriptor.addingAttributes([
                .featureSettings: [[
                    UIFontDescriptor.FeatureKey.type.rawValue: kNumberSpacingType,
                    UIFontDescriptor.FeatureKey.selector.rawValue: kMonospacedNumbersSelector
                ]]
            ])
            return UIFont(descriptor: descriptor, size: size)
        }
        return resolved
    }

    private static func familyName(forFontAt url: URL) -> String? {
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor], let descriptor = descriptors.first else {
            return nil
        }
        return CTFontDescriptorCopyAttribute(descriptor, kCTFontFamilyNameAttribute) as? String
    }

    private static func faceScore(name: String, weight: Font.Weight, italic: Bool) -> Int {
        let lowercased = name.lowercased()
        var score = 0

        let isItalic = lowercased.contains("italic") || lowercased.contains("oblique")
        if italic {
            score += isItalic ? 100 : -100
        } else {
            score += isItalic ? -100 : 0
        }

        let hasBold = lowercased.contains("bold") && !lowercased.contains("semibold") && !lowercased.contains("demibold")
        let hasSemibold = lowercased.contains("semibold") || lowercased.contains("demibold")
        let hasMedium = lowercased.contains("medium")
        let hasLight = lowercased.contains("light")
        let hasThin = lowercased.contains("thin") || lowercased.contains("ultralight") || lowercased.contains("extralight")
        let hasHeavy = lowercased.contains("heavy") || lowercased.contains("black")
        let hasAnyWeight = hasBold || hasSemibold || hasMedium || hasLight || hasThin || hasHeavy

        switch weight {
        case .regular:
            score += hasAnyWeight ? 0 : 50
        case .medium:
            score += hasMedium ? 50 : 0
        case .semibold:
            score += hasSemibold ? 50 : (hasBold ? 20 : 0)
        case .bold:
            score += hasBold ? 50 : (hasHeavy ? 30 : 0)
        case .heavy:
            score += hasHeavy ? 50 : (hasBold ? 20 : 0)
        case .light:
            score += hasLight && !hasThin ? 50 : 0
        case .thin:
            score += hasThin ? 50 : (hasLight ? 20 : 0)
        }

        return score
    }
}
