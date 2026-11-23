import AppKit
import Carbon
import CoreGraphics
import IOKit.pwr_mgt
import LocalAuthentication
import ShowLockCore

func activateShowLock() {
    if #available(macOS 14.0, *) {
        NSApp.activate()
    } else {
        NSApp.activate(ignoringOtherApps: true)
    }
}

final class LockSession {
    enum Failure: LocalizedError {
        case focus, kiosk, pointer, power, displaysChanged

        var errorDescription: String? {
            switch self {
            case .focus: return "Không giữ được tiêu điểm trên ShowLock. Đã mở khóa."
            case .kiosk: return "macOS không áp dụng được chế độ kiosk. Đã mở khóa."
            case .pointer: return "Không giữ được con trỏ trên màn hình điều khiển. Đã mở khóa."
            case .power: return "Không bật được chế độ giữ máy và màn hình thức. Đã mở khóa."
            case .displaysChanged: return "Cấu hình màn hình vừa thay đổi. Hãy kiểm tra và khóa lại."
            }
        }
    }

    private static let kiosk: NSApplication.PresentationOptions = [
        .hideDock, .hideMenuBar, .disableAppleMenu, .disableProcessSwitching,
        .disableForceQuit, .disableSessionTermination, .disableHideApplication
    ]
    private static let intercepted: NSEvent.EventTypeMask = [
        .keyDown, .keyUp, .flagsChanged, .leftMouseDown, .leftMouseUp, .leftMouseDragged,
        .rightMouseDown, .rightMouseUp, .rightMouseDragged, .otherMouseDown, .otherMouseUp,
        .otherMouseDragged, .scrollWheel, .mouseMoved, .gesture, .magnify,
        .rotate, .swipe, .beginGesture, .endGesture, .pressure, .systemDefined
    ]

    private let settings: Settings
    private let password: PasswordHash
    private let previousPolicy: NSApplication.ActivationPolicy
    private let previousOptions: NSApplication.PresentationOptions
    private let previousFocus: NSRunningApplication?
    private var windows: [DisplayIdentity: OverlayWindow] = [:]
    private var preferred: DisplayIdentity?
    private var monitor: Any?
    private var focusTimer: Timer?
    private var countdown: Timer?
    private var keyObserver: NSObjectProtocol?
    private var context: LAContext?
    private var biometricPromptPending = true
    private var activationDeadline: TimeInterval?
    private var assertionIDs: [IOPMAssertionID] = []
    private var pointerDisplay: CGDirectDisplayID?
    private var pointerNeedsRefresh = false
    private var previousPointer: CGPoint?
    private var attempts = AttemptPolicy()
    private var feedback = ""
    private var ended = false
    private var reconciling = false
    var onEnd: ((Error?) -> Void)?

    init(settings: Settings, password: PasswordHash) {
        self.settings = settings
        self.password = password
        previousPolicy = NSApp.activationPolicy()
        previousOptions = NSApp.presentationOptions
        previousFocus = NSWorkspace.shared.frontmostApplication
    }

