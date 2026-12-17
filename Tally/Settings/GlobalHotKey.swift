import AppKit
import Carbon

struct GlobalShortcut: Codable, Equatable {
    let keyCode: UInt32
    let modifiers: UInt32
    let keyLabel: String

    var label: String {
        let symbols = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return symbols.compactMap { modifiers & UInt32($0.0) != 0 ? $0.1 : nil }.joined() + keyLabel
    }

    var isValid: Bool {
        let allowed = UInt32(cmdKey | controlKey | optionKey | shiftKey)
        return modifiers & ~allowed == 0 && modifiers.nonzeroBitCount >= 2
            && keyCode <= UInt32(UInt16.max) && !keyLabel.isEmpty
    }

    init(keyCode: UInt32, modifiers: UInt32, keyLabel: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyLabel = keyLabel
    }

    init?(event: NSEvent) {
        let flags = event.modifierFlags
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }

        let key: String
        switch Int(event.keyCode) {
        case kVK_Space: key = "Space"
        case kVK_LeftArrow: key = "←"
        case kVK_RightArrow: key = "→"
        case kVK_UpArrow: key = "↑"
        case kVK_DownArrow: key = "↓"
        default:
            guard let character = event.charactersIgnoringModifiers, character.count == 1,
                  character.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else { return nil }
            key = character.uppercased()
        }
        self.init(keyCode: UInt32(event.keyCode), modifiers: modifiers, keyLabel: key)
        guard isValid else { return nil }
    }
}

@MainActor
final class GlobalHotKey {
    private static var nextID: UInt32 = 0
    private static let signature: OSType = 0x54616C79 // Taly
    private let action: () -> Void
    private let id: UInt32
    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?
    private(set) var shortcut: GlobalShortcut?

    init(action: @escaping () -> Void) {
        self.action = action
        Self.nextID += 1
        id = Self.nextID
    }

    deinit {
        if let registration { UnregisterEventHotKey(registration) }
        if let handler { RemoveEventHandler(handler) }
    }

    func set(_ next: GlobalShortcut?) throws {
        if next == shortcut { return }
        guard let next else {
            if let registration { UnregisterEventHotKey(registration) }
            registration = nil
            shortcut = nil
            return
        }
        guard next.isValid else { throw RegistrationError.invalid }
        if let shortcut, next.keyCode == shortcut.keyCode, next.modifiers == shortcut.modifiers {
            self.shortcut = next
            return
        }
        try installHandler()

        var candidate: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: Self.signature, id: id)
        let status = RegisterEventHotKey(
            next.keyCode, next.modifiers, identifier, GetApplicationEventTarget(),
            UInt32(kEventHotKeyExclusive), &candidate
        )
        guard status == noErr, let candidate else { throw RegistrationError.system(status) }
        if let registration { UnregisterEventHotKey(registration) }
        registration = candidate
        shortcut = next
    }

    private func installHandler() throws {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let status = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &identifier
            )
            guard status == noErr else { return OSStatus(eventNotHandledErr) }

            // Carbon application target events run on the main event loop.
            return MainActor.assumeIsolated {
                let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
                guard identifier.signature == GlobalHotKey.signature, identifier.id == hotKey.id else {
                    return OSStatus(eventNotHandledErr)
                }
                hotKey.action()
                return noErr
            }
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { throw RegistrationError.system(status) }
    }

    private enum RegistrationError: LocalizedError {
        case invalid
        case system(OSStatus)

        var errorDescription: String? {
            switch self {
            case .invalid: "Use a key with at least two modifiers."
            case .system(OSStatus(eventHotKeyExistsErr)): "That shortcut is already in use. Choose another combination."
            case .system(let status): "macOS couldn’t register the shortcut (\(status)). Choose another combination."
            }
        }
    }
}
