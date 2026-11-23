import AppKit
import ShowLockCore
import UniformTypeIdentifiers

final class SettingsWindow: NSWindowController {
    private enum Role: Int {
        case none, control, led
    }

    private struct DisplayRow {
        let identity: DisplayIdentity
        let role: NSPopUpButton
    }

    private let displayList = NSStackView()
    private let single = NSButton(checkboxWithTitle: "Cho phép phủ khi chỉ có một màn hình", target: nil, action: nil)
    private let biometrics = NSButton(checkboxWithTitle: "Mở bằng vân tay", target: nil, action: nil)
    private let blur = NSButton(checkboxWithTitle: "Làm mờ (blur)", target: nil, action: nil)
    private let dim = NSSlider(value: 0.85, minValue: 0.25, maxValue: 0.95, target: nil, action: nil)
    private let message = NSTextField(string: "")
    private let detail = NSTextField(string: "")
    private let firstFontSize = NSPopUpButton()
    private let secondFontSize = NSPopUpButton()
    private let artworkChoice = NSPopUpButton()
    private let artworkSize = NSPopUpButton()
    private let imagePreview = NSImageView()
    private var draftImage: Data?
    private let hotKey = HotKeyRecorder(title: "", target: nil, action: nil)
    private let oldPassword = NSSecureTextField(string: "")
    private let newPassword = NSSecureTextField(string: "")
    private let confirmation = NSSecureTextField(string: "")
    private let credentialStatus = NSTextField(wrappingLabelWithString: "")
    private let status = NSTextField(wrappingLabelWithString: "")
    private var rows: [DisplayRow] = []
    private var saved: Settings
    private let passwordStore: PasswordStore
    var onSave: ((Settings, Data?) throws -> Void)?

