import AppKit
import ShowLockCore

final class ShowLockDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = SettingsStore(defaults: .standard)
    private let passwordStore = PasswordStore()
    private let hotKey = GlobalHotKey()
    private let statusItem = NSStatusBar.system.statusItem(withLength: 18)
    private var statusMenu = NSMenu()
    private var settings = Settings()
    private var configError: Error?
    private var settingsWindow: SettingsWindow?
    private var lock: LockSession?
    private var errorAlert: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: "HS Locked")
            button.setAccessibilityLabel("HS Locked · Khóa ngay")
            button.target = self
            button.action = #selector(statusItemPressed)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem.isVisible = true
        configureMenu()

        do {
            settings = try store.load()
        } catch {
            configError = error
        }
        hotKey.onPressed = { [weak self] in self?.lockNow() }
        do {
            try hotKey.register(settings.hotKey)
        } catch {
            statusItem.button?.toolTip = error.localizedDescription
        }
        if ProcessInfo.processInfo.arguments.contains("--settings") {
            openSettings()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if lock == nil { openSettings() }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        lock == nil ? .terminateNow : .terminateCancel
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        lock?.reconcile(with: DisplayCatalog())
        settingsWindow?.reloadDisplays()
    }

    func applicationDidBecomeActive(_ notification: Notification) { lock?.focusChanged() }
    func applicationDidResignActive(_ notification: Notification) { lock?.lostApplicationFocus() }
    func applicationShouldSaveSecureApplicationState(_ app: NSApplication) -> Bool { false }
    func applicationShouldRestoreSecureApplicationState(_ app: NSApplication) -> Bool { false }

    @objc private func statusItemPressed(_ button: NSStatusBarButton) {
        guard lock == nil else { return }
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            let y = button.isFlipped ? button.bounds.maxY : button.bounds.minY
            statusMenu.popUp(positioning: nil, at: NSPoint(x: button.bounds.minX, y: y), in: button)
        } else {
            lockNow()
        }
    }

    private func configureMenu(notice: Error? = nil) {
        let menu = NSMenu()
        for (title, action) in [("Khóa ngay", #selector(lockNow)),
                                ("Cài đặt", #selector(openSettings)),
                                ("Thoát", #selector(quit))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        if let notice {
            menu.insertItem(NSMenuItem(title: notice.localizedDescription, action: nil, keyEquivalent: ""), at: 0)
            menu.insertItem(.separator(), at: 1)
        }
        statusMenu = menu
        statusItem.button?.toolTip = notice?.localizedDescription ?? "Bấm để khóa · Bấm phải để mở menu"
    }

    @objc func openSettings() {
        guard lock == nil else { return }
        if let settingsWindow {
            showSettings(settingsWindow)
            return
        }

        let controller = SettingsWindow(settings: settings, passwordStore: passwordStore)
        controller.onSave = { [weak self] new, image in try self?.save(new, image: image) }
        controller.window?.delegate = self
        settingsWindow = controller
        showSettings(controller)
    }

    private func showSettings(_ controller: SettingsWindow) {
        controller.window?.orderFrontRegardless()
        activateShowLock()
        controller.window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === settingsWindow?.window {
            settingsWindow?.clearPasswords()
            settingsWindow = nil
        }
    }

    private func save(_ new: Settings, image: Data?) throws {
        try new.validate()
        try hotKey.register(new.hotKey)
        do {
            if let image { try Artwork.saveCustomImage(image) }
            try store.save(new)
        } catch {
            try? hotKey.register(settings.hotKey)
            throw error
        }
        settings = new
        configError = nil
        configureMenu()
    }

    @objc func lockNow() {
        guard lock == nil, errorAlert?.isVisible != true else { return }
        do {
            if let configError { throw configError }
            guard let password = try passwordStore.read(interactive: false) else { throw PasswordStore.Failure.missing }
            guard password.usesPIN else { throw PasswordStore.Failure.needsPIN }
            let catalog = DisplayCatalog()
            let selected = try DisplayPolicy.select(controls: settings.controls, protected: settings.protectedDisplays,
                current: catalog.identities, singleConsent: settings.allowSingleDisplay, mirrored: catalog.mirrored)

            settingsWindow?.window?.close()
            let session = LockSession(settings: settings, password: password)
            session.onEnd = { [weak self] error in
                self?.lock = nil
                // Losing the last control screen must not open an alert on the LED.
                self?.configureMenu(notice: error)
            }
            lock = session
            session.begin(on: selected)
        } catch {
            showError(error)
        }
    }

    private func showError(_ error: Error) {
        if let errorAlert, errorAlert.isVisible { return }
        let catalog = DisplayCatalog()
        let safeDisplay = catalog.identities.first { current in
            !settings.protectedDisplays.contains { $0.couldBeProtected(current) }
        }
        guard !catalog.mirrored, let safeDisplay, let screen = catalog.screens[safeDisplay.id] else {
            configureMenu(notice: error)
            return
        }
        let alert = NSAlert()
        alert.messageText = "HS Locked"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "OK")
        alert.layout()
        let frame = alert.window.frame
        alert.window.setFrameOrigin(NSPoint(x: screen.frame.midX - frame.width / 2,
                                            y: screen.frame.midY - frame.height / 2))
        errorAlert = alert.window
        activateShowLock()
        alert.runModal()
        errorAlert = nil
    }

    @objc private func quit() {
        if lock == nil { NSApp.terminate(nil) }
    }
}
