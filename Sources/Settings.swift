import AppKit
import Carbon
import SwiftUI

/// Raccourci d'ouverture : une touche + au moins ⌘, ⌥ ou ⌃.
struct Shortcut: Codable, Equatable {
    var keyCode: Int
    var modifiers: UInt // NSEvent.ModifierFlags
    var key: String     // ce qui est écrit sur la touche

    static let standard = Shortcut(keyCode: kVK_ANSI_V, modifiers: NSEvent.ModifierFlags.option.rawValue, key: "V")

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var display: String {
        (flags.contains(.control) ? "⌃" : "") + (flags.contains(.option) ? "⌥" : "")
            + (flags.contains(.shift) ? "⇧" : "") + (flags.contains(.command) ? "⌘" : "") + key
    }

    var carbon: Int {
        (flags.contains(.command) ? cmdKey : 0) | (flags.contains(.option) ? optionKey : 0)
            | (flags.contains(.control) ? controlKey : 0) | (flags.contains(.shift) ? shiftKey : 0)
    }

    static func load() -> Shortcut {
        guard let d = UserDefaults.standard.data(forKey: "shortcut"),
              let s = try? JSONDecoder().decode(Shortcut.self, from: d) else { return .standard }
        return s
    }

    func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "shortcut") }

    /// nil si la combinaison n'a ni ⌘, ni ⌥, ni ⌃ (une lettre seule ou ⇧+lettre empêcherait d'écrire).
    init?(event e: NSEvent) {
        let f = e.modifierFlags.intersection([.command, .option, .control, .shift])
        guard !f.isDisjoint(with: [.command, .option, .control]) else { return nil }
        let special: [UInt16: String] = [
            49: String(localized: "Espace"), 36: "↩", 48: "⇥", 51: "⌫", 117: "⌦", 53: "⎋", 123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
            101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        self.init(keyCode: Int(e.keyCode), modifiers: f.rawValue,
                  key: special[e.keyCode] ?? (e.charactersIgnoringModifiers ?? "?").uppercased())
    }

    init(keyCode: Int, modifiers: UInt, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }
}

/// Raccourci global sans autorisation particulière (API Carbon, toujours la voie standard).
final class HotKey {
    private static var action: (() -> Void)?
    private var ref: EventHotKeyRef?

    init(action: @escaping () -> Void) {
        HotKey.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in HotKey.action?(); return noErr }, 1, &spec, nil, nil)
    }

    /// Remplace le raccourci actuel ; nil le coupe. Faux si une autre appli l'a déjà pris.
    @discardableResult
    func register(_ s: Shortcut?) -> Bool {
        if let ref { UnregisterEventHotKey(ref); self.ref = nil }
        guard let s else { return true }
        let id = EventHotKeyID(signature: OSType(0x5449_5252), id: 1)
        let status = RegisterEventHotKey(UInt32(s.keyCode), UInt32(s.carbon), id, GetApplicationEventTarget(), 0, &ref)
        if status != noErr { NSLog("Drawer: raccourci \(s.display) indisponible (\(status))") }
        return status == noErr
    }
}

final class ShortcutModel: ObservableObject {
    @Published private(set) var current = Shortcut.load()
    @Published private(set) var recording = false
    @Published private(set) var error: String?
    private let hotKey: HotKey
    private var monitor: Any?

    init(hotKey: HotKey) {
        self.hotKey = hotKey
        if !hotKey.register(current) { error = String(localized: "\(current.display) est déjà pris par une autre appli.") }
    }

    func start() {
        guard !recording else { return }
        recording = true
        error = nil
        hotKey.register(nil) // sinon l'ancien raccourci ouvrirait le tiroir au lieu d'être enregistré
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            self?.capture(e)
            return nil
        }
    }

    func stop() {
        guard recording else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        if !hotKey.register(current) { error = String(localized: "\(current.display) est déjà pris par une autre appli.") }
    }

    func reset() { apply(.standard) }

    private func capture(_ e: NSEvent) {
        if e.keyCode == 53, e.modifierFlags.isDisjoint(with: [.command, .option, .control]) { stop(); return }
        guard let s = Shortcut(event: e) else {
            error = String(localized: "Au moins deux touches, dont ⌘, ⌥ ou ⌃.")
            return
        }
        apply(s)
    }

    private func apply(_ s: Shortcut) {
        guard hotKey.register(s) else {
            error = String(localized: "\(s.display) est déjà pris par une autre appli.")
            hotKey.register(recording ? nil : current) // hors enregistrement, on garde l'ancien
            return
        }
        current = s
        s.save()
        error = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}

