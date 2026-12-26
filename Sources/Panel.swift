import AppKit
import Carbon
import SwiftUI

enum Filter: Int, CaseIterable {
    case all, text, link, image, file
    var title: String { [String(localized: "Tout"), String(localized: "Texte"), String(localized: "Liens"), String(localized: "Images"), String(localized: "Fichiers")][rawValue] }
    var kind: Kind? { [nil, .text, .link, .image, .file][rawValue] }
}

struct Notice: Equatable {
    var text: String
    var undo = false
    var id = UUID()
}

final class PanelModel: ObservableObject {
    static let maxAtOnce = 50
    @Published var notice: Notice?
    private var noticeWork: DispatchWorkItem?
    @Published var query = "" { didSet { selection = nil; marked = [] } }
    @Published var filter = Filter.all { didSet { selection = nil; marked = [] } }
    @Published var selection: UUID?
    @Published var marked: Set<UUID> = [] // sélection multiple (⌘-clic, ⇧-clic, ⇧↑↓)
    private var anchor: UUID?
    private var lastMouse = NSEvent.mouseLocation
    @Published var focusToken = 0
    let store: Store
    var paste: ([Clip], Bool) -> Void = { _, _ in }
    var copy: ([Clip]) -> Void = { _ in }

    init(store: Store) { self.store = store }

    /// Épinglés d'abord, puis du plus récent au plus ancien.
    var items: [Clip] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let list = store.clips.filter { c in
            (filter.kind == nil || c.kind == filter.kind) && (q.isEmpty || c.matches(q))
        }
        return list.filter(\.pinned) + list.filter { !$0.pinned }
    }

    func selected(in items: [Clip]) -> Clip? {
        items.first { $0.id == selection } ?? items.first
    }

    /// Ce sur quoi agissent ⌘C, ⌘V, ⌘P et ⌘⌫ : la sélection multiple, sinon l'élément courant.
    func chosen(in items: [Clip]) -> [Clip] {
        let m = items.filter { marked.contains($0.id) }
        return m.isEmpty ? (selected(in: items).map { [$0] } ?? []) : m
    }

    func isHighlighted(_ c: Clip, in items: [Clip]) -> Bool {
        marked.isEmpty ? c.id == selected(in: items)?.id : marked.contains(c.id)
    }

    /// Clic comme dans le Finder : seul, avec ⌘ (ajoute ou retire), avec ⇧ (plage).
    func click(_ c: Clip, flags f: NSEvent.ModifierFlags = NSApp?.currentEvent?.modifierFlags ?? []) {
        let items = items
        // Le point de départ est le dernier élément choisi exprès (clic ou flèches) : celui que la souris
        // survole est déjà « sélectionné » au moment du clic, il ne peut pas servir de repère.
        if f.contains(.command) {
            if marked.isEmpty, let a = anchor, a != c.id, items.contains(where: { $0.id == a }) { marked = [a] }
            if marked.contains(c.id) { marked.remove(c.id) } else { marked.insert(c.id) }
            anchor = c.id
        } else if f.contains(.shift) {
            extend(to: c, from: anchor ?? items.first?.id ?? c.id, in: items)
        } else {
            marked = []
            anchor = c.id
        }
        selection = c.id
    }

    /// La souris choisit l'élément qu'elle survole, mais seulement si elle a vraiment bougé :
    /// sinon le panneau ouvert sous la souris, ou la liste qui défile aux flèches, changerait la sélection tout seul.
    func hover(_ c: Clip) {
        let p = NSEvent.mouseLocation
        guard p != lastMouse else { return }
        lastMouse = p
        guard marked.isEmpty, selection != c.id else { return } // une sélection multiple ne se défait pas au passage
        selection = c.id // pas `anchor` : il reste sur le dernier élément choisi exprès, pour ⌘-clic et ⇧-clic
    }

    func move(_ d: Int, extend grow: Bool = false) {
        let items = items
        guard let cur = selected(in: items), let i = items.firstIndex(of: cur) else { return }
        let next = items[max(0, min(items.count - 1, i + d))]
        if grow { extend(to: next, from: anchor ?? cur.id, in: items) } else { marked = []; anchor = next.id }
        selection = next.id
    }

    private func extend(to c: Clip, from a: UUID, in items: [Clip]) {
        anchor = a
        guard let i = items.firstIndex(where: { $0.id == a }), let j = items.firstIndex(of: c) else { return }
        marked = Set(items[min(i, j)...max(i, j)].map(\.id))
    }

    func cycleFilter(_ d: Int) {
        let n = Filter.allCases.count
        filter = Filter(rawValue: (filter.rawValue + d + n) % n)!
    }

    /// Petit message dans le pied du panneau, qui s'efface tout seul.
    func say(_ text: String, undo: Bool = false) {
        let n = Notice(text: text, undo: undo)
        notice = n
        announce(text)
        noticeWork?.cancel()
        let w = DispatchWorkItem { [weak self] in if self?.notice?.id == n.id { self?.notice = nil } }
        noticeWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: w)
    }

    func delete(_ cs: [Clip]) {
        guard !cs.isEmpty else { return }
        let before = items
        let i = cs.compactMap { c in before.firstIndex { $0.id == c.id } }.min() ?? 0
        store.remove(cs.map(\.id))
        marked = []
        let after = items
        selection = after.isEmpty ? nil : after[min(i, after.count - 1)].id
        say(cs.count > 1 ? String(localized: "\(cs.count) éléments supprimés") : String(localized: "Supprimé"), undo: true)
    }

    /// ⌘Z : faux s'il n'y a rien à rétablir (le champ de recherche garde alors son ⌘Z).
    func undo() -> Bool {
        guard store.canUndo else { return false }
        let back = store.undoRemove()
        marked = back.count > 1 ? Set(back.map(\.id)) : []
        selection = back.first?.id
        notice = nil
        return true
    }

    func selectAll() {
        let items = items
        marked = Set(items.map(\.id))
        anchor = items.first?.id
    }

    func togglePin(_ cs: [Clip]) {
        let pin = cs.contains { !$0.pinned }
        if pin, store.clips.filter(\.pinned).count + cs.filter({ !$0.pinned }).count > Store.pinLimit {
            say(String(localized: "\(Store.pinLimit) épinglés au plus"))
            return
        }
        for c in cs where c.pinned != pin { store.togglePin(c.id) }
        if let c = cs.first, selection == nil { selection = c.id }
    }

    func reset() {
        query = ""
        filter = .all
        selection = nil
        marked = []
        anchor = nil
        notice = nil
        lastMouse = NSEvent.mouseLocation
        focusToken += 1
    }
}

