import AppKit

/// `Drawer --selftest` : vérifie le tri des copies sans toucher au vrai historique.
enum SelfTest {
    static func run() {
        assert(Clip.kind(forText: "https://example.com/page") == .link)
        assert(Clip.kind(forText: "  http://a.b/c \n") == .link)
        assert(Clip.kind(forText: "voir https://a.b") == .text)
        assert(Clip.kind(forText: "ftp://a.b") == .text)
        assert(Clip.kind(forText: "bonjour") == .text)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("drawer-test-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let s = Store(directory: dir)
        let now = Date()
        s.add(Clip(kind: .text, text: "un", first: now, last: now))
        s.add(Clip(kind: .text, text: "deux", first: now, last: now))
        s.add(Clip(kind: .text, text: "un", first: now, last: now))
        assert(s.clips.count == 2, "doublon remonté, pas recréé")
        assert(s.clips[0].text == "un" && s.clips[0].count == 2)
        assert(s.clips[0].matches("UN") && !s.clips[1].matches("un"))

        s.togglePin(s.clips[1].id)
        for i in 0..<(s.limit + 5) { s.add(Clip(kind: .text, text: "n\(i)", first: now, last: now)) }
        assert(s.clips.filter { !$0.pinned }.count == s.limit, "limite respectée")
        assert(s.clips.contains { $0.pinned && $0.text == "deux" }, "l'épinglé survit à la limite")

        let old = Date().addingTimeInterval(-3 * 86400)
        s.add(Clip(kind: .text, text: "vieux", first: old, last: old))
        assert(s.victims(limit: s.limit, days: 2).map(\.text) == ["vieux"], "trop vieux : effacé")
        assert(s.victims(limit: s.limit, days: 7).isEmpty, "assez récent : gardé")
        assert(s.victims(limit: 10, days: 0).count == s.limit - 10, "réduire la taille efface les plus anciens")
        s.maxAgeDays = 2
        s.prune()
        assert(!s.clips.contains { $0.text == "vieux" } && s.clips.contains { $0.pinned })

        let before = s.clips.map(\.id)
        s.remove([before[1], before[3]])
        assert(s.clips.count == before.count - 2 && s.canUndo)
        assert(s.undoRemove().count == 2 && s.clips.map(\.id) == before, "rétabli à sa place")
        assert(!s.canUndo)

        let img = s.imageURL("essai.png")
        try? Data([1]).write(to: img)
        s.add(Clip(kind: .image, image: "essai.png", first: now, last: now))
        s.remove([s.clips[0].id])
        assert(FileManager.default.fileExists(atPath: img.path), "image gardée tant qu'on peut annuler")
        s.undoRemove()
        try? Data([1]).write(to: s.imageURL("orpheline.png"))
        assert(!FileManager.default.fileExists(atPath: Store(directory: dir).imageURL("orpheline.png").path), "orpheline effacée")
        assert(FileManager.default.fileExists(atPath: img.path), "image utilisée gardée")

        s.clearUnpinned()
        assert(!FileManager.default.fileExists(atPath: img.path), "image effacée avec son élément")
        for i in 0..<(Store.pinLimit + 3) {
            s.add(Clip(kind: .text, text: "p\(i)", first: now, last: now))
            s.togglePin(s.clips[0].id)
        }
        assert(s.clips.filter(\.pinned).count == Store.pinLimit, "limite d'épinglés")
        s.clips.filter(\.pinned).map(\.id).dropFirst().forEach(s.togglePin)
        s.clearUnpinned()
        assert(s.clips.count == 1)
        assert(Store(directory: dir).clips.count == 1, "relu depuis le disque")
        func key(_ c: String, _ code: UInt16, _ f: NSEvent.ModifierFlags) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: f, timestamp: 0, windowNumber: 0,
                             context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: code)!
        }
        assert(Shortcut(event: key("v", 9, .option))?.display == "⌥V")
        assert(Shortcut(event: key("v", 9, .option)) == .standard)
        assert(Shortcut(event: key("k", 40, [.command, .shift]))?.display == "⇧⌘K")
        assert(Shortcut(event: key("v", 9, [])) == nil, "une seule touche refusée")
        assert(Shortcut(event: key("V", 9, .shift)) == nil, "⇧ seul refusé : il sert à écrire")
        print("selftest ok")
    }
}