    init(settings: Settings, passwordStore: PasswordStore) {
        saved = settings
        self.passwordStore = passwordStore
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 405),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Cài đặt HS Locked"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        super.init(window: window)
        buildInterface()
        single.state = settings.allowSingleDisplay ? .on : .off
        biometrics.state = settings.useBiometrics ? .on : .off
        blur.state = settings.blur ? .on : .off
        dim.doubleValue = settings.dim
        message.stringValue = settings.message
        let appearance = settings.overlayAppearance
        detail.stringValue = appearance.lineTwo
        firstFontSize.selectItem(withTag: appearance.firstFontSize)
        secondFontSize.selectItem(withTag: appearance.secondFontSize)
        artworkChoice.selectItem(withTag: appearance.background.rawValue)
        artworkSize.selectItem(withTag: appearance.imageSize.rawValue)
        updateArtworkPreview()
        hotKey.combination = settings.hotKey
        reloadDisplays()
        updateCredentialStatus()
        window.recalculateKeyViewLoop()
        window.center()
    }

    required init?(coder: NSCoder) { nil }

    private func buildInterface() {
        let tabs = NSTabView()
        tabs.translatesAutoresizingMaskIntoConstraints = false

        displayList.orientation = .vertical
        displayList.alignment = .leading
        displayList.spacing = 10
        displayList.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        displayList.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder
        let host = NSView()
        scroll.documentView = host
        host.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(displayList)
        NSLayoutConstraint.activate([
            host.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            displayList.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            displayList.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            displayList.topAnchor.constraint(equalTo: host.topAnchor),
            displayList.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 150),
            scroll.widthAnchor.constraint(equalToConstant: 490)
        ])

        let displayTitle = NSTextField(labelWithString: "Vai trò màn hình")
        displayTitle.font = .systemFont(ofSize: 13, weight: .semibold)
        addTab("Màn hình", views: [displayTitle, scroll, single], to: tabs)

        let firstLine = messageRow(field: message, title: "Dòng 1", placeholder: Settings.defaultMessage,
                                   fontSize: firstFontSize)
        let secondLine = messageRow(field: detail, title: "Dòng 2", placeholder: "Ví dụ liên hệ người điều khiển",
                                    fontSize: secondFontSize)
        artworkChoice.autoenablesItems = false
        artworkChoice.addItems(withTitles: ["Logo HS", "Ảnh riêng", "Ẩn ảnh"])
        for (index, item) in artworkChoice.itemArray.enumerated() { item.tag = index }
        artworkChoice.setAccessibilityLabel("Ảnh dưới ô mã PIN")
        artworkChoice.target = self
        artworkChoice.action = #selector(artworkChanged)
        artworkChoice.item(at: OverlayAppearance.Background.custom.rawValue)?.isEnabled =
            Artwork.hasCustomImage || saved.overlayAppearance.background == .custom
        for (index, title) in ["Nhỏ (144 pt)", "Vừa (240 pt)", "Lớn (360 pt)", "Rất lớn (480 pt)"].enumerated() {
            artworkSize.addItem(withTitle: title)
            artworkSize.lastItem?.tag = OverlayAppearance.ImageSize.allCases[index].rawValue
        }
        artworkSize.setAccessibilityLabel("Kích thước ảnh")
        let choose = NSButton(title: "Chọn ảnh…", target: self, action: #selector(chooseImage))
        choose.bezelStyle = .rounded
        imagePreview.imageScaling = .scaleProportionallyUpOrDown
        imagePreview.wantsLayer = true
        imagePreview.layer?.cornerRadius = 7
        imagePreview.layer?.masksToBounds = true
        NSLayoutConstraint.activate([
            imagePreview.widthAnchor.constraint(equalToConstant: 46),
            imagePreview.heightAnchor.constraint(equalToConstant: 46),
        ])
        let imageControls = row([imagePreview, artworkChoice, choose, artworkSize])
        dim.setAccessibilityLabel("Độ tối lớp phủ")
        dim.widthAnchor.constraint(equalToConstant: 180).isActive = true
        hotKey.bezelStyle = .rounded
        hotKey.setAccessibilityLabel("Ghi phím tắt khóa nhanh")
        hotKey.onInvalid = { [weak self] in self?.status.stringValue = "Dùng một chữ hoặc số kèm ⌘, ⌥ hoặc ⌃." }
        addTab("Lớp phủ", views: [
            firstLine, secondLine, imageControls,
            row([NSTextField(labelWithString: "Độ tối"), dim, blur]),
            row([NSTextField(labelWithString: "Phím tắt khóa nhanh"), hotKey])
        ], to: tabs)

        for (field, label) in [(oldPassword, "Mật khẩu hoặc PIN hiện tại"), (newPassword, "Mã PIN mới (ít nhất 4 chữ số)"),
                               (confirmation, "Nhập lại mã PIN mới")] {
            field.placeholderString = label
            field.setAccessibilityLabel(label)
            field.widthAnchor.constraint(equalToConstant: 280).isActive = true
        }
        biometrics.toolTip = "Touch ID tự chờ ở bên phải màn hình khóa."
        credentialStatus.textColor = .secondaryLabelColor
        credentialStatus.maximumNumberOfLines = 2
        credentialStatus.preferredMaxLayoutWidth = 470
        let change = NSButton(title: "Lưu mã PIN", target: self, action: #selector(changePassword))
        addTab("Mã PIN và vân tay", views: [
            oldPassword, newPassword, confirmation, change, credentialStatus, biometrics
        ], to: tabs)

        let save = NSButton(title: "Lưu cài đặt", target: self, action: #selector(saveSettings))
        save.bezelStyle = .rounded
        status.textColor = .secondaryLabelColor
        status.maximumNumberOfLines = 2
        status.preferredMaxLayoutWidth = 375
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let content = NSView()
        window?.contentView = content
        let footer = row([status, NSView(), save])
        footer.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(tabs)
        content.addSubview(footer)
        NSLayoutConstraint.activate([
            tabs.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            tabs.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            tabs.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            footer.topAnchor.constraint(equalTo: tabs.bottomAnchor, constant: 10),
            footer.leadingAnchor.constraint(equalTo: tabs.leadingAnchor, constant: 6),
            footer.trailingAnchor.constraint(equalTo: tabs.trailingAnchor, constant: -6),
            footer.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
            footer.heightAnchor.constraint(greaterThanOrEqualToConstant: 34)
        ])
    }

    private func row(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 10
        return stack
    }

    private func messageRow(field: NSTextField, title: String, placeholder: String,
                            fontSize: NSPopUpButton) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.widthAnchor.constraint(equalToConstant: 45).isActive = true
        field.placeholderString = placeholder
        field.setAccessibilityLabel(title)
        field.widthAnchor.constraint(equalToConstant: 310).isActive = true
        fontSize.setAccessibilityLabel("Cỡ chữ " + title.lowercased())
        for size in OverlayAppearance.fontSizes {
            fontSize.addItem(withTitle: "\(size) pt")
            fontSize.lastItem?.tag = size
        }
        return row([label, field, fontSize])
    }

    private var selectedArtwork: OverlayAppearance.Background {
        OverlayAppearance.Background(rawValue: artworkChoice.selectedTag()) ?? .hsLogo
    }

    @objc private func artworkChanged() { updateArtworkPreview() }

    private func updateArtworkPreview() {
        artworkSize.isEnabled = selectedArtwork != .hidden
        if selectedArtwork == .custom, let draftImage {
            imagePreview.image = NSImage(data: draftImage)
        } else {
            imagePreview.image = Artwork.image(for: selectedArtwork)
        }
    }

    @objc private func chooseImage() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.title = "Chọn ảnh dưới ô mã PIN"
        panel.allowedContentTypes = [.image]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            do {
                self.draftImage = try Artwork.importImage(at: url)
                self.artworkChoice.item(at: OverlayAppearance.Background.custom.rawValue)?.isEnabled = true
                self.artworkChoice.selectItem(withTag: OverlayAppearance.Background.custom.rawValue)
                self.updateArtworkPreview()
                self.status.stringValue = "Bấm Lưu cài đặt để dùng ảnh đã chọn."
            } catch {
                self.status.stringValue = error.localizedDescription
            }
        }
    }

    private func addTab(_ label: String, views: [NSView], to tabs: NSTabView) {
        let tab = NSTabViewItem(identifier: label)
        tab.label = label
        let page = NSView()
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        page.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: 16),
            stack.topAnchor.constraint(equalTo: page.topAnchor, constant: 20),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: page.trailingAnchor, constant: -16)
        ])
        tab.view = page
        tabs.addTabViewItem(tab)
    }

    func reloadDisplays() {
        let current = DisplayCatalog().identities
        let previous = rows.isEmpty ? (saved.controls, saved.protectedDisplays) : chosenDisplays()
        for subview in displayList.arrangedSubviews { subview.removeFromSuperview() }
        rows.removeAll()
        for identity in current {
            let role: Role
            if previous.1.contains(where: { sameDisplay($0, identity) }) {
                role = .led
            } else if previous.0.contains(where: { $0.matchesControl(identity) }) {
                role = .control
            } else {
                role = .none
            }
            addDisplay(identity, online: true, role: role)
        }
        for (identities, role) in [(previous.0, Role.control), (previous.1, Role.led)] {
            for identity in identities where !current.contains(where: { sameDisplay(identity, $0) }) {
                addDisplay(identity, online: false, role: role)
            }
        }
    }

    private func sameDisplay(_ saved: DisplayIdentity, _ current: DisplayIdentity) -> Bool {
        saved.matchesControl(current) || saved == current
    }

    private func addDisplay(_ identity: DisplayIdentity, online: Bool, role: Role) {
        let name = NSTextField(labelWithString: identity.label + (online ? "" : " · Đã ngắt"))
        name.lineBreakMode = .byTruncatingMiddle
        name.widthAnchor.constraint(equalToConstant: 285).isActive = true
        let popup = NSPopUpButton()
        popup.addItems(withTitles: ["Bỏ qua", "Điều khiển", "LED · Không bao giờ phủ"])
        popup.selectItem(at: role.rawValue)
        popup.setAccessibilityLabel(identity.label)
        displayList.addArrangedSubview(row([name, popup]))
        rows.append(DisplayRow(identity: identity, role: popup))
    }

    private func chosenDisplays() -> ([DisplayIdentity], [DisplayIdentity]) {
        let controls = rows.filter { $0.role.indexOfSelectedItem == Role.control.rawValue }.map(\.identity)
        let protected = rows.filter { $0.role.indexOfSelectedItem == Role.led.rawValue }.map(\.identity)
        return (controls, protected)
    }

    @objc private func saveSettings() {
        var next = saved
        (next.controls, next.protectedDisplays) = chosenDisplays()
        next.allowSingleDisplay = single.state == .on
        next.useBiometrics = biometrics.state == .on
        next.blur = blur.state == .on
        next.dim = dim.doubleValue
        next.message = message.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if next.message.isEmpty { next.message = Settings.defaultMessage }
        next.hotKey = hotKey.combination
        var appearance = next.overlayAppearance
        appearance.lineTwo = detail.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        appearance.firstFontSize = firstFontSize.selectedTag()
        appearance.secondFontSize = secondFontSize.selectedTag()
        appearance.background = selectedArtwork
        appearance.imageSize = OverlayAppearance.ImageSize(rawValue: artworkSize.selectedTag()) ?? .medium
        next.appearance = appearance
        do {
            try onSave?(next, selectedArtwork == .custom ? draftImage : nil)
            if selectedArtwork == .custom { draftImage = nil }
            saved = next
            status.stringValue = "Đã lưu cài đặt."
        } catch {
            status.stringValue = error.localizedDescription
        }
    }

    private func updateCredentialStatus() {
        do {
            let credential = try passwordStore.read()
            oldPassword.isEnabled = credential != nil
            if let credential {
                credentialStatus.stringValue = credential.usesPIN ? "Đã đặt mã PIN HS Locked."
                    : "Nhập mật khẩu hiện tại để chuyển sang mã PIN."
            } else {
                credentialStatus.stringValue = "Cần đặt mã PIN trước khi khóa."
            }
        } catch {
            credentialStatus.stringValue = error.localizedDescription
        }
    }

    @objc private func changePassword() {
        let old = oldPassword.stringValue
        let new = newPassword.stringValue
        let repeated = confirmation.stringValue
        clearPasswords()
        do {
            try passwordStore.change(old: old, new: new, confirmation: repeated)
            updateCredentialStatus()
            status.stringValue = "Đã lưu mã PIN."
        } catch {
            status.stringValue = error.localizedDescription
        }
    }

    func clearPasswords() {
        window?.endEditing(for: nil)
        oldPassword.stringValue = ""
        newPassword.stringValue = ""
        confirmation.stringValue = ""
    }
}
