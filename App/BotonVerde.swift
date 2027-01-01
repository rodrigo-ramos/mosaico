import AppKit
import ApplicationServices

/// Detecta cuándo el cursor se detiene en el botón verde de una ventana.
/// macOS no permite agregar opciones a su menú, así que el panel se muestra encima.
@MainActor
final class GreenButtonWatcher {
    var isEnabled: @MainActor () -> Bool = { true }
    var onHover: @MainActor (ActiveWindow, CGRect) -> Void = { _, _ in }
    private var monitor: Any?
    private var pending: Task<Void, Never>?

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown]) { [weak self] event in
            let moved = event.type == .mouseMoved
            MainActor.assumeIsolated { self?.mouse(moved: moved) }
        }
    }

    private func mouse(moved: Bool) {
        pending?.cancel()
        pending = nil
        guard moved, isEnabled() else { return }
        // Solo consulta cuando el cursor se detiene.
        pending = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            self?.check()
        }
    }

    private func check() {
        guard AX.isTrusted(prompt: false) else { return }
        let mouse = NSEvent.mouseLocation
        let point = CGPoint(x: mouse.x, y: WindowManager.primaryHeight - mouse.y)
        guard let top = AX.visibleWindows().first(where: { $0.frame.contains(point) }), top.pid != getpid(),
              point.x - top.frame.minX < 140, point.y - top.frame.minY < 80 else { return }
        for window in AX.windows(AX.app(top.pid)) {
            guard let frame = AX.frame(window), !matchWindows(ordered: [top], candidates: [top.pid: [frame]]).isEmpty
            else { continue }
            for name in ["AXFullScreenButton", "AXZoomButton"] {
                guard let button = AX.element(window, name), let area = AX.frame(button),
                      area.insetBy(dx: -3, dy: -3).contains(point) else { continue }
                let app = NSRunningApplication(processIdentifier: top.pid)?.localizedName ?? String(localized: "Ventana")
                return onHover(ActiveWindow(element: window, pid: top.pid, appName: app, frame: frame), area)
            }
        }
    }
}
