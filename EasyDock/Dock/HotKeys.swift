import AppKit
import Carbon.HIToolbox

/// ⌃⌥1 … ⌃⌥9 switch to a workspace, ⌃⌥W goes to the next one (Carbon, needs no Accessibility access).
final class HotKeys {
    /// Called with the workspace index, or nil for "next".
    var onPress: ((Int?) -> Void)?

    private var keys: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private static let nextID: UInt32 = 100
    private static let digits = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7,
                                 kVK_ANSI_8, kVK_ANSI_9]

    func setEnabled(_ enabled: Bool) {
        guard enabled == keys.isEmpty else { return }
        guard enabled else {
            keys.forEach { UnregisterEventHotKey($0) }
            keys = []
            return
        }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
                guard let userData, let event else { return noErr }
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                  MemoryLayout<EventHotKeyID>.size, nil, &id)
                let owner = Unmanaged<HotKeys>.fromOpaque(userData).takeUnretainedValue()
                let index = id.id == HotKeys.nextID ? nil : Int(id.id)
                DispatchQueue.main.async { owner.onPress?(index) }
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        for (index, code) in Self.digits.enumerated() { register(UInt32(code), id: UInt32(index)) }
        register(UInt32(kVK_ANSI_W), id: Self.nextID)
    }

    private func register(_ code: UInt32, id: UInt32) {
        var key: EventHotKeyRef?
        let status = RegisterEventHotKey(code, UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x4544_434B, id: id), // "EDCK"
                                         GetApplicationEventTarget(), 0, &key)
        if status == noErr, let key { keys.append(key) } else { log.error("Hotkey \(id) is taken (\(status))") }
    }
}
