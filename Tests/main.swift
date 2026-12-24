import Foundation

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FALLA (línea \(line)): \(what)") }
}
func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

/// Las zonas cubren toda la pantalla sin solaparse.
func tiles(_ node: Node) -> Bool {
    let z = node.zones().map(\.rect)
    guard near(z.reduce(0) { $0 + $1.w * $1.h }, 1) else { return false }
    for i in z.indices { for j in z.indices where j > i {
        let w = min(z[i].x + z[i].w, z[j].x + z[j].w) - max(z[i].x, z[j].x)
        let h = min(z[i].y + z[i].h, z[j].y + z[j].h) - max(z[i].y, z[j].y)
        if w > 1e-9 && h > 1e-9 { return false }
    } }
    return true
}

// Distribuciones incluidas
let expected = ["completa": 1, "mitades": 2, "tercios": 3, "cuatro-columnas": 4, "dos-tercios-izq": 2,
                "dos-tercios-der": 2, "centro": 3, "principal": 3, "cuartos": 4, "sextos": 6, "filas": 2, "tres-filas": 3]
check(Set(Layout.presets.map(\.id)) == Set(expected.keys), "ids de las incluidas")
for p in Layout.presets {
    check(p.zones.count == expected[p.id], "número de zonas de \(p.id)")
    check(tiles(p.root) && p.root.isValid, "\(p.id) llena la pantalla")
}

// Marcos exactos: MacBook Air (1470x956), menú de 37 y Dock de 70
let area = CGRect(x: 0, y: 37, width: 1470, height: 849)
let thirds = Layout.presets.first { $0.id == "tercios" }!.zones
check(thirds.map { Geometry.frame(for: $0.rect, in: area, gap: 0) } == [
    CGRect(x: 0, y: 37, width: 490, height: 849), CGRect(x: 490, y: 37, width: 490, height: 849),
    CGRect(x: 980, y: 37, width: 490, height: 849)], "tercios en el Mac")

// Ninguna pantalla deja huecos ni solapes, ni siquiera un iPad a la izquierda o arriba
for a in [area, CGRect(x: -1194, y: 122, width: 1194, height: 810), CGRect(x: 200, y: -1366, width: 1024, height: 1366)] {
    for p in Layout.presets {
        let f = p.zones.map { Geometry.frame(for: $0.rect, in: a, gap: 0) }
        check(f.reduce(0) { $0 + $1.width * $1.height } == a.width * a.height, "\(p.id) cubre \(a)")
        check(f.allSatisfy { a.contains($0) }, "\(p.id) dentro de \(a)")
    }
}
let gapped = thirds.map { Geometry.frame(for: $0.rect, in: area, gap: 10) }
check(gapped[0].minX == 10 && gapped[1].minX - gapped[0].maxX == 10 && gapped[2].maxX == 1460
      && gapped[0].minY == 47 && gapped[0].maxY == 876, "espacio uniforme de 10")

// Coordenadas
let r = CGRect(x: 5, y: 100, width: 300, height: 200)
check(Geometry.flip(r, primaryHeight: 956) == CGRect(x: 5, y: 656, width: 300, height: 200), "inversión de Y")
check(Geometry.flip(Geometry.flip(r, primaryHeight: 956), primaryHeight: 956) == r, "ida y vuelta")
check(Geometry.originKeepingInside(target: CGRect(x: 980, y: 37, width: 490, height: 849),
      actualSize: CGSize(width: 700, height: 849), area: area) == CGPoint(x: 770, y: 37), "ventana con mínimo grande")
check(Geometry.originKeepingInside(target: CGRect(x: 980, y: 37, width: 490, height: 849),
      actualSize: CGSize(width: 2000, height: 849), area: area) == CGPoint(x: 0, y: 37), "ventana mayor que la pantalla")
let screens = [CGRect(x: 0, y: 0, width: 1470, height: 956), CGRect(x: 1470, y: 0, width: 1194, height: 834)]
check(Geometry.bestScreen(for: CGRect(x: 1400, y: 0, width: 500, height: 500), among: screens) == 1, "pantalla mayoritaria")
check(Geometry.bestScreen(for: CGRect(x: 9000, y: 0, width: 5, height: 5), among: screens) == nil, "fuera de pantalla")

