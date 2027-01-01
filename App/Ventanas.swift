import AppKit
import ApplicationServices

struct ActiveWindow {
    let element: AXUIElement
    let pid: pid_t
    let appName: String
    let frame: CGRect
}

/// Encuentra y mueve ventanas de otras apps.
@MainActor
final class WindowManager {
    private var lastExternalApp: NSRunningApplication?

    init() {
        lastExternalApp = NSWorkspace.shared.frontmostApplication
        _ = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rememberFrontmost() }
        }
    }

    private func rememberFrontmost() {
        if let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid() {
            lastExternalApp = app
        }
    }

    // MARK: Pantallas

    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    /// Área útil (sin menú ni Dock) con el origen arriba.
    static func area(of screen: NSScreen) -> CGRect {
        Geometry.flip(screen.visibleFrame, primaryHeight: primaryHeight)
    }

    static func screen(for frame: CGRect) -> NSScreen? {
        let all = NSScreen.screens
        let frames = all.map { Geometry.flip($0.frame, primaryHeight: primaryHeight) }
        return Geometry.bestScreen(for: frame, among: frames).map { all[$0] }
    }

    static func name(of screen: NSScreen) -> String {
        if screen.isBuiltIn { return "Mac" }
        let name = screen.localizedName
        return name.localizedCaseInsensitiveContains("sidecar") ? "iPad" : name
    }

    // MARK: Ventanas

    func activeWindow() -> ActiveWindow? {
        rememberFrontmost()
        guard let app = lastExternalApp, !app.isTerminated else { return nil }
        let pid = app.processIdentifier
        let ax = AX.app(pid)
        guard let window = AX.element(ax, "AXFocusedWindow") ?? AX.element(ax, "AXMainWindow"),
              let frame = AX.frame(window) else { return nil }
        return ActiveWindow(element: window, pid: pid, appName: app.localizedName ?? String(localized: "Ventana"), frame: frame)
    }

    func move(_ window: ActiveWindow, to zone: UnitRect, on screen: NSScreen, gap: Double) {
        place(window.element, pid: window.pid, zone: zone, screen: screen, gap: gap)
    }

    /// Reparte ventanas: primero la activa y después las visibles en la pantalla elegida,
    /// de la más reciente a la más antigua. Devuelve cuántas acomodó.
    @discardableResult
    func arrange(_ layout: Layout, active: ActiveWindow?, on screen: NSScreen, gap: Double) -> Int {
        let ordered = AX.visibleWindows().filter { $0.pid != getpid() }
        var elements: [Int32: [AXUIElement]] = [:]
        var frames: [Int32: [CGRect]] = [:]
        for pid in Set(ordered.map(\.pid)) {
            let standard = AX.windows(AX.app(pid)).filter {
                AX.string($0, "AXSubrole") == "AXStandardWindow"
                    && !AX.bool($0, "AXMinimized") && !AX.bool($0, "AXFullScreen")
            }
            let framed = standard.compactMap { w in AX.frame(w).map { (w, $0) } }
            elements[pid] = framed.map(\.0)
            frames[pid] = framed.map(\.1)
        }

        var queue: [(element: AXUIElement, pid: Int32)] = []
        if let active { queue.append((active.element, active.pid)) }
        for ref in matchWindows(ordered: ordered, candidates: frames) {
            guard let element = elements[ref.pid]?[ref.index], let frame = frames[ref.pid]?[ref.index],
                  WindowManager.screen(for: frame) == screen else { continue }
            if let active, CFEqual(element, active.element) { continue }
            queue.append((element, ref.pid))
        }

        let pairs = Array(zip(queue, layout.zones))
        for (window, zone) in pairs {
            place(window.element, pid: window.pid, zone: zone.rect, screen: screen, gap: gap)
        }
        return pairs.count
    }

    private func place(_ window: AXUIElement, pid: pid_t, zone: UnitRect, screen: NSScreen, gap: Double) {
        let area = WindowManager.area(of: screen)
        let target = Geometry.frame(for: zone, in: area, gap: CGFloat(gap))
        guard AX.bool(window, "AXFullScreen") else {
            return setFrame(window, pid: pid, target: target, area: area)
        }
        // Hay que salir de pantalla completa y esperar la animación antes de mover.
        AX.setBool(window, "AXFullScreen", false)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            self.setFrame(window, pid: pid, target: target, area: area)
        }
    }

    private func setFrame(_ window: AXUIElement, pid: pid_t, target: CGRect, area: CGRect) {
        // Con este modo activo, algunas apps (Chrome, Electron) animan o ignoran el cambio.
        let app = AX.app(pid)
        let enhanced = AX.bool(app, "AXEnhancedUserInterface")
        if enhanced { AX.setBool(app, "AXEnhancedUserInterface", false) }
        defer { if enhanced { AX.setBool(app, "AXEnhancedUserInterface", true) } }

        // macOS limita el tamaño según la pantalla actual: se ajusta antes y después de mover.
        AX.setSize(window, target.size)
        guard AX.setPosition(window, target.origin) else { return NSSound.beep() }
        AX.setSize(window, target.size)

        if let actual = AX.frame(window) {
            let origin = Geometry.originKeepingInside(target: target, actualSize: actual.size, area: area)
            if abs(origin.x - actual.minX) > 1 || abs(origin.y - actual.minY) > 1 {
                AX.setPosition(window, origin)
            }
        }
    }
}
