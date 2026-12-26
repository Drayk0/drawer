import AppKit
import Carbon
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let store = Store()
    lazy var prefs = Prefs(store: store)
    private let toast = Toast()
    private let updates = Updates()
    lazy var controller = PanelController(store: store)
    private var status: NSStatusItem!
    private var hotKey: HotKey!
    private var shortcut: ShortcutModel!
    private lazy var settings = SettingsWindow(model: shortcut, prefs: prefs)

    func applicationDidFinishLaunching(_ n: Notification) {
        _ = prefs // réglages appliqués avant le premier tri de l'historique
        store.onNotKept = { [toast] in toast.show($0) }
        store.start()
        _ = controller
        hotKey = HotKey { [weak self] in
            guard let self, Date().timeIntervalSince(self.controller.lastPaste) > 0.4 else { return }
            self.controller.toggle()
        }
        shortcut = ShortcutModel(hotKey: hotKey)

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = AppDelegate.menuBarImage()
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        status.isVisible = prefs.showIcon
        prefs.onIcon = { [weak self] on in self?.status.isVisible = on }
        updates.isIdle = { [weak self] in self.map { !$0.controller.isOpen && !$0.settings.isVisible && NSApp.modalWindow == nil } ?? false }
        updates.start()
        prefs.onUpdates = { [updates] in updates.mode = $0 }
        prefs.onCheck = { [updates] in updates.checkNow() }
        prefs.onUninstall = { [weak self] in self?.uninstall() }

        let d = UserDefaults.standard
        if !d.bool(forKey: "setupDone") {
            d.set(true, forKey: "setupDone")
            try? SMAppService.mainApp.register()
            controller.askAccessibility()
        }
    }

    func applicationWillTerminate(_ n: Notification) { store.flush() } // la dernière écriture peut encore attendre

    /// Le tiroir de l'icône, pour la barre des menus. En « modèle » : macOS le teinte selon la barre, claire ou sombre.
    private static func menuBarImage() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            func bar(_ w: CGFloat, _ y: CGFloat, _ alpha: CGFloat) {
                NSColor.black.withAlphaComponent(alpha).setFill()
                NSBezierPath(roundedRect: NSRect(x: (18 - w) / 2, y: y, width: w, height: 2.2), xRadius: 1, yRadius: 1).fill()
            }
            bar(9.5, 13.4, 0.55) // fiche du fond
            bar(12.5, 10.2, 0.8) // fiche du milieu
            let face = NSBezierPath(roundedRect: NSRect(x: 1, y: 2, width: 16, height: 7), xRadius: 2, yRadius: 2)
            face.append(NSBezierPath(roundedRect: NSRect(x: 6.5, y: 4.8, width: 5, height: 1.5), xRadius: 0.75, yRadius: 0.75))
            face.windingRule = .evenOdd // la poignée est un trou dans la façade
            NSColor.black.setFill()
            face.fill()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Drawer"
        return img
    }

    // Rouvrir Drawer (Finder, Spotlight) : les réglages si l'icône est masquée, sinon le panneau.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if prefs.showIcon { controller.show() } else { settings.show() }
        return false
    }

    // Menu reconstruit à chaque ouverture : les coches restent justes.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let v = updates.available {
            let i = NSMenuItem(title: String(localized: "Version \(v) disponible…"), action: #selector(Updates.offer), keyEquivalent: "")
            i.target = updates
            menu.addItem(i)
            menu.addItem(.separator())
        }
        let sc = shortcut.current
        let open = item(String(localized: "Ouvrir le tiroir"), #selector(openPanel), key: sc.key.count == 1 ? sc.key.lowercased() : "")
        open.keyEquivalentModifierMask = sc.flags
        menu.addItem(open)
        item(String(localized: "À propos de Drawer"), #selector(openAbout), in: menu)
        item(String(localized: "Réglages…"), #selector(openSettings), key: ",", in: menu)
        menu.addItem(.separator())
        item(String(localized: "Mettre en pause"), #selector(togglePause), in: menu).state = store.paused ? .on : .off
        item(String(localized: "Ouvrir au démarrage"), #selector(toggleLogin), in: menu).state =
            SMAppService.mainApp.status == .enabled ? .on : .off
        if !AXIsProcessTrusted() { item(String(localized: "Autoriser le collage…"), #selector(askAccess), in: menu) }
        menu.addItem(.separator())
        item(String(localized: "Vider l'historique…"), #selector(clear), in: menu)
        item(String(localized: "Quitter Drawer"), #selector(NSApplication.terminate(_:)), key: "q", in: menu).target = NSApp
    }

    @discardableResult
    private func item(_ title: String, _ action: Selector, key: String = "", in menu: NSMenu? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        menu?.addItem(i)
        return i
    }

    @objc private func openPanel() { controller.show() }
    @objc private func openSettings() { settings.show() }
    @objc private func openAbout() {
        NSApp.activate(ignoringOtherApps: true) // sans icône dans le Dock, la fenêtre s'ouvrirait derrière
        let text = String(localized: "Gratuit et open source, sous licence MIT.") + "\n", site = "github.com/Drayk0/drawer"
        let credits = NSMutableAttributedString(string: text + site)
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        credits.addAttributes([.paragraphStyle: center, .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor],
                              range: NSRange(location: 0, length: credits.length))
        credits.addAttribute(.link, value: "https://" + site, range: NSRange(location: text.utf16.count, length: site.utf16.count))
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    /// Retire tout ce que Drawer a ajouté : ouverture au démarrage, autorisation de coller, réglages, appli, et l'historique si on le demande.
    private func uninstall() {
        let a = NSAlert()
        a.messageText = String(localized: "Désinstaller Drawer ?")
        a.informativeText = String(localized: "Drawer et ses réglages sont retirés. L'historique part à la corbeille, ou reste sur ce Mac si vous comptez réinstaller Drawer.")
        a.addButton(withTitle: String(localized: "Tout supprimer")).hasDestructiveAction = true
        a.addButton(withTitle: String(localized: "Garder l'historique"))
        a.addButton(withTitle: String(localized: "Annuler"))
        NSApp.activate(ignoringOtherApps: true)
        let answer = a.runModal()
        guard answer != .alertThirdButtonReturn else { return }
        store.stop() // sinon la fermeture réécrirait l'historique
        try? SMAppService.mainApp.unregister()
        let id = Bundle.main.bundleIdentifier!, app = Bundle.main.bundleURL
        try? Process.run(URL(fileURLWithPath: "/usr/bin/tccutil"), arguments: ["reset", "Accessibility", id]).waitUntilExit()
        NSWorkspace.shared.recycle(answer == .alertFirstButtonReturn ? [store.dir, app] : [app]) { [store] _, _ in
            DispatchQueue.main.async {
                let left = [app] + (answer == .alertFirstButtonReturn ? [store.dir] : [])
                let still = left.filter { FileManager.default.fileExists(atPath: $0.path) }
                if !still.isEmpty {
                    let b = NSAlert()
                    b.messageText = String(localized: "Il reste une étape")
                    b.informativeText = String(localized: "Glissez vous-même dans la corbeille ce que le Finder affiche.")
                    b.runModal()
                    NSWorkspace.shared.activateFileViewerSelecting(still)
                }
                UserDefaults.standard.removePersistentDomain(forName: id)
                NSApp.terminate(nil)
            }
        }
    }
    @objc private func togglePause() { store.paused.toggle() }
    @objc private func askAccess() { controller.askAccessibility() }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { NSLog("Drawer: ouverture au démarrage: \(error)") }
    }

    @objc private func clear() {
        let a = NSAlert()
        a.messageText = String(localized: "Vider l'historique ?")
        a.informativeText = String(localized: "Les éléments épinglés sont gardés.")
        a.addButton(withTitle: String(localized: "Vider"))
        a.addButton(withTitle: String(localized: "Annuler"))
        a.buttons[0].hasDestructiveAction = true
        NSApp.activate()
        if a.runModal() == .alertFirstButtonReturn { store.clearUnpinned() }
    }
}

if CommandLine.arguments.contains("--selftest") {
    SelfTest.run()
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
