import Foundation

struct Settings: Codable, Equatable {
    var custom: [Layout] = []
    var gap: Double = 0
    var shortcut: Int = 0
    var greenButton: Bool = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        custom = try (c.decodeIfPresent([Layout].self, forKey: .custom) ?? []).filter { $0.root.isValid }
        gap = min(max(try c.decodeIfPresent(Double.self, forKey: .gap) ?? 0, 0), 40)
        shortcut = try c.decodeIfPresent(Int.self, forKey: .shortcut) ?? 0
        greenButton = try c.decodeIfPresent(Bool.self, forKey: .greenButton) ?? true
    }
}

/// Guarda los ajustes y las distribuciones propias en un archivo JSON.
final class SettingsStore {
    let url: URL
    private(set) var settings = Settings()

    init(url: URL) {
        self.url = url
        guard let data = try? Data(contentsOf: url) else { return }
        if let saved = try? JSONDecoder().decode(Settings.self, from: data) {
            settings = saved
        } else {
            // Conserva el archivo ilegible en vez de sobrescribirlo.
            let copy = url.deletingPathExtension().appendingPathExtension("danado.json")
            try? FileManager.default.removeItem(at: copy)
            try? FileManager.default.moveItem(at: url, to: copy)
        }
    }

    func update(_ change: (inout Settings) -> Void) throws {
        var next = settings
        change(&next)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(next).write(to: url, options: .atomic)
        settings = next
    }

    func save(_ layout: Layout) throws {
        try update { s in
            if let i = s.custom.firstIndex(where: { $0.id == layout.id }) {
                s.custom[i] = layout
            } else {
                s.custom.append(layout)
            }
        }
    }

    func delete(id: String) throws {
        try update { $0.custom.removeAll { $0.id == id } }
    }
}
