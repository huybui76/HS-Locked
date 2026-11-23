import AppKit
import Carbon
import ShowLockCore

private let hotKeySignature: OSType = 0x534C434B // SLCK

final class GlobalHotKey {
    struct RegistrationError: LocalizedError {
        let status: OSStatus
        var errorDescription: String? {
            "Không đăng ký được phím tắt (\(status)). Phím này có thể đang được dùng."
        }
    }

    private var handler: EventHandlerRef?
    private var reference: EventHotKeyRef?
    private var activeID: UInt32 = 0
    private var combination: HotKey?
    var onPressed: (() -> Void)?

    func register(_ hotKey: HotKey) throws {
        if let combination, combination.keyCode == hotKey.keyCode, combination.modifiers == hotKey.modifiers {
            return
        }

        if handler == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                               EventParamType(typeEventHotKeyID), nil,
                                               MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard status == noErr, id.signature == hotKeySignature else { return OSStatus(eventNotHandledErr) }
                let owner = Unmanaged<GlobalHotKey>.fromOpaque(context).takeUnretainedValue()
                guard id.id == owner.activeID else { return OSStatus(eventNotHandledErr) }
                owner.onPressed?()
                return noErr
            }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard status == noErr else { throw RegistrationError(status: status) }
        }

        let next = activeID &+ 1
        var candidate: EventHotKeyRef?
        let status = RegisterEventHotKey(hotKey.keyCode, hotKey.modifiers,
                                         EventHotKeyID(signature: hotKeySignature, id: next),
                                         GetApplicationEventTarget(), 0, &candidate)
        guard status == noErr, let candidate else { throw RegistrationError(status: status) }
        if let reference { UnregisterEventHotKey(reference) }
        reference = candidate
        combination = hotKey
        activeID = next
    }

    deinit {
        if let reference { UnregisterEventHotKey(reference) }
        if let handler { RemoveEventHandler(handler) }
    }
}

final class HotKeyRecorder: NSButton {
    var combination = HotKey.standard { didSet { title = combination.label } }
    var onInvalid: (() -> Void)?
    private var recording = false

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        recording = true
        title = "Nhấn tổ hợp phím…"
    }

    override func resignFirstResponder() -> Bool {
        stopRecording()
        return super.resignFirstResponder()
    }

    func stopRecording() {
        recording = false
        title = combination.label
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard recording else { return super.performKeyEquivalent(with: event) }
        keyDown(with: event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        if !recording, event.keyCode == kVK_Space || event.keyCode == kVK_Return {
            recording = true
            title = "Nhấn tổ hợp phím…"
            return
        }
        guard recording else { super.keyDown(with: event); return }
        guard event.keyCode != kVK_Escape else { stopRecording(); return }

        let flags = event.modifierFlags
        let mapping: [(NSEvent.ModifierFlags, Int, String)] = [
            (.control, controlKey, "⌃"), (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")
        ]
        let character = event.characters(byApplyingModifiers: [])?.uppercased() ?? ""
        guard (flags.contains(.command) || flags.contains(.control) || flags.contains(.option)),
              character.utf8.count == 1, let ascii = character.utf8.first,
              (65...90).contains(ascii) || (48...57).contains(ascii) else {
            onInvalid?()
            return
        }
        let selected = mapping.filter { flags.contains($0.0) }
        let modifiers = selected.reduce(UInt32.zero) { $0 | UInt32($1.1) }
        combination = HotKey(keyCode: UInt32(event.keyCode), modifiers: modifiers,
                             label: selected.map { $0.2 }.joined() + character)
        stopRecording()
    }
}
