import AppKit
import Carbon.HIToolbox
import MadoCore

enum HotKeyAction: Hashable {
    case cycle(reverse: Bool)
    case placement(String)
}

extension ControlProfile {
    var bindings: [HotKeyAction: Shortcut] {
        var result = [HotKeyAction: Shortcut]()
        if let cycle {
            result[.cycle(reverse: false)] = cycle
            result[.cycle(reverse: true)] = cycle.reversedCycle
        }
        for placement in placements.placements {
            result[.placement(placement.id)] = placements.shortcut(for: placement)
        }
        return result
    }
}

final class HotKeyManager {
    private struct Registration {
        let shortcut: Shortcut
        let id: UInt32
        let ref: EventHotKeyRef
    }

    private static let madoSignature: OSType = 0x4D41444F
    private static var nextID: UInt32 = 1
    private var registrations = [HotKeyAction: Registration]()
    private var handlerRef: EventHandlerRef?
    private var handler: ((HotKeyAction) -> Void)?

    private static let callback: EventHandlerUPP = { _, event, context in
        guard let event, let context else { return OSStatus(eventNotHandledErr) }
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                       EventParamType(typeEventHotKeyID), nil,
                                       MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
        let manager = Unmanaged<HotKeyManager>.fromOpaque(context).takeUnretainedValue()
        guard status == noErr, hotKeyID.signature == HotKeyManager.madoSignature,
              let action = manager.registrations.first(where: { $0.value.id == hotKeyID.id })?.key,
              let handler = manager.handler else { return OSStatus(eventNotHandledErr) }
        handler(action)
        return noErr
    }

    deinit {
        unregister()
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }

    func update(_ desired: [HotKeyAction: Shortcut],
                handler: @escaping (HotKeyAction) -> Void) -> [HotKeyAction: OSStatus] {
        if desired.isEmpty {
            unregister()
            return [:]
        }
        if handlerRef == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetEventDispatcherTarget(), Self.callback, 1, &type,
                                             Unmanaged.passUnretained(self).toOpaque(), &handlerRef)
            if status != noErr { return desired.mapValues { _ in status } }
        }

        for (action, registration) in registrations {
            if let shortcut = desired[action],
               shortcut.keyCode == registration.shortcut.keyCode,
               shortcut.modifiers == registration.shortcut.modifiers { continue }
            UnregisterEventHotKey(registration.ref)
            registrations.removeValue(forKey: action)
        }

        var failures = [HotKeyAction: OSStatus]()
        for (action, shortcut) in desired where registrations[action] == nil {
            let hotKeyID = EventHotKeyID(signature: Self.madoSignature, id: Self.nextID)
            Self.nextID += 1
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, hotKeyID,
                                             GetEventDispatcherTarget(), OptionBits(kEventHotKeyExclusive), &ref)
            if status == noErr, let ref {
                registrations[action] = Registration(shortcut: shortcut, id: hotKeyID.id, ref: ref)
            } else {
                failures[action] = status == noErr ? OSStatus(paramErr) : status
            }
        }
        self.handler = registrations.isEmpty ? nil : handler
        return failures
    }

    func unregister() {
        for registration in registrations.values { UnregisterEventHotKey(registration.ref) }
        registrations.removeAll()
        handler = nil
    }

    static func shortcut(for event: NSEvent) -> Shortcut {
        let flags = event.modifierFlags
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= Shortcut.control }
        if flags.contains(.option) { modifiers |= Shortcut.option }
        if flags.contains(.shift) { modifiers |= Shortcut.shift }
        if flags.contains(.command) { modifiers |= Shortcut.cmd }
        return Shortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers,
                        display: Shortcut.displayString(modifiers: modifiers, key: keyName(for: event)))
    }

    private static func keyName(for event: NSEvent) -> String {
        switch Int(event.keyCode) {
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Space: return "Space"
        case kVK_Delete: return "⌫"
        case kVK_ForwardDelete: return "⌦"
        case kVK_Escape: return "⎋"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_DownArrow: return "↓"
        case kVK_UpArrow: return "↑"
        case kVK_Home: return "Home"
        case kVK_End: return "End"
        case kVK_PageUp: return "Page Up"
        case kVK_PageDown: return "Page Down"
        case kVK_ANSI_KeypadClear: return "Clear"
        case kVK_ANSI_KeypadEnter: return "⌤"
        case kVK_JIS_Eisu: return "英数"
        case kVK_JIS_Kana: return "かな"
        default: break
        }
        if let key = event.specialKey, (NSEvent.SpecialKey.f1.rawValue...NSEvent.SpecialKey.f35.rawValue).contains(key.rawValue) {
            return "F\(key.rawValue - NSEvent.SpecialKey.f1.rawValue + 1)"
        }
        let text = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers ?? ""
        if text.isEmpty || text.unicodeScalars.contains(where: { [.control, .privateUse].contains($0.properties.generalCategory) }) {
            return "キー \(event.keyCode)"
        }
        return event.modifierFlags.contains(.numericPad) ? "テンキー \(text)" : text.uppercased()
    }
}
