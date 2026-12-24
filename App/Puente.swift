import AppKit
import ApplicationServices

// Todo lo que depende del puente con Objective-C y Core Foundation está en este archivo.

@MainActor
final class ActionTarget: NSObject {
    private let handler: @MainActor () -> Void
    init(_ handler: @escaping @MainActor () -> Void) { self.handler = handler }
    @objc func run(_ sender: Any?) { handler() }
}

@MainActor private var actionKey: UInt8 = 0

extension NSControl {
    func onAction(_ handler: @escaping @MainActor () -> Void) {
        let t = ActionTarget(handler)
        target = t
        action = #selector(ActionTarget.run(_:))
        objc_setAssociatedObject(self, &actionKey, t, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
}

extension NSMenuItem {
    @MainActor func onAction(_ handler: @escaping @MainActor () -> Void) {
        let t = ActionTarget(handler)
        target = t
        action = #selector(ActionTarget.run(_:))
        representedObject = t
    }
}

/// Acceso mínimo a la API de Accesibilidad.
enum AX {
    static func isTrusted(prompt: Bool) -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": prompt] as CFDictionary)
    }

    static func app(_ pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, 1)
        return element
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success else { return nil }
        return result
    }

    static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let v = value(element, attribute), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    static func windows(_ app: AXUIElement) -> [AXUIElement] {
        value(app, "AXWindows") as? [AXUIElement] ?? []
    }

    static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        value(element, attribute) as? String
    }

    static func bool(_ element: AXUIElement, _ attribute: String) -> Bool {
        value(element, attribute) as? Bool ?? false
    }

    static func setBool(_ element: AXUIElement, _ attribute: String, _ on: Bool) {
        AXUIElementSetAttributeValue(element, attribute as CFString, on as CFTypeRef)
    }

    /// Marco con el origen arriba a la izquierda de la pantalla principal.
    static func frame(_ element: AXUIElement) -> CGRect? {
        guard let p = value(element, "AXPosition"), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = value(element, "AXSize"), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &origin),
              AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    @discardableResult
    static func setPosition(_ element: AXUIElement, _ point: CGPoint) -> Bool {
        var p = point
        guard let v = AXValueCreate(.cgPoint, &p) else { return false }
        return AXUIElementSetAttributeValue(element, "AXPosition" as CFString, v) == .success
    }

    @discardableResult
    static func setSize(_ element: AXUIElement, _ size: CGSize) -> Bool {
        var s = size
        guard let v = AXValueCreate(.cgSize, &s) else { return false }
        return AXUIElementSetAttributeValue(element, "AXSize" as CFString, v) == .success
    }

    /// Ventanas normales visibles, de adelante hacia atrás. No necesita permiso de grabar pantalla.
    static func visibleWindows() -> [(pid: Int32, frame: CGRect)] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
            return (pid, frame)
        }
    }
}

extension NSScreen {
    var isBuiltIn: Bool {
        guard let n = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return false }
        return CGDisplayIsBuiltin(n.uint32Value) != 0
    }
}
