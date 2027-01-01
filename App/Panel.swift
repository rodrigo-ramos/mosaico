import AppKit

/// Panel que recibe el teclado sin quitarle el foco a la app activa.
final class KeyPanel: NSPanel {
    var onCancel: @MainActor () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onCancel() } else { super.keyDown(with: event) }
    }
}

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    private let store: SettingsStore
    private let windows: WindowManager
    private let overlay = PreviewOverlay()
    private var panel: KeyPanel?
    private var outsideClicks: Any?
    private var hoverTask: Task<Void, Never>?
    private var target: ActiveWindow?
    private var screen: NSScreen?
    private var closedAt = Date.distantPast
    /// Con «Repartir», pulsar una miniatura acomoda varias ventanas en vez de una.
    private var arranging = false
    private var caption: NSTextField?
    private var showingMenu = false

    var makeMenu: @MainActor () -> NSMenu = { NSMenu() }

    init(store: SettingsStore, windows: WindowManager) {
        self.store = store
        self.windows = windows
        super.init()
        _ = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    /// `anchor`: marco del icono de la barra de menús; nil si se abrió con el atajo.
    func toggle(anchor: NSRect?) {
        if panel != nil { return close() }
        // El mismo clic en el icono ya cerró el panel: no volver a abrirlo.
        if anchor != nil, Date().timeIntervalSince(closedAt) < 0.3 { return }
        guard AX.isTrusted(prompt: false) else { return askPermission() }

        target = windows.activeWindow()
        screen = target.flatMap { WindowManager.screen(for: $0.frame) } ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }

        let p = makePanel()
        let size = p.frame.size
        let home = anchor.flatMap { a in NSScreen.screens.first { $0.frame.intersects(a) } } ?? screen
        let area = home.visibleFrame
        var origin = NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2)
        if let anchor { origin = NSPoint(x: anchor.midX - size.width / 2, y: anchor.minY - size.height - 6) }
        origin.x = max(area.minX + 8, min(origin.x, area.maxX - size.width - 8))
        origin.y = max(area.minY + 8, origin.y)
        p.setFrameOrigin(origin)
        p.makeKeyAndOrderFront(nil)
    }

    /// Muestra el panel encima del menú del botón verde, sin quitarle el foco a nadie.
    /// Se cierra solo cuando el cursor se aleja.
    func showBeside(button: CGRect, window: ActiveWindow) {
        guard panel == nil, let home = WindowManager.screen(for: button) else { return }
        target = window
        screen = home
        let p = makePanel()
        let menu = Geometry.systemMenu(below: button)
        let height = WindowManager.primaryHeight
        let origin = Geometry.panelOrigin(over: menu, size: p.frame.size, area: WindowManager.area(of: home))
        p.setFrame(Geometry.flip(CGRect(origin: origin, size: p.frame.size), primaryHeight: height), display: true)
        p.orderFrontRegardless()

        hoverTask = Task { @MainActor [weak self] in
            var away = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard let self, let panel = self.panel, !Task.isCancelled else { return }
                let mouse = NSEvent.mouseLocation
                let point = CGPoint(x: mouse.x, y: height - mouse.y)
                let frame = Geometry.flip(panel.frame, primaryHeight: height)
                // Con el teclado, los botones del panel responden al primer clic y Esc lo cierra.
                if frame.contains(point), !panel.isKeyWindow { panel.makeKey() }
                let inside = [button, menu, frame].contains { $0.insetBy(dx: -14, dy: -14).contains(point) }
                away = inside || self.showingMenu || NSEvent.pressedMouseButtons != 0 ? 0 : away + 1
                if away >= 5 { return self.close() }
            }
        }
    }

    private func makePanel() -> KeyPanel {
        let p = KeyPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isReleasedWhenClosed = false
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        // Por delante del menú de macOS del botón verde, que queda tapado.
        p.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.delegate = self
        p.onCancel = { [weak self] in self?.close() }
        panel = p
        arranging = false
        rebuild()
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        return p
    }

    func close() {
        guard let p = panel else { return }
        hoverTask?.cancel()
        hoverTask = nil
        panel = nil
        closedAt = Date()
        overlay.hide()
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        p.delegate = nil
        p.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) { close() }

    // MARK: Contenido

    private func rebuild() {
        guard let panel, let screen else { return }
        overlay.hide()
        let margin: CGFloat = 12, cellWidth: CGFloat = 52, spacing: CGFloat = 10, columns = 4
        let width = margin * 2 + cellWidth * CGFloat(columns) + spacing * CGFloat(columns - 1)

        // Encabezado
        let header = FlippedView(frame: .zero)
        let mode = NSSegmentedControl(labels: [String(localized: "Mover"), String(localized: "Repartir")], trackingMode: .selectOne, target: nil, action: nil)
        mode.controlSize = .small
        mode.font = NSFont.systemFont(ofSize: 11)
        mode.selectedSegment = arranging ? 1 : 0
        mode.setToolTip(String(localized: "Mueve la ventana activa a la zona que pulses"), forSegment: 0)
        mode.setToolTip(String(localized: "Reparte la ventana activa y las siguientes en la distribución que pulses"), forSegment: 1)
        mode.frame = NSRect(x: margin, y: 10, width: width - margin * 2 - 28, height: 20)
        mode.onAction { [weak self, weak mode] in
            self?.arranging = mode?.selectedSegment == 1
            self?.describe(nil)
        }
        header.addSubview(mode)

        let gear = NSButton(title: "", target: nil, action: nil)
        gear.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: String(localized: "Opciones"))
        gear.toolTip = String(localized: "Opciones y distribuciones propias")
        gear.isBordered = false
        gear.frame = NSRect(x: width - margin - 20, y: 10, width: 20, height: 20)
        gear.onAction { [weak self, weak gear] in
            guard let self, let gear else { return }
            // El panel va por delante de los menús: baja mientras este está abierto.
            let level = self.panel?.level
            self.panel?.level = .floating
            self.showingMenu = true
            self.makeMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: 24), in: gear)
            self.showingMenu = false
            if let level { self.panel?.level = level }
        }
        header.addSubview(gear)
        var headerHeight: CGFloat = 40

        let screens = NSScreen.screens
        if screens.count > 1 {
            let picker = NSSegmentedControl(frame: NSRect(x: margin, y: headerHeight, width: width - margin * 2, height: 20))
            picker.controlSize = .small
            picker.font = NSFont.systemFont(ofSize: 11)
            picker.segmentCount = screens.count
            picker.trackingMode = .selectOne
            for (i, s) in screens.enumerated() {
                picker.setLabel(WindowManager.name(of: s), forSegment: i)
                picker.setWidth((width - margin * 2) / CGFloat(screens.count) - 4, forSegment: i)
            }
            picker.selectedSegment = screens.firstIndex(of: screen) ?? 0
            picker.onAction { [weak self, weak picker] in
                guard let self, let picker, screens.indices.contains(picker.selectedSegment) else { return }
                self.screen = screens[picker.selectedSegment]
                self.rebuildKeepingTop()
            }
            header.addSubview(picker)
            headerHeight += 28
        }
        header.frame = NSRect(x: 0, y: 0, width: width, height: headerHeight)

        // Cuadrícula, con la proporción de la pantalla elegida
        let grid = FlippedView(frame: .zero)
        let ratio = screen.frame.height / max(screen.frame.width, 1)
        let thumbWidth = ratio > 1 ? cellWidth * 0.62 : cellWidth
        let thumbHeight = (thumbWidth * ratio).rounded()
        let cellHeight = thumbHeight
        let footerHeight: CGFloat = 24
        // Alto mínimo para tapar el menú de macOS: se reparte entre las filas.
        let rows = CGFloat((Layout.presets.count + columns - 1) / columns)
        let minimum = Geometry.systemMenu(below: .zero).height + 4
        let rowGap = max(10, ((minimum - headerHeight - footerHeight) / rows - cellHeight).rounded(.up))
        var y: CGFloat = 0

        func section(_ name: String, _ layouts: [Layout]) {
            if !name.isEmpty {
                let heading = label(name, size: 10, bold: true, color: .secondaryLabelColor)
                heading.frame = NSRect(x: margin, y: y, width: width - margin * 2, height: 14)
                grid.addSubview(heading)
                y += 18
            }
            for (i, layout) in layouts.enumerated() {
                let x = margin + CGFloat(i % columns) * (cellWidth + spacing)
                let top = y + CGFloat(i / columns) * (cellHeight + rowGap)
                addCell(layout, to: grid, x: x, y: top, width: cellWidth,
                        thumb: NSSize(width: thumbWidth, height: thumbHeight))
            }
            y += CGFloat((layouts.count + columns - 1) / columns) * (cellHeight + rowGap)
        }

        if store.settings.custom.isEmpty {
            section("", Layout.presets)
        } else {
            section(String(localized: "Mis distribuciones"), store.settings.custom)
            section(String(localized: "Distribuciones"), Layout.presets)
        }
        grid.frame = NSRect(x: 0, y: 0, width: width, height: y)

        let available = (NSScreen.screens.map(\.visibleFrame.height).min() ?? 700) - 40
        let height = min(headerHeight + y + footerHeight, available)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: headerHeight, width: width, height: height - headerHeight - footerHeight))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = headerHeight + y + footerHeight > height
        scroll.autohidesScrollers = true
        scroll.documentView = grid

        let content = FlippedView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        content.addSubview(header)
        content.addSubview(scroll)

        // El nombre de la distribución señalada va abajo, para que las miniaturas quepan en poco espacio.
        let footer = label("", size: 11, color: .secondaryLabelColor)
        footer.alignment = .center
        footer.frame = NSRect(x: margin, y: height - footerHeight, width: width - margin * 2, height: 15)
        content.addSubview(footer)
        caption = footer
        describe(nil)

        let background = NSVisualEffectView(frame: content.frame)
        background.material = .popover
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 12
        background.layer?.masksToBounds = true
        background.addSubview(content)

        panel.setContentSize(content.frame.size)
        panel.contentView = background
        panel.invalidateShadow()
    }

    private func rebuildKeepingTop() {
        guard let panel else { return }
        let top = panel.frame.maxY
        rebuild()
        panel.setFrameOrigin(NSPoint(x: panel.frame.minX, y: top - panel.frame.height))
    }

    private func addCell(_ layout: Layout, to grid: NSView, x: CGFloat, y: CGFloat, width: CGFloat, thumb: NSSize) {
        let view = ThumbnailView(layout: layout, frame: NSRect(
            x: x + ((width - thumb.width) / 2).rounded(), y: y, width: thumb.width, height: thumb.height))
        view.onHover = { [weak self] rect in
            self?.describe(rect == nil ? nil : layout.name)
            self?.preview(rect)
        }
        view.onPick = { [weak self] rect in
            guard let self else { return }
            if self.arranging { self.arrange(layout) } else { self.pick(rect) }
        }
        grid.addSubview(view)
    }

    private func describe(_ layoutName: String?) {
        let idle = arranging ? String(localized: "Repartir varias ventanas")
            : target.map { String(localized: "Mover «\($0.appName)»") } ?? String(localized: "Sin ventana activa")
        caption?.stringValue = layoutName ?? idle
    }

    private func preview(_ rect: UnitRect?) {
        guard panel != nil, !arranging, target != nil, let rect, let screen else { return overlay.hide() }
        overlay.show(Geometry.frame(for: rect, in: WindowManager.area(of: screen), gap: CGFloat(store.settings.gap)))
    }

    private func pick(_ rect: UnitRect) {
        guard let target, let screen else { return NSSound.beep() }
        close()
        windows.move(target, to: rect, on: screen, gap: store.settings.gap)
    }

    private func arrange(_ layout: Layout) {
        guard let screen else { return }
        let active = target
        close()
        if windows.arrange(layout, active: active, on: screen, gap: store.settings.gap) == 0 { NSSound.beep() }
    }

    // MARK: Permiso

    private func askPermission() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Mosaico necesita el permiso de Accesibilidad")
        alert.informativeText = String(localized: """
            macOS lo exige para mover ventanas de otras apps. En Ajustes del Sistema > \
            Privacidad y seguridad > Accesibilidad, activa Mosaico y vuelve a abrir el panel.
            """)
        alert.addButton(withTitle: String(localized: "Abrir Ajustes"))
        alert.addButton(withTitle: String(localized: "Ahora no"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
