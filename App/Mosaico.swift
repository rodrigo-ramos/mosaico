import AppKit
import ServiceManagement

@main
@MainActor
enum Mosaico {
    static let delegate = AppDelegate()

    static func main() {
        chooseLanguage()
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    /// macOS elige el primer idioma de la lista del usuario que la app tenga traducido. Aquí solo
    /// cuenta el idioma principal: si Mosaico no lo tiene, se muestra en inglés, no en el siguiente.
    /// Se fija en el dominio de argumentos, que no se guarda en disco.
    private static func chooseLanguage() {
        guard let first = Locale.preferredLanguages.first else { return }
        let available = Bundle.main.localizations
        let match = Bundle.preferredLocalizations(from: available, forPreferences: [first]).first
        let language = match.flatMap { available.contains($0) ? $0 : nil } ?? "en"
        let defaults = UserDefaults.standard
        var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments["AppleLanguages"] = [language]
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = SettingsStore(url: FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Mosaico/ajustes.json"))
    private lazy var panel = PanelController(store: store, windows: WindowManager())
    private lazy var editor = EditorController(store: store)
    private let greenButton = GreenButtonWatcher()
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.makeMenu = { [weak self] in self?.menu() ?? NSMenu() }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: "Mosaico")
        item.button?.toolTip = "Mosaico"
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.onAction { [weak self] in self?.statusClicked() }
        statusItem = item

        greenButton.isEnabled = { [weak self] in self?.store.settings.greenButton ?? false }
        greenButton.onHover = { [weak self] window, button in self?.panel.showBeside(button: button, window: window) }
        greenButton.start()

        HotKey.shared.action = { [weak self] in self?.panel.toggle(anchor: nil) }
        if !HotKey.shared.register(shortcut) { shortcutTaken() }
        // La primera vez, macOS muestra su propio aviso y agrega la app a la lista de Accesibilidad.
        _ = AX.isTrusted(prompt: true)
    }

    /// Abrir la app otra vez (Spotlight, Aplicaciones) muestra el panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { panel.toggle(anchor: nil) }
        return true
    }

    private var shortcut: Shortcut {
        Shortcut.all.indices.contains(store.settings.shortcut) ? Shortcut.all[store.settings.shortcut] : Shortcut.all[0]
    }

    private func statusClicked() {
        guard let button = statusItem?.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            panel.close()
            menu().popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
        } else {
            panel.toggle(anchor: button.window?.frame)
        }
    }

    // MARK: Menú

    private func menu() -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, to m: NSMenu, on: Bool = false, _ action: @escaping @MainActor () -> Void) {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.state = on ? .on : .off
            item.onAction(action)
            m.addItem(item)
        }
        func submenu(_ title: String) -> NSMenu {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let sub = NSMenu()
            item.submenu = sub
            menu.addItem(item)
            return sub
        }

        add(String(localized: "Crear o editar distribuciones…"), to: menu) { [weak self] in
            self?.panel.close()
            self?.editor.show()
        }
        let gaps = submenu(String(localized: "Espacio entre ventanas"))
        for (name, value) in [(String(localized: "Sin espacio"), 0.0), (String(localized: "Pequeño"), 6), (String(localized: "Mediano"), 12), (String(localized: "Grande"), 20)] {
            add(name, to: gaps, on: store.settings.gap == value) { [weak self] in self?.change { $0.gap = value } }
        }
        let keys = submenu(String(localized: "Atajo para abrir el panel"))
        for (i, s) in Shortcut.all.enumerated() {
            add(s.name, to: keys, on: s.name == shortcut.name) { [weak self] in
                guard let self else { return }
                self.change { $0.shortcut = i }
                if !HotKey.shared.register(self.shortcut) { self.shortcutTaken() }
            }
        }
        let green = store.settings.greenButton
        add(String(localized: "Mostrar en el botón verde"), to: menu, on: green) { [weak self] in
            self?.change { $0.greenButton = !green }
        }
        let atLogin = SMAppService.mainApp.status == .enabled
        add(String(localized: "Abrir al iniciar sesión"), to: menu, on: atLogin) { [weak self] in
            do {
                if atLogin { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
            } catch {
                self?.warn(String(localized: "No se pudo cambiar el inicio automático"), error.localizedDescription)
            }
        }
        menu.addItem(NSMenuItem.separator())
        add(String(localized: "Salir de Mosaico"), to: menu) { NSApp.terminate(nil) }
        return menu
    }

    private func change(_ edit: (inout Settings) -> Void) {
        do { try store.update(edit) } catch { warn(String(localized: "No se pudieron guardar los ajustes"), error.localizedDescription) }
    }

    private func shortcutTaken() {
        warn(String(localized: "El atajo \(shortcut.name) ya lo usa otra app"),
             String(localized: "Elige otro en el menú de Mosaico (clic derecho en su icono de la barra de menús)."))
    }

    private func warn(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