/// Réglages gardés dans les préférences et appliqués tout de suite à l'historique.
final class Prefs: ObservableObject {
    let store: Store
    private let d = UserDefaults.standard
    @Published var limit: Int { didSet { d.set(limit, forKey: "limit"); apply() } }
    @Published var maxAgeDays: Int { didSet { d.set(maxAgeDays, forKey: "maxAgeDays"); apply() } }
    @Published var ignored: [String] { didSet { d.set(ignored, forKey: "ignoredApps"); apply() } }
    @Published var showIcon: Bool { didSet { d.set(showIcon, forKey: "showIcon"); onIcon(showIcon) } }
    var onIcon: (Bool) -> Void = { _ in }
    @Published var updates: UpdateMode { didSet { onUpdates(updates) } }
    var onUpdates: (UpdateMode) -> Void = { _ in }
    var onCheck: () -> Void = {}
    var onUninstall: () -> Void = {}

    init(store: Store) {
        self.store = store
        limit = d.object(forKey: "limit") as? Int ?? 500
        maxAgeDays = d.object(forKey: "maxAgeDays") as? Int ?? 0
        ignored = d.stringArray(forKey: "ignoredApps") ?? []
        showIcon = d.object(forKey: "showIcon") as? Bool ?? true
        updates = UpdateMode(rawValue: d.string(forKey: "updates") ?? "") ?? .notify
        apply()
    }

    private func apply() {
        store.limit = limit
        store.maxAgeDays = maxAgeDays
        store.ignoredApps = Set(ignored)
        store.prune()
    }

    static func name(of id: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    static func icon(of id: String) -> NSImage {
        let img = (NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            .map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)!)
            .copy() as! NSImage
        img.size = NSSize(width: 16, height: 16)
        return img
    }
}

struct SettingsView: View {
    @ObservedObject var model: ShortcutModel
    @ObservedObject var prefs: Prefs
    @State private var pending: Pending?

    private struct Pending { var limit: Int; var days: Int; var count: Int }