final class Panel: NSPanel {
    init(content: NSView) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 720, height: 460),
                   styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let fx = NSVisualEffectView()
        fx.material = .popover
        fx.blendingMode = .behindWindow
        fx.state = .active
        fx.maskImage = Panel.mask(radius: 16)
        content.frame = fx.bounds
        content.autoresizingMask = [.width, .height]
        fx.addSubview(content)
        contentView = fx
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    private static func mask(radius r: CGFloat) -> NSImage {
        let side = 2 * r + 1
        let img = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        img.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        img.resizingMode = .stretch
        return img
    }
}

final class PanelController: NSObject, NSWindowDelegate {
    let store: Store
    let model: PanelModel
    private var panel: Panel!
    private var monitor: Any?
    private(set) var lastPaste = Date.distantPast
    private var previous: NSRunningApplication?

    init(store: Store) {
        self.store = store
        model = PanelModel(store: store)
        super.init()
        panel = Panel(content: NSHostingView(rootView: PanelView(model: model, store: store)))
        panel.delegate = self
        model.paste = { [weak self] cs, plain in self?.paste(cs, plain: plain) }
        model.copy = { [weak self] cs in self?.copy(cs) }
    }

    var isOpen: Bool { panel.isVisible }
    func toggle() { panel.isVisible ? close() : show() }

    /// Fermeture voulue (Échap, collage, raccourci) : on rend la main à l'appli d'avant,
    /// sinon sa fenêtre ne redevient pas active et ⌘V n'arrive nulle part.
    func close() {
        hide()
        previous?.activate()
    }

