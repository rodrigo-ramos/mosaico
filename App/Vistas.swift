import AppKit

/// Vista con el origen arriba, como las distribuciones.
class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
func label(_ text: String, size: CGFloat = 12, bold: Bool = false, color: NSColor = .labelColor) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)
    field.textColor = color
    field.lineBreakMode = .byTruncatingTail
    return field
}

/// Miniatura de una distribución. Cada zona se puede señalar y pulsar.
final class ThumbnailView: FlippedView {
    private let zones: [Zone]
    private var hovered: Int? {
        didSet {
            guard hovered != oldValue else { return }
            needsDisplay = true
            onHover(hovered.map { zones[$0].rect })
        }
    }
    var onHover: @MainActor (UnitRect?) -> Void = { _ in }
    var onPick: @MainActor (UnitRect) -> Void = { _ in }

    init(layout: Layout, frame: NSRect) {
        zones = layout.zones
        super.init(frame: frame)
        setAccessibilityLabel(layout.name)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { nil }

    private func index(at event: NSEvent) -> Int? {
        let p = convert(event.locationInWindow, from: nil)
        let area = bounds.insetBy(dx: 3, dy: 3)
        guard area.width > 0, area.height > 0 else { return nil }
        let x = Double((p.x - area.minX) / area.width), y = Double((p.y - area.minY) / area.height)
        return zones.firstIndex { $0.rect.contains(x: x, y: y) }
    }

    override func mouseMoved(with event: NSEvent) { hovered = index(at: event) }
    override func mouseEntered(with event: NSEvent) { hovered = index(at: event) }
    override func mouseExited(with event: NSEvent) { hovered = nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if let i = index(at: event) { onPick(zones[i].rect) }
    }

    override func draw(_ dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
        outline.lineWidth = 2
        NSColor.labelColor.withAlphaComponent(0.75).setStroke()
        outline.stroke()
        for (i, zone) in zones.enumerated() {
            let r = Geometry.frame(for: zone.rect, in: bounds.insetBy(dx: 3, dy: 3), gap: 1.5)
            (i == hovered ? NSColor.controlAccentColor : NSColor.labelColor.withAlphaComponent(0.55)).setFill()
            NSBezierPath(roundedRect: r, xRadius: 2.5, yRadius: 2.5).fill()
        }
    }
}

/// Recuadro que muestra en la pantalla real dónde quedará la ventana.
@MainActor
final class PreviewOverlay {
    private let window: NSWindow

    init() {
        window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        window.contentView = OverlayView(frame: .zero)
    }

    /// `frame` llega con el origen arriba.
    func show(_ frame: CGRect) {
        window.setFrame(Geometry.flip(frame, primaryHeight: WindowManager.primaryHeight), display: true)
        window.orderFrontRegardless()
    }

    func hide() { window.orderOut(nil) }
}

final class OverlayView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 10, yRadius: 10)
        NSColor.controlAccentColor.withAlphaComponent(0.25).setFill()
        path.fill()
        path.lineWidth = 3
        NSColor.controlAccentColor.setStroke()
        path.stroke()
    }
}
