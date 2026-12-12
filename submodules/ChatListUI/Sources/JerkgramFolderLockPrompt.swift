import Foundation
import UIKit
import Display
import AsyncDisplayKit
import TelegramPresentationData
import PresentationDataUtils
import TelegramCore
import LocalAuthentication

// BEGIN JERKGRAM FOLDER LOCK PROMPT
/// The 4-digit folder code prompt ("double bottom" folders), with an optional Face ID button. Self-contained: it does
/// not use PasscodeUI. `mode: .unlock` asks for the code (and, when `allowsBiometrics` is set, offers Face ID);
/// `mode: .setCode` asks for the code twice and returns it.
///
/// `completion(success, code)`:
/// - Face ID succeeded: `(true, nil)`;
/// - 4 digits entered: `(true, "<code>")` — the caller verifies an unlock code itself;
/// - `.setCode` finished with two matching entries: `(true, "<code>")`;
/// - cancelled: `(false, nil)`.
public final class JerkgramFolderLockPrompt: ViewController {
    public enum Mode {
        case unlock
        case setCode
    }

    private let promptPresentationData: PresentationData
    private let promptTitle: String
    private let allowsBiometrics: Bool
    private let mode: Mode
    private var completion: ((Bool, String?) -> Void)?
    private var didFinish = false

    public init(presentationData: PresentationData, title: String, allowsBiometrics: Bool, mode: Mode, completion: @escaping (Bool, String?) -> Void) {
        self.promptPresentationData = presentationData
        self.promptTitle = title
        self.allowsBiometrics = allowsBiometrics
        self.mode = mode
        self.completion = completion

        super.init(navigationBarPresentationData: nil)

        self.statusBar.statusBarStyle = presentationData.theme.rootController.statusBarStyle.style
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The device has enrolled biometrics.
    public static func canUseBiometrics() -> Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
    }

    override public func loadDisplayNode() {
        let node = JerkgramFolderLockPromptNode(
            mode: self.mode,
            title: self.promptTitle,
            allowsBiometrics: self.allowsBiometrics,
            theme: self.promptPresentationData.theme,
            strings: self.promptPresentationData.strings
        )
        node.onCode = { [weak self] code in
            self?.finish(success: true, code: code)
        }
        node.onBiometrics = { [weak self] in
            self?.attemptBiometrics()
        }
        node.onCancel = { [weak self] in
            self?.finish(success: false, code: nil)
        }
        self.displayNode = node
        self.displayNodeDidLoad()
    }

    override public func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        if self.mode == .unlock && self.allowsBiometrics {
            // After the presentation animation, so the sheet's Face ID question does not race it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: { [weak self] in
                self?.attemptBiometrics()
            })
        }
    }

    private func finish(success: Bool, code: String?) {
        guard !self.didFinish else {
            return
        }
        self.didFinish = true
        let completion = self.completion
        self.completion = nil
        self.dismiss(completion: nil)
        completion?(success, code)
    }

    private func attemptBiometrics() {
        guard !self.didFinish, self.mode == .unlock, self.allowsBiometrics else {
            return
        }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return
        }
        let isRussian = self.promptPresentationData.strings.baseLanguageCode.hasPrefix("ru")
        context.localizedCancelTitle = isRussian ? "Ввести код" : "Use the code"
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: isRussian ? "Разблокировать папку" : "Unlock the folder", reply: { [weak self] success, _ in
            DispatchQueue.main.async {
                guard let self, !self.didFinish else {
                    return
                }
                if success {
                    self.finish(success: true, code: nil)
                }
            }
        })
    }
}

private final class JerkgramFolderLockPromptNode: ASDisplayNode {
    private final class KeypadButtonNode: ASButtonNode {
        let digit: Int

        init(digit: Int) {
            self.digit = digit
            super.init()
        }
    }

    private let mode: JerkgramFolderLockPrompt.Mode
    private let promptTitle: String
    private let allowsBiometrics: Bool
    private let theme: PresentationTheme
    private let strings: PresentationStrings
    private let isRussian: Bool

