import AppKit

/// Lienzo del editor: seleccionar zonas y arrastrar las divisiones.
final class CanvasView: FlippedView {
    var root = Node.zone() { didSet { needsDisplay = true; window?.invalidateCursorRects(for: self) } }
    var selected: [Int] = [] { didSet { needsDisplay = true } }
    var onChange: @MainActor () -> Void = {}
    private var dragging: Divider?

    private var area: NSRect { bounds.insetBy(dx: 4, dy: 4) }

    private func unitPoint(_ event: NSEvent) -> (x: Double, y: Double) {
        let p = convert(event.locationInWindow, from: nil)
        return (Double((p.x - area.minX) / area.width), Double((p.y - area.minY) / area.height))
    }

    private func grabRect(_ d: Divider) -> NSRect {
        let from = CGFloat(d.start), length = CGFloat(d.end - d.start), at = CGFloat(d.position)
        return d.axis == .columns
            ? NSRect(x: area.minX + at * area.width - 6, y: area.minY + from * area.height, width: 12, height: length * area.height)
            : NSRect(x: area.minX + from * area.width, y: area.minY + at * area.height - 6, width: length * area.width, height: 12)
    }

    override func resetCursorRects() {
        for d in root.dividers() {
            addCursorRect(grabRect(d), cursor: d.axis == .columns ? .resizeLeftRight : .resizeUpDown)
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        dragging = root.dividers().first { grabRect($0).contains(p) }
        guard dragging == nil else { return }
        let u = unitPoint(event)
        if let zone = root.zones().first(where: { $0.rect.contains(x: u.x, y: u.y) }) { selected = zone.path }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let d = dragging else { return }
        let u = unitPoint(event)
        root.moveDivider(d, to: snapped(d.axis == .columns ? u.x : u.y))
        onChange()
    }

    override func mouseUp(with event: NSEvent) { dragging = nil }

    override func draw(_ dirtyRect: NSRect) {
        for zone in root.zones() {
            let r = Geometry.frame(for: zone.rect, in: area, gap: 4)
            let path = NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8)
            let isSelected = zone.path == selected
            (isSelected ? NSColor.controlAccentColor.withAlphaComponent(0.35)
                        : NSColor.labelColor.withAlphaComponent(0.1)).setFill()
            path.fill()
            path.lineWidth = isSelected ? 2.5 : 1
            (isSelected ? NSColor.controlAccentColor : NSColor.labelColor.withAlphaComponent(0.4)).setStroke()
            path.stroke()

            let text = NSAttributedString(
                string: "\(Int((zone.rect.w * 100).rounded())) × \(Int((zone.rect.h * 100).rounded())) %",
                attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor])
            let size = text.size()
            text.draw(at: NSPoint(x: r.midX - size.width / 2, y: r.midY - size.height / 2))
        }
    }
}