    func show() {
        previous = NSWorkspace.shared.frontmostApplication
        model.reset()
        position()
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        panel.invalidateShadow()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.12; panel.animator().alphaValue = 1 }
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                self?.handle(e) == true ? nil : e
            }
        }
    }

    func hide() {
        guard panel.isVisible else { return }
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        panel.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) { hide() }

    // MARK: Clavier

    private static let digits: [UInt16: Int] = [18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9]

    private func handle(_ e: NSEvent) -> Bool {
        let cmd = e.modifierFlags.contains(.command)
        let shift = e.modifierFlags.contains(.shift)
        let items = model.items
        let sel = model.chosen(in: items)
        // Lettres repérées par ce qu'elles écrivent, pas par leur place : en AZERTY, A et Z ne sont pas où les met le QWERTY.
        // Clavier non latin : la lettre « ignorant les modificateurs » est locale, celle avec ⌘ est latine.
        if cmd, let ch = [e.charactersIgnoringModifiers, e.characters].compactMap({ $0?.lowercased() })
            .first(where: { ["c", "v", "p", "a", "z"].contains($0) }) {
            switch ch {
            case "c": // ⌘C, sauf si du texte est sélectionné dans la recherche
                if let editor = panel.firstResponder as? NSTextView, editor.selectedRange().length > 0 { return false }
                copy(sel)
                return true
            case "v": paste(sel, plain: shift); return true // ⇧⌘V : sans mise en forme
            case "p": model.togglePin(sel); return true
            case "a": model.selectAll(); return true // toute la liste (même filtrée)
            case "z" where !shift: return model.undo()
            default: break
            }
        }
        switch e.keyCode {
        case 53: // Échap : vide la recherche, puis ferme
            if model.query.isEmpty { close() } else { model.query = "" }
        case 125: model.move(1, extend: shift)
        case 126: model.move(-1, extend: shift)
        case 36, 76: paste(sel, plain: shift)
        case 48: model.cycleFilter(shift ? -1 : 1)
        case 51 where cmd: model.delete(sel)
        default:
            guard cmd, let n = Self.digits[e.keyCode] else { return false }
            if n <= items.count { paste([items[n - 1]], plain: shift) }
        }
        return true
    }

    // MARK: Copie et collage

    private func tooMany(_ cs: [Clip]) -> Bool {
        guard cs.count > PanelModel.maxAtOnce else { return false }
        model.say(String(localized: "\(PanelModel.maxAtOnce) éléments au plus à la fois"))
        return true
    }

    /// Faux (avec un message) si l'image n'est plus sur le disque : on ne colle pas l'ancien presse-papiers à la place.
    private func write(_ cs: [Clip], plain: Bool) -> Bool {
        if store.write(cs, plain: plain) { return true }
        model.say(String(localized: "Image introuvable"))
        return false
    }

    func copy(_ cs: [Clip]) {
        guard !cs.isEmpty, !tooMany(cs), write(cs, plain: false) else { return }
        close()
    }

    func paste(_ cs: [Clip], plain: Bool) {
        guard !cs.isEmpty, !tooMany(cs), write(cs, plain: plain) else { return }
        close()
        guard AXIsProcessTrusted() else { askAccessibility(); return }
        lastPaste = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            let src = CGEventSource(stateID: .combinedSessionState)
            for down in [true, false] {
                let ev = CGEvent(keyboardEventSource: src, virtualKey: Self.keyCode(for: "v", fallback: kVK_ANSI_V), keyDown: down)
                ev?.flags = .maskCommand // ⌘ seul, quelles que soient les touches encore tenues
                // Niveau session : au niveau matériel, ⌘ resterait « tenue » pour le système après le collage.
                ev?.post(tap: .cgSessionEventTap)
            }
            let up = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(kVK_Command), keyDown: false)
            up?.flags = [] // et on relâche ⌘ : aucune touche ne reste tenue derrière nous
            up?.post(tap: .cgSessionEventTap)
        }
    }

    /// La touche qui, avec ⌘, écrit `ch` dans la disposition courante : en BÉPO ou en Dvorak, V n'est pas à la place du QWERTY.
    static func keyCode(for ch: String, fallback: Int) -> CGKeyCode {
        guard let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return CGKeyCode(fallback) }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        return data.withUnsafeBytes { raw -> CGKeyCode in
            guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return CGKeyCode(fallback) }
            let cmd = UInt32(cmdKey >> 8) & 0xFF
            // La place habituelle d'abord : certaines dispositions ont la lettre sur deux touches.
            for code in [UInt16(fallback)] + Array(0..<128) {
                var dead: UInt32 = 0, len = 0
                var out = [UniChar](repeating: 0, count: 4)
                let err = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), cmd, UInt32(LMGetKbdType()),
                                         OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &out)
                if err == noErr, String(utf16CodeUnits: out, count: len).lowercased() == ch { return code }
            }
            return CGKeyCode(fallback)
        }
    }

    func askAccessibility() {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
    }

    // MARK: Position : sous le curseur de texte, sinon sous la souris

    private func position() {
        let size = panel.frame.size
        let caret = caretRect()
        let anchor = caret ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(anchor.origin, $0.frame, false) }) ?? NSScreen.main
        else { return } // aucun écran
        let vf = screen.visibleFrame
        var origin = NSPoint(x: anchor.minX - 16, y: anchor.minY - 8 - size.height)
        if origin.y < vf.minY { origin.y = anchor.maxY + 8 } // pas la place dessous : au-dessus
        origin.x = min(max(origin.x, vf.minX + 8), vf.maxX - size.width - 8)
        origin.y = min(max(origin.y, vf.minY + 8), vf.maxY - size.height - 8)
        panel.setFrameOrigin(origin)
    }

    private func caretRect() -> NSRect? {
        guard AXIsProcessTrusted() else { return nil }
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, 0.15)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(sys, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let el = focused as! AXUIElement
        var range: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
              let range else { return nil }
        var bounds: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(el, kAXBoundsForRangeParameterizedAttribute as CFString, range, &bounds) == .success,
              let bounds, CFGetTypeID(bounds) == AXValueGetTypeID() else { return nil }
        var r = CGRect.zero
        guard AXValueGetValue(bounds as! AXValue, .cgRect, &r), r.height > 0, r.height < 200,
              r.origin != .zero else { return nil }
        // L'accessibilité compte depuis le haut de l'écran principal, AppKit depuis le bas.
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        return NSRect(x: r.minX, y: top - r.maxY, width: max(r.width, 1), height: r.height)
    }
}