    private let titleNode = ImmediateTextNode()
    private let subtitleNode = ImmediateTextNode()
    private var dotNodes: [ASDisplayNode] = []
    private var keypadCells: [ASButtonNode?] = []
    private var digitButtons: [KeypadButtonNode] = []
    private let biometricsButton = ASButtonNode()
    private let deleteButton = ASButtonNode()
    private let closeButton = ASButtonNode()

    var onCode: ((String) -> Void)?
    var onBiometrics: (() -> Void)?
    var onCancel: (() -> Void)?

    private var digits: String = ""
    private var firstCode: String?
    private var didMismatch = false

    init(mode: JerkgramFolderLockPrompt.Mode, title: String, allowsBiometrics: Bool, theme: PresentationTheme, strings: PresentationStrings) {
        self.mode = mode
        self.promptTitle = title
        self.allowsBiometrics = allowsBiometrics
        self.theme = theme
        self.strings = strings
        self.isRussian = strings.baseLanguageCode.hasPrefix("ru")

        super.init()

        self.backgroundColor = theme.list.blocksBackgroundColor

        self.titleNode.displaysAsynchronously = false
        self.titleNode.maximumNumberOfLines = 2
        self.titleNode.textAlignment = .center
        self.titleNode.isUserInteractionEnabled = false
        self.addSubnode(self.titleNode)

        self.subtitleNode.displaysAsynchronously = false
        self.subtitleNode.maximumNumberOfLines = 2
        self.subtitleNode.textAlignment = .center
        self.subtitleNode.isUserInteractionEnabled = false
        self.addSubnode(self.subtitleNode)

        for _ in 0 ..< 4 {
            let dot = ASDisplayNode()
            dot.isLayerBacked = true
            dot.cornerRadius = 7.0
            dot.backgroundColor = theme.list.itemPrimaryTextColor.withMultipliedAlpha(0.15)
            self.addSubnode(dot)
            self.dotNodes.append(dot)
        }

        var cells: [ASButtonNode?] = []
        for digit in 1 ... 9 {
            let button = KeypadButtonNode(digit: digit)
            button.setTitle("\(digit)", with: UIFont.systemFont(ofSize: 32.0, weight: .regular), with: theme.list.itemPrimaryTextColor, for: .normal)
            button.setTitle("\(digit)", with: UIFont.systemFont(ofSize: 32.0, weight: .regular), with: theme.list.itemPrimaryTextColor, for: .highlighted)
            button.addTarget(self, action: #selector(self.keypadButtonPressed(_:)), forControlEvents: .touchUpInside)
            self.addSubnode(button)
            self.digitButtons.append(button)
            cells.append(button)
        }

        if mode == .unlock && allowsBiometrics {
            let image = UIImage(systemName: "faceid", withConfiguration: UIImage.SymbolConfiguration(pointSize: 26.0, weight: .regular)).flatMap { generateTintedImage(image: $0, color: theme.list.itemAccentColor) }
            self.biometricsButton.setImage(image, for: .normal)
            self.biometricsButton.addTarget(self, action: #selector(self.biometricsPressed), forControlEvents: .touchUpInside)
            self.addSubnode(self.biometricsButton)
            cells.append(self.biometricsButton)
        } else {
            cells.append(nil)
        }

        let zeroButton = KeypadButtonNode(digit: 0)
        zeroButton.setTitle("0", with: UIFont.systemFont(ofSize: 32.0, weight: .regular), with: theme.list.itemPrimaryTextColor, for: .normal)
        zeroButton.setTitle("0", with: UIFont.systemFont(ofSize: 32.0, weight: .regular), with: theme.list.itemPrimaryTextColor, for: .highlighted)
        zeroButton.addTarget(self, action: #selector(self.keypadButtonPressed(_:)), forControlEvents: .touchUpInside)
        self.addSubnode(zeroButton)
        self.digitButtons.append(zeroButton)
        cells.append(zeroButton)

        let deleteImage = UIImage(systemName: "delete.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 24.0, weight: .regular)).flatMap { generateTintedImage(image: $0, color: theme.list.itemPrimaryTextColor) }
        self.deleteButton.setImage(deleteImage, for: .normal)
        self.deleteButton.addTarget(self, action: #selector(self.deletePressed), forControlEvents: .touchUpInside)
        self.addSubnode(self.deleteButton)
        cells.append(self.deleteButton)

        self.keypadCells = cells

        let closeImage = UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17.0, weight: .semibold)).flatMap { generateTintedImage(image: $0, color: theme.list.itemSecondaryTextColor) }
        self.closeButton.setImage(closeImage, for: .normal)
        self.closeButton.addTarget(self, action: #selector(self.closePressed), forControlEvents: .touchUpInside)
        self.addSubnode(self.closeButton)

        self.updateTexts()
    }

    private func updateTexts() {
        self.titleNode.attributedText = NSAttributedString(string: self.promptTitle, attributes: [
            .font: UIFont.systemFont(ofSize: 20.0, weight: .semibold),
            .foregroundColor: self.theme.list.itemPrimaryTextColor
        ])

        let subtitle: String
        var color = self.theme.list.itemSecondaryTextColor
        if self.didMismatch {
            subtitle = self.isRussian ? "Коды не совпадают" : "The codes do not match"
            color = self.theme.list.itemDestructiveColor
        } else {
            switch self.mode {
            case .unlock:
                subtitle = self.isRussian ? "Введите 4-значный код" : "Enter the 4-digit code"
            case .setCode:
                if self.firstCode != nil {
                    subtitle = self.isRussian ? "Повторите код" : "Repeat the code"
                } else {
                    subtitle = self.isRussian ? "Введите 4-значный код" : "Enter the 4-digit code"
                }
            }
        }
        self.subtitleNode.attributedText = NSAttributedString(string: subtitle, attributes: [
            .font: UIFont.systemFont(ofSize: 14.0, weight: .regular),
            .foregroundColor: color
        ])

        self.updateDots()
        self.setNeedsLayout()
    }

    private func updateDots() {
        for (index, dot) in self.dotNodes.enumerated() {
            dot.backgroundColor = index < self.digits.count ? self.theme.list.itemPrimaryTextColor : self.theme.list.itemPrimaryTextColor.withMultipliedAlpha(0.15)
        }
    }

    override func layout() {
        super.layout()

        let size = self.bounds.size
        guard size.width > 0.0, size.height > 0.0 else {
            return
        }

        let safeInsets = self.safeAreaInsets
        let contentWidth = min(size.width - 40.0, 360.0)

        let closeSize = CGSize(width: 44.0, height: 44.0)
        self.closeButton.frame = CGRect(x: size.width - safeInsets.right - 8.0 - closeSize.width, y: safeInsets.top + 4.0, width: closeSize.width, height: closeSize.height)

        let titleSize = self.titleNode.updateLayout(CGSize(width: contentWidth, height: 100.0))
        let subtitleSize = self.subtitleNode.updateLayout(CGSize(width: contentWidth, height: 100.0))

        let dotSize: CGFloat = 14.0
        let dotSpacing: CGFloat = 20.0
        let dotsWidth = CGFloat(self.dotNodes.count) * dotSize + CGFloat(max(0, self.dotNodes.count - 1)) * dotSpacing
        let dotsHeight: CGFloat = dotSize

        let keypadWidth = min(size.width - 32.0, 340.0)
        let columnWidth = keypadWidth / 3.0
        let rowHeight: CGFloat = 64.0
        let keypadHeight = rowHeight * 4.0
        let keypadY = size.height - safeInsets.bottom - 24.0 - keypadHeight
        let keypadX = floor((size.width - keypadWidth) / 2.0)

        var y = max(safeInsets.top + 64.0, min(keypadY - titleSize.height - subtitleSize.height - dotsHeight - 88.0, size.height * 0.2))

        self.titleNode.frame = CGRect(x: floor((size.width - titleSize.width) / 2.0), y: y, width: titleSize.width, height: titleSize.height)
        y += titleSize.height + 10.0

        self.subtitleNode.frame = CGRect(x: floor((size.width - subtitleSize.width) / 2.0), y: y, width: subtitleSize.width, height: subtitleSize.height)
        y += subtitleSize.height + 30.0

        for (index, dot) in self.dotNodes.enumerated() {
            dot.frame = CGRect(x: floor((size.width - dotsWidth) / 2.0) + CGFloat(index) * (dotSize + dotSpacing), y: y, width: dotSize, height: dotSize)
        }

        for (index, cell) in self.keypadCells.enumerated() {
            guard let cell else {
                continue
            }
            let column = CGFloat(index % 3)
            let row = CGFloat(index / 3)
            cell.frame = CGRect(x: keypadX + column * columnWidth, y: keypadY + row * rowHeight, width: columnWidth, height: rowHeight)
        }
    }

    @objc private func keypadButtonPressed(_ button: ASButtonNode) {
        guard let button = button as? KeypadButtonNode else {
            return
        }
        self.appendDigit(button.digit)
    }

    @objc private func deletePressed() {
        guard !self.digits.isEmpty else {
            return
        }
        self.digits.removeLast()
        self.updateDots()
    }

    @objc private func biometricsPressed() {
        self.onBiometrics?()
    }

    @objc private func closePressed() {
        self.onCancel?()
    }

    private func appendDigit(_ digit: Int) {
        if self.didMismatch {
            self.didMismatch = false
            self.firstCode = nil
            self.updateTexts()
        }
        guard self.digits.count < 4 else {
            return
        }
        self.digits.append("\(digit)")
        self.updateDots()
        if self.digits.count == 4 {
            self.completeEntry()
        }
    }

    private func completeEntry() {
        let code = self.digits
        self.digits = ""
        self.updateDots()

        switch self.mode {
        case .unlock:
            self.onCode?(code)
        case .setCode:
            if let firstCode = self.firstCode {
                if firstCode == code {
                    self.onCode?(code)
                } else {
                    self.firstCode = nil
                    self.didMismatch = true
                    self.updateTexts()
                }
            } else {
                self.firstCode = code
                self.updateTexts()
            }
        }
    }
}
// END JERKGRAM FOLDER LOCK PROMPT

/// The unlock flow shared by the chat list gates: a prompt whose wrong code asks again, and a Face ID or code success
/// that marks the folder unlocked for this run.
public enum JerkgramFolderLockFlow {
    public static func presentUnlock(filterId: Int32, accountPeerId: PeerId, presentationData: PresentationData, present: @escaping (ViewController) -> Void, completion: @escaping (Bool) -> Void) {
        presentUnlock(filterId: filterId, accountPeerId: accountPeerId, presentationData: presentationData, isRetry: false, present: present, completion: completion)
    }

    private static func presentUnlock(filterId: Int32, accountPeerId: PeerId, presentationData: PresentationData, isRetry: Bool, present: @escaping (ViewController) -> Void, completion: @escaping (Bool) -> Void) {
        let isRussian = presentationData.strings.baseLanguageCode.hasPrefix("ru")
        let title: String
        if isRetry {
            title = isRussian ? "Неверный код" : "Wrong code"
        } else {
            title = isRussian ? "Код папки" : "Folder code"
        }
        let allowsBiometrics = !isRetry && JerkgramFolderLock.biometricsEnabled(filterId: filterId, accountPeerId: accountPeerId) && JerkgramFolderLockPrompt.canUseBiometrics()
        let prompt = JerkgramFolderLockPrompt(presentationData: presentationData, title: title, allowsBiometrics: allowsBiometrics, mode: .unlock, completion: { success, code in
            if let code {
                if JerkgramFolderLock.verify(code: code, filterId: filterId, accountPeerId: accountPeerId) {
                    JerkgramFolderLock.markUnlocked(filterId: filterId)
                    completion(true)
                } else {
                    // A wrong code: ask again, after this prompt has gone.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: {
                        presentUnlock(filterId: filterId, accountPeerId: accountPeerId, presentationData: presentationData, isRetry: true, present: present, completion: completion)
                    })
                }
            } else if success {
                JerkgramFolderLock.markUnlocked(filterId: filterId)
                completion(true)
            } else {
                completion(false)
            }
        })
        present(prompt)
    }
}
