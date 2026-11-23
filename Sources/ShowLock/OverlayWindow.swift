import AppKit
import LocalAuthentication
import LocalAuthenticationEmbeddedUI
import ShowLockCore

private final class BiometricButton: NSButton {
    override var acceptsFirstResponder: Bool { true }
}

final class OverlayWindow: NSPanel {
    private static let authenticationInset: CGFloat = 24

    private let password = NSSecureTextField(string: "")
    private let biometric = BiometricButton(title: "Dùng vân tay", target: nil, action: nil)
    private let feedback = NSTextField(labelWithString: "")
    private let authenticationPanel = NSStackView()
    private var authenticationView: LAAuthenticationView?
    private var panelWidth: NSLayoutConstraint?
    private var textLayout: [(label: NSTextField, width: NSLayoutConstraint)] = []
    private var pinWidth: NSLayoutConstraint?
    private var artworkLayout: (width: NSLayoutConstraint, height: NSLayoutConstraint, original: CGSize,
                                preset: OverlayAppearance.ImageSize)?
    var onSubmit: ((String) -> Void)?
    var onBiometric: (() -> Void)?
    var onUsePIN: (() -> Void)?
    var hasBiometricButton: Bool { !biometric.isHidden && biometric.isEnabled }
    var biometricHasFocus: Bool { firstResponder === biometric }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    init(screen: NSScreen, settings: Settings, image: NSImage?) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered,
                   defer: false)
        setFrame(screen.frame, display: false)
        title = "HS Locked"
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        hidesOnDeactivate = false
        isRestorable = false
        animationBehavior = .none
        // Keep the lock overlay above the menu/status bar and Dock.
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        if #available(macOS 14.0, *) {
            collectionBehavior.insert(.canJoinAllApplications)
        }
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        alphaValue = 0.97

        let content = NSView()
        contentView = content
        content.appearance = NSAppearance(named: .darkAqua)

        if settings.blur {
            let blur = NSVisualEffectView()
            blur.material = .hudWindow
            blur.blendingMode = .behindWindow
            blur.state = .active
            pin(blur, in: content)
        }

        let dim = NSView()
        dim.wantsLayer = true
        dim.layer?.backgroundColor = NSColor.black.withAlphaComponent(settings.dim).cgColor
        pin(dim, in: content)

        let symbol = NSImageView(image: NSImage(systemSymbolName: "lock.fill", accessibilityDescription: "Đang khóa")!)
        symbol.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 32, weight: .semibold)
        symbol.contentTintColor = .white

        let appearance = settings.overlayAppearance
        let message = messageLabel(settings.message, size: appearance.firstFontSize, primary: true)

        password.placeholderString = "Mã PIN HS Locked"
        password.setAccessibilityLabel("Mã PIN HS Locked")
        password.font = .systemFont(ofSize: 16)
        password.target = self
        password.action = #selector(submit)
        password.translatesAutoresizingMaskIntoConstraints = false
        pinWidth = password.widthAnchor.constraint(equalToConstant: 1)
        pinWidth?.isActive = true

        feedback.alignment = .center
        feedback.textColor = NSColor(red: 1, green: 0.77, blue: 0.58, alpha: 1)
        let prompt = NSStackView()
        prompt.orientation = .vertical
        prompt.alignment = .centerX
        prompt.spacing = 9
        biometric.bezelStyle = .rounded
        biometric.focusRingType = .exterior
        biometric.target = self
        biometric.action = #selector(requestBiometric)
        biometric.isHidden = true
        prompt.addArrangedSubview(password)
        prompt.addArrangedSubview(biometric)
        prompt.addArrangedSubview(feedback)

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 14
        stack.addArrangedSubview(symbol)
        stack.addArrangedSubview(message)
        if !appearance.lineTwo.isEmpty {
            stack.setCustomSpacing(5, after: message)
            stack.addArrangedSubview(messageLabel(appearance.lineTwo, size: appearance.secondFontSize, primary: false))
        }
        stack.addArrangedSubview(prompt)
        if let image, image.size.width > 0, image.size.height > 0 {
            let artwork = NSImageView(image: image)
            artwork.imageScaling = .scaleProportionallyUpOrDown
            artwork.wantsLayer = true
            artwork.layer?.cornerRadius = 20
            artwork.layer?.masksToBounds = true
            artwork.setAccessibilityLabel("Ảnh dưới ô mã PIN")
            stack.addArrangedSubview(artwork)

            let width = artwork.widthAnchor.constraint(equalToConstant: 1)
            let height = artwork.heightAnchor.constraint(equalToConstant: 1)
            NSLayoutConstraint.activate([width, height])
            artworkLayout = (width, height, image.size, appearance.imageSize)
        }
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor)
        ])
        addAuthenticationPanel(to: content)
        resize(to: screen)
    }

    func resize(to screen: NSScreen) {
        updateLayout(for: screen.frame.size)
        setFrame(screen.frame, display: isVisible)
    }

    private func addAuthenticationPanel(to content: NSView) {
        let hint = NSTextField(wrappingLabelWithString: "Chạm cảm biến Touch ID")
        hint.alignment = .center
        hint.font = .systemFont(ofSize: 13, weight: .medium)
        hint.textColor = .white
        authenticationPanel.orientation = .vertical
        authenticationPanel.alignment = .centerX
        authenticationPanel.spacing = 8
        authenticationPanel.edgeInsets = NSEdgeInsets(top: 16, left: 10, bottom: 16, right: 10)
        authenticationPanel.wantsLayer = true
        authenticationPanel.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
        authenticationPanel.layer?.cornerRadius = 16
        authenticationPanel.translatesAutoresizingMaskIntoConstraints = false
        let usePIN = NSButton(title: "Dùng PIN", target: self, action: #selector(usePINInstead))
        usePIN.bezelStyle = .rounded
        usePIN.controlSize = .small
        authenticationPanel.addArrangedSubview(hint)
        authenticationPanel.addArrangedSubview(usePIN)
        authenticationPanel.isHidden = true
        content.addSubview(authenticationPanel)
        panelWidth = authenticationPanel.widthAnchor.constraint(equalToConstant: 160)
        panelWidth?.isActive = true
        NSLayoutConstraint.activate([
            authenticationPanel.trailingAnchor.constraint(equalTo: content.trailingAnchor,
                                                           constant: -Self.authenticationInset),
            authenticationPanel.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            hint.widthAnchor.constraint(equalTo: authenticationPanel.widthAnchor, constant: -20)
        ])
    }

    func showAuthentication(using context: LAContext) {
        let view = LAAuthenticationView(context: context, controlSize: .large)
        authenticationView = view
        authenticationPanel.insertArrangedSubview(view, at: 0)
        authenticationPanel.isHidden = false
        biometric.isHidden = true
        updateLayout(for: frame.size)
        contentView?.layoutSubtreeIfNeeded()
        focusPassword()
    }

    @objc private func usePINInstead() { onUsePIN?() }

    func clearAuthentication() {
        guard let view = authenticationView else { return }
        authenticationPanel.removeArrangedSubview(view)
        view.removeFromSuperview()
        authenticationView = nil
        authenticationPanel.isHidden = true
        updateLayout(for: frame.size)
    }

    private func updateLayout(for size: CGSize) {
        let cardWidth = min(180, size.width * 0.30)
        panelWidth?.constant = cardWidth
        // Reserve equal space on both sides so Touch ID cannot shift the center.
        let sideClearance = authenticationView == nil ? 0 : cardWidth + Self.authenticationInset + 20
        let centeredWidth = max(1, size.width - 2 * sideClearance)
        let textWidth = min(900, size.width * 0.80, centeredWidth)
        for (label, constraint) in textLayout {
            label.preferredMaxLayoutWidth = textWidth
            constraint.constant = textWidth
        }
        pinWidth?.constant = min(300, size.width * 0.70, centeredWidth)
        if let artworkLayout {
            let artworkSize = artworkLayout.preset.fitted(original: artworkLayout.original,
                within: CGSize(width: min(size.width * 0.62, centeredWidth), height: size.height * 0.42))
            artworkLayout.width.constant = artworkSize.width
            artworkLayout.height.constant = artworkSize.height
        }
    }

    private func messageLabel(_ text: String, size: Int, primary: Bool) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.alignment = .center
        label.font = .systemFont(ofSize: CGFloat(size), weight: primary ? .semibold : .regular)
        label.textColor = primary ? .white : .white.withAlphaComponent(0.84)
        label.maximumNumberOfLines = primary ? 5 : 3
        label.lineBreakMode = .byTruncatingTail
        let width = label.widthAnchor.constraint(equalToConstant: 1)
        width.isActive = true
        textLayout.append((label, width))
        return label
    }

    private func pin(_ view: NSView, in parent: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            view.topAnchor.constraint(equalTo: parent.topAnchor),
            view.bottomAnchor.constraint(equalTo: parent.bottomAnchor)
        ])
    }

    func focusPassword() {
        if password.isEnabled {
            makeFirstResponder(password)
        } else if hasBiometricButton {
            makeFirstResponder(biometric)
        }
    }

    func setBiometricsAvailable(_ available: Bool) {
        if !available, biometricHasFocus { focusPassword() }
        biometric.isHidden = !available || authenticationView != nil
    }

    func togglePasswordOrBiometricFocus() {
        if biometricHasFocus {
            focusPassword()
        } else if hasBiometricButton {
            makeFirstResponder(biometric)
        }
    }

    func pressBiometric() {
        if hasBiometricButton { biometric.performClick(nil) }
    }

    @objc private func requestBiometric() { onBiometric?() }

    func updateFeedback(_ message: String, disabled: Bool) {
        let wasDisabled = !password.isEnabled
        password.isEnabled = !disabled
        feedback.stringValue = message
        if wasDisabled && !disabled && isKeyWindow { focusPassword() }
    }

    func showWrongPassword() {
        guard NSWorkspace.shared.accessibilityDisplayShouldReduceMotion == false else { return }
        password.wantsLayer = true
        let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
        shake.values = [0, -7, 6, -4, 3, 0]
        shake.duration = 0.28
        password.layer?.add(shake, forKey: "wrongPassword")
    }

    @objc private func submit() {
        let entered = password.stringValue
        password.stringValue = ""
        onSubmit?(entered)
    }
}