// Editor
var n = Node.zone()
var sel = n.split(at: [], axis: .columns, parts: 3)
check(sel == [0] && n.zones().count == 3, "dividir en tres")
sel = n.split(at: [1], axis: .columns, parts: 2)
check(sel == [1] && n.children.count == 4 && near(n.zones()[1].rect.w, 1.0 / 6), "dividir en el mismo sentido no anida")
sel = n.split(at: [3], axis: .rows, parts: 2)
check(sel == [3, 0] && n.zones().count == 5 && tiles(n), "dividir en el otro sentido")
check(n.dividers().count == 4, "cuatro divisiones")
n.remove(at: [3, 0])
check(n.children.count == 4 && n.children[3].isLeaf && tiles(n), "quitar colapsa el nivel")
n.remove(at: [0])
check(n.children.count == 3 && near(n.zones()[0].rect.w, 0.5), "la vecina ocupa el espacio")

// Quitar una fila deja columnas dentro de columnas: se aplanan sin mover nada
var f = Node.columns([.zone(), .rows([.zone(), .columns([.zone(), .zone(3)])])])
f.remove(at: [1, 0])
check(f.children.count == 3 && near(f.zones()[1].rect.x, 0.5) && near(f.zones()[2].rect.x, 0.625) && tiles(f), "aplanado")

var h = Layout.presets.first { $0.id == "principal" }!.root
let inner = h.dividers().first { $0.axis == .rows }!
check(near(inner.start, 2.0 / 3) && near(inner.end, 1) && near(inner.position, 0.5), "división interior")
h.moveDivider(inner, to: 0.7)
check(near(h.zones()[1].rect.h, 0.7) && tiles(h), "mover división interior")
h.moveDivider(h.dividers().first { $0.axis == .columns }!, to: 5)
check(near(h.zones()[0].rect.w, 0.9), "tamaño mínimo")
h.equalize()
check(near(h.zones()[0].rect.w, 0.5) && near(h.zones()[1].rect.h, 0.5), "igualar")
var one = Node.zone(); one.remove(at: [])
check(one == .zone(), "la última zona no se quita")
check(snapped(0.34) == 1.0 / 3 && snapped(0.45) == 0.45, "imán")

// Secuencias aleatorias: siempre queda una distribución válida
var rng = SystemRandomNumberGenerator()
for _ in 0..<300 {
    var t = Node.zone()
    for _ in 0..<25 {
        let z = t.zones().randomElement(using: &rng)!
        switch Int.random(in: 0..<4, using: &rng) {
        case 0: _ = t.split(at: z.path, axis: .columns, parts: Int.random(in: 2...3))
        case 1: _ = t.split(at: z.path, axis: .rows, parts: Int.random(in: 2...3))
        case 2: t.remove(at: z.path)
        default: if let d = t.dividers().randomElement() { t.moveDivider(d, to: Double.random(in: 0...1)) }
        }
        if !tiles(t) || !t.isValid { check(false, "secuencia aleatoria"); break }
    }
}

// Reparto: orden de adelante hacia atrás, marcos repetidos y ventanas ajenas
let a = CGRect(x: 0, y: 0, width: 100, height: 100), b = CGRect(x: 50, y: 50, width: 80, height: 80)
let m = matchWindows(ordered: [(2, b), (1, a), (1, a), (9, a), (1, b)], candidates: [1: [a, a], 2: [a, b]])
check(m == [WindowRef(pid: 2, index: 1), WindowRef(pid: 1, index: 0), WindowRef(pid: 1, index: 1)], "emparejar ventanas")

// Guardado
let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let file = dir.appendingPathComponent("ajustes.json")
let store = SettingsStore(url: file)
var mine = Layout(id: "x", name: "Mía", root: h)
try store.save(mine)
mine.name = "Otra"
try store.save(mine)
try store.update { $0.gap = 8 }
check(SettingsStore(url: file).settings == store.settings && store.settings.custom == [mine], "guardar y leer")
try store.delete(id: "x")
check(SettingsStore(url: file).settings.custom.isEmpty, "eliminar")
try Data("{roto".utf8).write(to: file)
check(SettingsStore(url: file).settings == Settings(), "archivo dañado usa valores iniciales")
check(FileManager.default.fileExists(atPath: dir.appendingPathComponent("ajustes.danado.json").path), "conserva el dañado")
try? FileManager.default.removeItem(at: dir)

print(failures == 0 ? "OK: \(checks) comprobaciones" : "\(failures) de \(checks) fallaron")
exit(failures == 0 ? 0 : 1)
