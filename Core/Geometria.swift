import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

enum Geometry {
    /// Origen del panel encima del menú del botón verde (origen arriba), sin salirse del área.
    static func panelOrigin(over menu: CGRect, size: CGSize, area: CGRect) -> CGPoint {
        CGPoint(x: max(area.minX, min(menu.midX - size.width / 2, area.maxX - size.width)),
                y: max(area.minY, min(menu.minY, area.maxY - size.height)))
    }

    /// Espacio aproximado del menú del sistema (unos 242 × 230 puntos) bajo el botón verde.
    static func systemMenu(below button: CGRect) -> CGRect {
        CGRect(x: button.midX - 28, y: button.maxY + 4, width: 244, height: 240)
    }

    /// Convierte entre coordenadas de AppKit (origen abajo) y de Accesibilidad (origen arriba).
    /// La misma operación sirve en ambos sentidos.
    static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Marco en puntos de una zona dentro del área útil de una pantalla (origen arriba).
    /// Se redondean los bordes, no los tamaños, para que las zonas vecinas coincidan.
    static func frame(for zone: UnitRect, in area: CGRect, gap: CGFloat) -> CGRect {
        func edge(_ value: Double, _ start: CGFloat, _ length: CGFloat) -> CGFloat {
            (start + CGFloat(value) * length).rounded()
        }
        func inset(_ value: Double) -> CGFloat {
            value < 0.0001 || value > 0.9999 ? gap : (gap / 2).rounded()
        }
        let left = edge(zone.x, area.minX, area.width) + inset(zone.x)
        let right = edge(zone.x + zone.w, area.minX, area.width) - inset(zone.x + zone.w)
        let top = edge(zone.y, area.minY, area.height) + inset(zone.y)
        let bottom = edge(zone.y + zone.h, area.minY, area.height) - inset(zone.y + zone.h)
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Algunas apps tienen un tamaño mínimo mayor que la zona: corre la ventana para que no se salga.
    static func originKeepingInside(target: CGRect, actualSize: CGSize, area: CGRect) -> CGPoint {
        CGPoint(
            x: max(area.minX, min(target.minX, area.maxX - actualSize.width)),
            y: max(area.minY, min(target.minY, area.maxY - actualSize.height))
        )
    }

    /// Índice de la pantalla que contiene la mayor parte de la ventana.
    static func bestScreen(for window: CGRect, among screens: [CGRect]) -> Int? {
        let areas = screens.map { screen -> CGFloat in
            let r = screen.intersection(window)
            return r.isNull ? 0 : r.width * r.height
        }
        guard let best = areas.indices.max(by: { areas[$0] < areas[$1] }), areas[best] > 0 else { return nil }
        return best
    }
}

struct WindowRef: Hashable {
    var pid: Int32
    var index: Int
}

/// Une la lista ordenada del sistema (de adelante hacia atrás) con las ventanas de Accesibilidad,
/// comparando proceso y marco. Cada ventana se usa una sola vez.
func matchWindows(ordered: [(pid: Int32, frame: CGRect)], candidates: [Int32: [CGRect]]) -> [WindowRef] {
    var used = Set<WindowRef>()
    var result: [WindowRef] = []
    for item in ordered {
        guard let frames = candidates[item.pid] else { continue }
        for (i, f) in frames.enumerated() {
            let ref = WindowRef(pid: item.pid, index: i)
            guard !used.contains(ref),
                  abs(f.minX - item.frame.minX) <= 2, abs(f.minY - item.frame.minY) <= 2,
                  abs(f.width - item.frame.width) <= 2, abs(f.height - item.frame.height) <= 2 else { continue }
            used.insert(ref)
            result.append(ref)
            break
        }
    }
    return result
}