@MainActor
final class EditorController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    private let store: SettingsStore
    private var window: NSWindow?
    private let picker = NSPopUpButton(frame: .zero, pullsDown: false)
    private let nameField = NSTextField(string: "")
    private let canvas = CanvasView(frame: .zero)
    private let deleteButton = NSButton(title: String(localized: "Eliminar"), target: nil, action: nil)
    private var choices: [Layout] = []
    private var editingID: String?
    private var original = Layout(id: "", name: "", root: .zone())

    init(store: SettingsStore) {
        self.store = store
        super.init()
    }

    func show() {
        if window == nil {
            build()
            refreshPicker()
            load(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func build() {
        let size = NSSize(width: 660, height: 560)
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable],
                         backing: .buffered, defer: false)
        w.title = String(localized: "Editor de distribuciones")
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()

        let view = FlippedView(frame: NSRect(origin: .zero, size: size))
        func add(_ v: NSView, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
            v.frame = NSRect(x: x, y: y, width: width, height: height)
            view.addSubview(v)
        }
        func button(_ title: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ action: @escaping @MainActor () -> Void) {
            let b = NSButton(title: title, target: nil, action: nil)
            b.bezelStyle = .rounded
            b.onAction(action)
            add(b, x, y, width, 30)
        }

        add(label(String(localized: "Editar:")), 20, 22, 60, 18)
        picker.onAction { [weak self] in self?.pickerChanged() }
        add(picker, 80, 18, 260, 26)
        add(label(String(localized: "Nombre:")), 360, 22, 60, 18)
        nameField.placeholderString = String(localized: "Mi distribución")
        add(nameField, 420, 19, 220, 24)

        button(String(localized: "2 columnas"), 20, 56, 104) { [weak self] in self?.split(.columns, 2) }
        button(String(localized: "3 columnas"), 124, 56, 104) { [weak self] in self?.split(.columns, 3) }
        button(String(localized: "2 filas"), 228, 56, 84) { [weak self] in self?.split(.rows, 2) }
        button(String(localized: "3 filas"), 312, 56, 84) { [weak self] in self?.split(.rows, 3) }
        button(String(localized: "Quitar zona"), 420, 56, 110) { [weak self] in self?.removeZone() }
        button(String(localized: "Igualar"), 530, 56, 110) { [weak self] in self?.canvas.root.equalize() }

        add(canvas, 20, 98, 620, 388)
        add(label(String(localized: "Pulsa una zona para dividirla. Arrastra las líneas para cambiar el tamaño."),
                  size: 11, color: .secondaryLabelColor), 20, 494, 620, 16)

        deleteButton.bezelStyle = .rounded
        deleteButton.onAction { [weak self] in self?.deleteCurrent() }
        add(deleteButton, 20, 518, 110, 30)
        let save = NSButton(title: String(localized: "Guardar"), target: nil, action: nil)
        save.bezelStyle = .rounded
        save.keyEquivalent = "\r"
        save.onAction { [weak self] in _ = self?.save() }
        add(save, 530, 518, 110, 30)

        w.contentView = view
        window = w
    }

    // MARK: Selección

    private func refreshPicker() {
        picker.removeAllItems()
        choices = store.settings.custom
        // Se agregan al menú directamente: NSPopUpButton descarta títulos repetidos.
        picker.menu?.addItem(NSMenuItem(title: String(localized: "Nueva distribución"), action: nil, keyEquivalent: ""))
        for layout in choices {
            picker.menu?.addItem(NSMenuItem(title: layout.name, action: nil, keyEquivalent: ""))
        }
        for layout in Layout.presets where layout.zones.count > 1 {
            choices.append(layout)
            picker.menu?.addItem(NSMenuItem(title: String(localized: "Copiar: \(layout.name)"), action: nil, keyEquivalent: ""))
        }
        syncPicker()
    }

    private func syncPicker() {
        let i = editingID.flatMap { id in store.settings.custom.firstIndex { $0.id == id } }
        picker.selectItem(at: i.map { $0 + 1 } ?? 0)
    }

    private func pickerChanged() {
        let index = picker.indexOfSelectedItem
        let layout = index > 0 && choices.indices.contains(index - 1) ? choices[index - 1] : nil
        guard confirmDiscard() else { return syncPicker() }
        // Guardar desde el aviso rehace la lista, por eso se usa la distribución ya elegida.
        load(layout)
    }

    private func load(_ layout: Layout?) {
        let isCustom = layout.map { l in store.settings.custom.contains { $0.id == l.id } } ?? false
        editingID = isCustom ? layout?.id : nil
        canvas.root = layout?.root ?? .zone()
        canvas.selected = canvas.root.zones()[0].path
        nameField.stringValue = isCustom ? layout?.name ?? "" : ""
        deleteButton.isHidden = !isCustom
        original = current
        syncPicker()
    }

    private var current: Layout {
        Layout(id: editingID ?? "", name: nameField.stringValue, root: canvas.root)
    }

    // MARK: Cambios

    private func split(_ axis: Axis, _ parts: Int) {
        guard let zone = canvas.root.zones().first(where: { $0.path == canvas.selected }) else { return NSSound.beep() }
        let size = axis == .columns ? zone.rect.w : zone.rect.h
        guard size / Double(parts) >= Node.minimumSize - 0.0001 else { return NSSound.beep() }
        canvas.selected = canvas.root.split(at: canvas.selected, axis: axis, parts: parts)
    }

    private func removeZone() {
        guard !canvas.selected.isEmpty else { return NSSound.beep() }
        canvas.root.remove(at: canvas.selected)
        canvas.selected = canvas.root.zones()[0].path
    }

    private func save() -> Bool {
        let name = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canvas.root.zones().count > 1 else {
            message(String(localized: "Divide la pantalla en al menos dos zonas antes de guardar."))
            return false
        }
        let layout = Layout(id: editingID ?? UUID().uuidString,
                            name: name.isEmpty ? String(localized: "Mi distribución \(store.settings.custom.count + 1)") : name,
                            root: canvas.root)
        do {
            try store.save(layout)
        } catch {
            message(String(localized: "No se pudo guardar: \(error.localizedDescription)"))
            return false
        }
        editingID = layout.id
        refreshPicker()
        load(layout)
        return true
    }

    private func deleteCurrent() {
        guard let id = editingID else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "¿Eliminar «\(original.name)»?")
        alert.addButton(withTitle: String(localized: "Eliminar"))
        alert.addButton(withTitle: String(localized: "Cancelar"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try store.delete(id: id)
        } catch {
            return message(String(localized: "No se pudo eliminar: \(error.localizedDescription)"))
        }
        editingID = nil
        refreshPicker()
        load(nil)
    }

    /// true si se puede continuar (sin cambios, guardados o descartados).
    private func confirmDiscard() -> Bool {
        guard current != original else { return true }
        let alert = NSAlert()
        alert.messageText = String(localized: "¿Guardar los cambios de esta distribución?")
        alert.addButton(withTitle: String(localized: "Guardar"))
        alert.addButton(withTitle: String(localized: "Cancelar"))
        alert.addButton(withTitle: String(localized: "Descartar"))
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    private func message(_ text: String) {
        let alert = NSAlert()
        alert.messageText = text
        alert.runModal()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { confirmDiscard() }

    func windowWillClose(_ notification: Notification) { window = nil }
}