    var body: some View {
        Form {
            Section {
                LabeledContent("Ouvrir Drawer") {
                    Button { model.recording ? model.stop() : model.start() } label: {
                        Text(model.recording ? String(localized: "Tapez le raccourci") : model.current.display)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(model.recording ? Color.accentColor : Color.primary)
                            .frame(minWidth: 120)
                    }
                }
                if let e = model.error {
                    Text(e).font(.system(size: 11)).foregroundStyle(.red)
                }
                if model.current != .standard {
                    Button("Remettre ⌥V") { model.reset() }.buttonStyle(.link).font(.system(size: 11))
                }
            }

            Section {
                Picker("Garder", selection: Binding(get: { prefs.limit }, set: { change(limit: $0) })) {
                    ForEach([100, 500, 1000], id: \.self) { Text("\($0) éléments").tag($0) }
                }
                Picker("Effacer après", selection: Binding(get: { prefs.maxAgeDays }, set: { change(days: $0) })) {
                    Text("1 jour").tag(1)
                    Text("1 semaine").tag(7)
                    Text("1 mois").tag(30)
                    Text("Jamais").tag(0)
                }
            } header: {
                Text("Historique")
            } footer: {
                Text("Les éléments épinglés sont toujours gardés.").font(.system(size: 11)).foregroundStyle(.secondary)
            }

            Section("Applis ignorées") {
                ForEach(prefs.ignored, id: \.self) { id in
                    HStack(spacing: 8) {
                        Image(nsImage: Prefs.icon(of: id))
                        Text(Prefs.name(of: id))
                        Spacer()
                        Button { prefs.ignored.removeAll { $0 == id } } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .help("Ne plus ignorer")
                        .accessibilityLabel("Ne plus ignorer \(Prefs.name(of: id))")
                    }
                }
                Menu("Ajouter une appli") {
                    ForEach(runningApps(), id: \.self) { id in
                        Button { add([id]) } label: { Label { Text(Prefs.name(of: id)) } icon: { Image(nsImage: Prefs.icon(of: id)) } }
                    }
                    Divider()
                    Button("Autre…") { chooseApps() }
                }
                .fixedSize()
            }

            Section {
                Toggle("Icône dans la barre des menus", isOn: $prefs.showIcon)
            } footer: {
                if !prefs.showIcon {
                    Text("Rouvrez Drawer pour revenir ici.").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }

            Section {
                Picker("Mises à jour", selection: $prefs.updates) {
                    Text("Automatiques").tag(UpdateMode.auto)
                    Text("Me prévenir").tag(UpdateMode.notify)
                    Text("Ne pas vérifier").tag(UpdateMode.never)
                }
                LabeledContent("Version \(Updates.current)") {
                    Button("Vérifier maintenant") { prefs.onCheck() }
                }
            }

            Section {
                Button("Désinstaller Drawer…") { prefs.onUninstall() }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .alert(pending.map { $0.count > 1 ? String(localized: "Effacer \($0.count) éléments ?") : String(localized: "Effacer 1 élément ?") } ?? "",
               isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            Button("Effacer", role: .destructive) {
                if let p = pending { prefs.limit = p.limit; prefs.maxAgeDays = p.days }
                pending = nil
            }
            Button("Annuler", role: .cancel) { pending = nil }
        } message: {
            Text("Ce réglage efface tout de suite les plus anciens. Les épinglés sont gardés.")
        }
    }

    /// Un réglage qui efface des éléments demande d'abord confirmation.
    private func change(limit: Int? = nil, days: Int? = nil) {
        let l = limit ?? prefs.limit, dd = days ?? prefs.maxAgeDays
        let n = prefs.store.victims(limit: l, days: dd).count
        if n == 0 { prefs.limit = l; prefs.maxAgeDays = dd } else { pending = Pending(limit: l, days: dd, count: n) }
    }

    private func runningApps() -> [String] {
        let ids = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap(\.bundleIdentifier)
            .filter { $0 != Bundle.main.bundleIdentifier && !prefs.ignored.contains($0) }
        return Array(Set(ids)).sorted { Prefs.name(of: $0).localizedStandardCompare(Prefs.name(of: $1)) == .orderedAscending }
    }

    private func add(_ ids: [String]) {
        prefs.ignored += ids.filter { !prefs.ignored.contains($0) }
    }

    private func chooseApps() {
        let p = NSOpenPanel()
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.allowedContentTypes = [.application]
        p.allowsMultipleSelection = true
        p.prompt = String(localized: "Ignorer")
        guard p.runModal() == .OK else { return }
        add(p.urls.compactMap { Bundle(url: $0)?.bundleIdentifier })
    }
}

final class SettingsWindow: NSObject, NSWindowDelegate {
    private let model: ShortcutModel
    private let prefs: Prefs
    private lazy var window: NSWindow = {
        let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model, prefs: prefs)))
        w.styleMask = [.titled, .closable]
        w.title = String(localized: "Réglages de Drawer")
        w.isReleasedWhenClosed = false
        w.delegate = self
        return w
    }()

    init(model: ShortcutModel, prefs: Prefs) {
        self.model = model
        self.prefs = prefs
    }

    var isVisible: Bool { window.isVisible }

    func show() {
        if !window.isVisible { window.center() }
        // Une appli sans icône dans le Dock n'est pas toujours mise devant par activate() :
        // on passe la fenêtre devant quoi qu'il arrive.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) { model.stop() }
    // Sinon, parti dans une autre appli en plein enregistrement, le raccourci resterait coupé.
    func windowDidResignKey(_ notification: Notification) { model.stop() }
}
