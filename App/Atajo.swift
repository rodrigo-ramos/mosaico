import AppKit
import Carbon

struct Shortcut {
    let name: String
    let keyCode: Int
    let modifiers: Int

    static let all: [Shortcut] = [
        Shortcut(name: "⌃⌥M", keyCode: kVK_ANSI_M, modifiers: controlKey | optionKey),
        Shortcut(name: "⌃⌥V", keyCode: kVK_ANSI_V, modifiers: controlKey | optionKey),
        Shortcut(name: "⌃⌥⌘M", keyCode: kVK_ANSI_M, modifiers: controlKey | optionKey | cmdKey),
        Shortcut(name: "⌃⌥" + String(localized: "Espacio"), keyCode: kVK_Space, modifiers: controlKey | optionKey),
    ]
}

/// Atajo global. Usa Carbon porque no necesita permisos adicionales.
@MainActor
final class HotKey {
    static let shared = HotKey()
    var action: @MainActor () -> Void = {}
    private var reference: EventHotKeyRef?
    private var installed = false

    /// Devuelve false si otra app ya usa la combinación.
    func register(_ shortcut: Shortcut) -> Bool {
        if !installed {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                MainActor.assumeIsolated { HotKey.shared.action() }
                return noErr
            }, 1, &type, nil, nil)
            installed = true
        }
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        let id = EventHotKeyID(signature: 0x4D4F_5341, id: 1)
        return RegisterEventHotKey(UInt32(shortcut.keyCode), UInt32(shortcut.modifiers), id,
                                   GetApplicationEventTarget(), 0, &reference) == noErr
    }
}