    func begin(on selected: [DisplayIdentity]) {
        let catalog: DisplayCatalog
        do {
            try keepAwake()
            catalog = DisplayCatalog()
            let current = try DisplayPolicy.select(controls: settings.controls, protected: settings.protectedDisplays,
                current: catalog.identities, singleConsent: settings.allowSingleDisplay, mirrored: catalog.mirrored)
            guard Set(current) == Set(selected) else { throw Failure.displaysChanged }
        } catch {
            stop(error)
            return
        }

        let image = Artwork.image(for: settings.overlayAppearance.background)
        for identity in selected {
            guard let screen = catalog.screens[identity.id] else { continue }
            let window = OverlayWindow(screen: screen, settings: settings, image: image)
            window.onBiometric = { [weak self] in self?.requestBiometrics() }
            window.onUsePIN = { [weak self] in self?.fallbackToPassword() }
            window.onSubmit = { [weak self] in self?.submit($0) }
            windows[identity] = window
        }
        guard windows.count == selected.count, !windows.isEmpty else {
            stop(DisplayPolicy.Refusal.noControl)
            return
        }
        preferred = selected.first(where: { $0.id == CGMainDisplayID() }) ?? selected.first

        // AppKit requires hideDock with hideMenuBar and with the disable flags.
        // Verify the effective system flags after activation because accessory
        // apps can vary across macOS versions and display arrangements.
        NSApp.presentationOptions = Self.kiosk
        monitor = NSEvent.addLocalMonitorForEvents(matching: Self.intercepted) { [weak self] event in
            guard let self else { return event }
            return self.filter(event)
        }
        guard monitor != nil else { stop(Failure.focus); return }
        for window in windows.values { window.orderFrontRegardless() }
        keyObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification,
            object: nil, queue: .main) { [weak self] notification in
            guard let self, let preferred = self.preferred,
                  notification.object as? NSWindow === self.windows[preferred] else { return }
            self.focusChanged()
        }
        focusChanged()
    }

    func lostApplicationFocus() {
        if context != nil {
            fallbackToPassword()
        } else {
            focusChanged()
        }
    }

    func focusChanged() {
        guard !ended, !reconciling else { return }
        if !NSApp.isActive { pointerNeedsRefresh = true }
        guard focusTimer == nil else { return }
        activationDeadline = ProcessInfo.processInfo.systemUptime + 1.5
        let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in self?.checkFocus() }
        focusTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        giveFocus()
        checkFocus()
    }

    private func giveFocus() {
        guard let preferred, let window = windows[preferred] else { return }
        activateShowLock()
        if NSApp.keyWindow !== window {
            window.makeKeyAndOrderFront(nil)
            window.focusPassword()
        }
    }

    private func checkFocus() {
        guard !ended, let preferred, let window = windows[preferred] else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let hasFocus = NSApp.isActive && NSApp.keyWindow === window
        let hasKiosk = NSApp.currentSystemPresentationOptions.isSuperset(of: Self.kiosk)
        if hasFocus && hasKiosk {
            focusTimer?.invalidate()
            focusTimer = nil
            activationDeadline = nil
            // Quartz pointer association requires the foreground app.
            // Balance the previous grab only after regaining that role.
            if pointerNeedsRefresh {
                releasePointer(restoreLocation: false)
                pointerNeedsRefresh = false
            }
            if pointerDisplay != preferred.id {
                do { try confinePointer(to: preferred.id) } catch { stop(error); return }
            }
            if biometricPromptPending {
                biometricPromptPending = false
                window.focusPassword()
                requestBiometrics()
            }
        } else {
            if activationDeadline == nil { activationDeadline = now + 2 }
            if now >= (activationDeadline ?? now) {
                if NSApp.activationPolicy() == .accessory, NSApp.setActivationPolicy(.regular) {
                    NSApp.presentationOptions = Self.kiosk
                    activationDeadline = now + 2
                } else {
                    stop(hasFocus ? Failure.kiosk : Failure.focus)
                    return
                }
            }
            giveFocus()
        }
    }

    func reconcile(with catalog: DisplayCatalog) {
        guard !ended, !reconciling else { return }
        reconciling = true
        defer {
            reconciling = false
            focusChanged()
        }
        if context != nil { biometricPromptPending = true }
        cancelBiometrics()
        do {
            let remaining = try DisplayPolicy.remaining(covered: Array(windows.keys),
                protected: settings.protectedDisplays, current: catalog.identities, mirrored: catalog.mirrored)
            for (identity, window) in windows {
                if let screen = catalog.screens[identity.id],
                   remaining.contains(where: { $0.id == identity.id }) {
                    window.resize(to: screen)
                } else {
                    window.orderOut(nil)
                    windows.removeValue(forKey: identity)
                }
            }
            guard !windows.isEmpty else { stop(DisplayPolicy.Refusal.noControl); return }
            if let previous = preferred, windows[previous] != nil {
                preferred = previous
            } else {
                preferred = windows.keys.min { $0.id < $1.id }
            }
            pointerNeedsRefresh = true
            updateBiometricButton()
        } catch {
            stop(error)
        }
    }

    private func filter(_ event: NSEvent) -> NSEvent? {
        guard let preferred, let window = windows[preferred] else { return nil }
        if event.type == .leftMouseDown {
            if context != nil {
                fallbackToPassword()
            } else {
                window.pressBiometric()
            }
            return nil
        }
        if event.type == .keyDown {
            let flags = event.modifierFlags
            if flags.contains(.command) || flags.contains(.control) { return nil }
            if event.keyCode == kVK_Escape, context != nil {
                fallbackToPassword()
                return nil
            }
            if event.keyCode == kVK_Tab {
                window.togglePasswordOrBiometricFocus()
                return nil
            }
            if window.biometricHasFocus &&
                (event.keyCode == kVK_Return || event.keyCode == kVK_ANSI_KeypadEnter || event.keyCode == kVK_Space) {
                if !event.isARepeat { window.pressBiometric() }
                return nil
            }
        }
        let passwordAvailable = attempts.remaining(at: ProcessInfo.processInfo.systemUptime) == 0
        switch event.type {
        case .keyDown, .keyUp, .flagsChanged:
            return passwordAvailable ? event : nil
        default:
            return nil
        }
    }

    private func submit(_ entered: String) {
        guard !ended, attempts.remaining(at: ProcessInfo.processInfo.systemUptime) == 0,
              !entered.isEmpty else { return }
        do {
            if entered.utf8.count <= 1024, try password.matches(entered) {
                stop()
                return
            }
            attempts.recordFailure(at: ProcessInfo.processInfo.systemUptime)
            feedback = "Sai mã PIN (\(attempts.failures)/5)."
            if let preferred { windows[preferred]?.showWrongPassword() }
        } catch {
            feedback = "Không kiểm tra được mã PIN. Hãy thử lại."
        }
        refreshFeedback()
    }

    private func refreshFeedback() {
        let seconds = attempts.remaining(at: ProcessInfo.processInfo.systemUptime)
        if seconds > 0, countdown == nil {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.refreshFeedback() }
            countdown = timer
            RunLoop.main.add(timer, forMode: .common)
        } else if seconds == 0, let countdown {
            countdown.invalidate()
            self.countdown = nil
            feedback = ""
        }
        let message = seconds > 0 ? "Thử lại sau \(seconds) giây." : feedback
        for window in windows.values {
            window.updateFeedback(message, disabled: seconds > 0)
        }
    }

    private func newBiometricContext() -> LAContext? {
        guard settings.useBiometrics else { return nil }
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil),
              context.biometryType == .touchID else { return nil }
        return context
    }

    private func updateBiometricButton() {
        let available = newBiometricContext() != nil
        for window in windows.values { window.setBiometricsAvailable(available) }
    }

    private func requestBiometrics() {
        guard !ended, context == nil, let preferred, let window = windows[preferred],
              pointerDisplay == preferred.id else { return }
        let candidate = newBiometricContext()
        for overlay in windows.values { overlay.setBiometricsAvailable(candidate != nil) }
        guard let candidate else { return }

        context = candidate
        window.showAuthentication(using: candidate)
        // Attach Apple's view to the covered window before evaluating its
        // context. This keeps the biometric UI inside that window.
        DispatchQueue.main.async { [weak self, weak candidate] in
            guard let self, let candidate, self.context === candidate else { return }
            candidate.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                     localizedReason: "Mở khóa HS Locked") { [weak self, weak candidate] success, _ in
                DispatchQueue.main.async {
                    guard let self, let candidate, self.context === candidate else { return }
                    if success {
                        self.stop()
                    } else {
                        self.fallbackToPassword()
                    }
                }
            }
        }
    }

    private func cancelBiometrics() {
        guard let current = context else { return }
        context = nil
        current.invalidate()
        if let preferred { windows[preferred]?.clearAuthentication() }
    }

    private func fallbackToPassword() {
        cancelBiometrics()
        pointerNeedsRefresh = true
        updateBiometricButton()
        if let preferred { windows[preferred]?.focusPassword() }
        focusChanged()
    }

    private func keepAwake() throws {
        let types = [kIOPMAssertPreventUserIdleSystemSleep, kIOPMAssertPreventUserIdleDisplaySleep]
        for type in types {
            var id = IOPMAssertionID(0)
            let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                    "HS Locked đang giữ đầu ra trình diễn" as CFString, &id)
            guard result == kIOReturnSuccess else { throw Failure.power }
            assertionIDs.append(id)
        }
    }

    private func confinePointer(to display: CGDirectDisplayID) throws {
        let oldLocation = CGEvent(source: nil)?.location
        let bounds = CGDisplayBounds(display)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        // Pin the pointer over a control overlay instead of putting an input
        // window on the LED. This Quartz association is foreground scoped.
        guard !bounds.isEmpty, CGWarpMouseCursorPosition(center) == .success else { throw Failure.pointer }
        guard CGAssociateMouseAndMouseCursorPosition(0) == .success else {
            if let oldLocation { CGWarpMouseCursorPosition(oldLocation) }
            throw Failure.pointer
        }
        NSCursor.hide()
        previousPointer = previousPointer ?? oldLocation
        pointerDisplay = display
    }

    private func releasePointer(restoreLocation: Bool) {
        guard pointerDisplay != nil else { return }
        CGAssociateMouseAndMouseCursorPosition(1)
        NSCursor.unhide()
        pointerDisplay = nil
        if restoreLocation, let previousPointer {
            CGWarpMouseCursorPosition(previousPointer)
        }
    }

    private func stop(_ error: Error? = nil) {
        guard !ended else { return }
        ended = true
        focusTimer?.invalidate()
        countdown?.invalidate()
        cancelBiometrics()
        if let keyObserver { NotificationCenter.default.removeObserver(keyObserver) }
        if let monitor { NSEvent.removeMonitor(monitor) }
        releasePointer(restoreLocation: true)
        NSApp.presentationOptions = previousOptions
        for window in windows.values { window.orderOut(nil) }
        windows.removeAll()
        for id in assertionIDs { IOPMAssertionRelease(id) }
        assertionIDs.removeAll()
        if NSApp.activationPolicy() != previousPolicy { NSApp.setActivationPolicy(previousPolicy) }
        if let previousFocus, previousFocus != NSRunningApplication.current {
            previousFocus.activate(options: [])
        }
        onEnd?(error)
    }
}
