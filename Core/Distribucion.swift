import Foundation

/// Rectángulo en fracciones de pantalla (0...1), con el origen arriba a la izquierda.
struct UnitRect: Equatable {
    var x: Double, y: Double, w: Double, h: Double
    static let full = UnitRect(x: 0, y: 0, w: 1, h: 1)

    func contains(x px: Double, y py: Double) -> Bool {
        px >= x && px < x + w && py >= y && py < y + h
    }
}

enum Axis: String, Codable {
    case columns, rows
}

/// Una distribución es un árbol: cada nodo es una zona o se divide en columnas o filas.
/// Así las zonas siempre llenan la pantalla, sin huecos ni solapes.
struct Node: Codable, Equatable {
    var weight: Double = 1
    var axis: Axis? = nil
    var children: [Node] = []

    var isLeaf: Bool { axis == nil || children.isEmpty }

    static func columns(_ children: [Node], weight: Double = 1) -> Node {
        Node(weight: weight, axis: .columns, children: children)
    }
    static func rows(_ children: [Node], weight: Double = 1) -> Node {
        Node(weight: weight, axis: .rows, children: children)
    }
    static func zone(_ weight: Double = 1) -> Node { Node(weight: weight) }
}

struct Zone: Equatable {
    var path: [Int]
    var rect: UnitRect
}

/// Línea entre dos hijos contiguos de un nodo; el editor la arrastra.
struct Divider: Equatable {
    var path: [Int]
    var index: Int
    var axis: Axis
    var position: Double
    var start: Double
    var end: Double
}

struct Layout: Codable, Equatable {
    var id: String
    var name: String
    var root: Node

    var zones: [Zone] { root.zones() }
}

extension Node {
    static let minimumSize = 0.1

    /// Rectángulos de los hijos directos dentro de `rect`.
    func childRects(in rect: UnitRect) -> [UnitRect] {
        let total = children.reduce(0) { $0 + $1.weight }
        guard let axis, total > 0 else { return [] }
        var used = 0.0
        return children.map { child in
            let from = used / total
            used += child.weight
            let size = child.weight / total
            switch axis {
            case .columns:
                return UnitRect(x: rect.x + from * rect.w, y: rect.y, w: size * rect.w, h: rect.h)
            case .rows:
                return UnitRect(x: rect.x, y: rect.y + from * rect.h, w: rect.w, h: size * rect.h)
            }
        }
    }

    func zones(in rect: UnitRect = .full, path: [Int] = []) -> [Zone] {
        if isLeaf { return [Zone(path: path, rect: rect)] }
        return zip(children, childRects(in: rect)).enumerated().flatMap { i, pair in
            pair.0.zones(in: pair.1, path: path + [i])
        }
    }

    func dividers(in rect: UnitRect = .full, path: [Int] = []) -> [Divider] {
        guard !isLeaf, let axis else { return [] }
        let rects = childRects(in: rect)
        var result: [Divider] = rects.dropFirst().enumerated().map { i, r in
            axis == .columns
                ? Divider(path: path, index: i, axis: axis, position: r.x, start: rect.y, end: rect.y + rect.h)
                : Divider(path: path, index: i, axis: axis, position: r.y, start: rect.x, end: rect.x + rect.w)
        }
        for (i, child) in children.enumerated() {
            result += child.dividers(in: rects[i], path: path + [i])
        }
        return result
    }

    private func rect(at path: [Int], in rect: UnitRect = .full) -> UnitRect? {
        guard let first = path.first else { return rect }
        guard children.indices.contains(first) else { return nil }
        return children[first].rect(at: Array(path.dropFirst()), in: childRects(in: rect)[first])
    }

    private mutating func edit(at path: [Int], _ change: (inout Node) -> Void) {
        guard let first = path.first else { return change(&self) }
        guard children.indices.contains(first) else { return }
        children[first].edit(at: Array(path.dropFirst()), change)
    }

    /// Divide una zona en partes iguales y devuelve la ruta de la primera parte.
    mutating func split(at path: [Int], axis newAxis: Axis, parts: Int) -> [Int] {
        guard parts > 1 else { return path }
        var result = path + [0]
        if let last = path.last {
            var merged = false
            edit(at: Array(path.dropLast())) { parent in
                guard parent.axis == newAxis, parent.children.indices.contains(last) else { return }
                let share = parent.children[last].weight / Double(parts)
                parent.children.replaceSubrange(last...last, with: Array(repeating: .zone(share), count: parts))
                merged = true
            }
            if merged {
                result = path
                return result
            }
        }
        edit(at: path) { node in
            node.axis = newAxis
            node.children = Array(repeating: .zone(), count: parts)
        }
        return result
    }

