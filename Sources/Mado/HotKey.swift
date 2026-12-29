import AppKit
import Carbon.HIToolbox

private var madoHotKeyHandler: (() -> Void)?
private let madoHotKeyCallback: EventHandlerUPP = { _, _, _ in
    madoHotKeyHandler?()
    return noErr
}

/// Carbon の RegisterEventHotKey によるグローバルショートカット。
/// 登録に失敗した場合は OSStatus を返し、呼び出し側で衝突として扱う。
final class HotKeyManager {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let hotKeyID = EventHotKeyID(signature: OSType(0x4D41444F), id: 1) // 'MADO'

    init() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), madoHotKeyCallback, 1, &eventType, nil, &handlerRef)
    }

    deinit {
        unregister()
        if let h = handlerRef { RemoveEventHandler(h) }
    }

    func register(keyCode: UInt32, modifiers: UInt32, handler: @escaping () -> Void) -> OSStatus {
        unregister()
        madoHotKeyHandler = handler
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetEventDispatcherTarget(), 0, &ref)
        if status != noErr {
            hotKeyRef = nil
            madoHotKeyHandler = nil
        } else {
            hotKeyRef = ref
        }
        return status
    }

    func unregister() {
        if let r = hotKeyRef {
            UnregisterEventHotKey(r)
            hotKeyRef = nil
        }
        madoHotKeyHandler = nil
    }
}