    /// Quita una zona; la vecina ocupa su espacio.
    mutating func remove(at path: [Int]) {
        guard let last = path.last else { return }
        edit(at: Array(path.dropLast())) { parent in
            guard parent.children.count > 1, parent.children.indices.contains(last) else { return }
            parent.children[last > 0 ? last - 1 : 1].weight += parent.children[last].weight
            parent.children.remove(at: last)
        }
        normalize()
    }

    /// Mueve una división a una posición absoluta (0...1), respetando el tamaño mínimo.
    mutating func moveDivider(_ divider: Divider, to position: Double) {
        guard let bounds = rect(at: divider.path) else { return }
        edit(at: divider.path) { node in
            let i = divider.index
            guard node.axis == divider.axis, node.children.indices.contains(i + 1) else { return }
            let rects = node.childRects(in: bounds)
            let horizontal = divider.axis == .columns
            let low = horizontal ? rects[i].x : rects[i].y
            let high = horizontal ? rects[i + 1].x + rects[i + 1].w : rects[i + 1].y + rects[i + 1].h
            guard high - low > 2 * Node.minimumSize else { return }
            let point = min(max(position, low + Node.minimumSize), high - Node.minimumSize)
            let weight = node.children[i].weight + node.children[i + 1].weight
            let share = (point - low) / (high - low)
            node.children[i].weight = weight * share
            node.children[i + 1].weight = weight * (1 - share)
        }
    }

    mutating func equalize() {
        for i in children.indices {
            children[i].weight = 1
            children[i].equalize()
        }
    }

    /// Elimina niveles redundantes después de quitar zonas.
    private mutating func normalize() {
        for i in children.indices { children[i].normalize() }
        if children.count == 1 {
            let only = children[0]
            axis = only.axis
            children = only.children
        }
        guard let axis else { return }
        children = children.flatMap { child -> [Node] in
            guard child.axis == axis, !child.children.isEmpty else { return [child] }
            let total = child.children.reduce(0) { $0 + $1.weight }
            return child.children.map { grandchild in
                var g = grandchild
                g.weight = child.weight * grandchild.weight / total
                return g
            }
        }
    }

    /// Pesos positivos y árbol coherente: descarta un archivo editado a mano que rompería el dibujo.
    var isValid: Bool {
        guard weight.isFinite, weight > 0 else { return false }
        return axis == nil ? children.isEmpty : children.count > 1 && children.allSatisfy(\.isValid)
    }
}

extension Layout {
    static let presets: [Layout] = [
        Layout(id: "completa", name: String(localized: "Completa"), root: .zone()),
        Layout(id: "mitades", name: String(localized: "Mitades"), root: .columns([.zone(), .zone()])),
        Layout(id: "tercios", name: String(localized: "Tercios"), root: .columns([.zone(), .zone(), .zone()])),
        Layout(id: "cuatro-columnas", name: String(localized: "4 columnas"), root: .columns([.zone(), .zone(), .zone(), .zone()])),
        Layout(id: "dos-tercios-izq", name: "⅔ + ⅓", root: .columns([.zone(2), .zone()])),
        Layout(id: "dos-tercios-der", name: "⅓ + ⅔", root: .columns([.zone(), .zone(2)])),
        Layout(id: "centro", name: "¼ + ½ + ¼", root: .columns([.zone(), .zone(2), .zone()])),
        Layout(id: "principal", name: String(localized: "⅔ + 2 apiladas"), root: .columns([.zone(2), .rows([.zone(), .zone()])])),
        Layout(id: "cuartos", name: String(localized: "Cuartos"), root: .columns([.rows([.zone(), .zone()]), .rows([.zone(), .zone()])])),
        Layout(id: "sextos", name: String(localized: "Sextos"), root: .columns([
            .rows([.zone(), .zone()]), .rows([.zone(), .zone()]), .rows([.zone(), .zone()]),
        ])),
        Layout(id: "filas", name: String(localized: "2 filas"), root: .rows([.zone(), .zone()])),
        Layout(id: "tres-filas", name: String(localized: "3 filas"), root: .rows([.zone(), .zone(), .zone()])),
    ]
}

/// Ajusta una posición a las fracciones habituales cuando está cerca.
func snapped(_ position: Double, tolerance: Double = 0.015) -> Double {
    let marks = [1.0 / 6, 0.2, 0.25, 1.0 / 3, 0.4, 0.5, 0.6, 2.0 / 3, 0.75, 0.8, 5.0 / 6]
    guard let best = marks.min(by: { abs($0 - position) < abs($1 - position) }),
          abs(best - position) <= tolerance else { return position }
    return best
}
