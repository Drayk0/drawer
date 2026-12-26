import AppKit

/// `assert` disparaît des versions optimisées : ce contrôle-ci reste, et fait échouer la commande.
private func check(_ ok: @autoclosure () -> Bool, _ msg: String = "", line: Int = #line) {
    if !ok() { print("selftest ÉCHEC, ligne \(line) \(msg)"); exit(1) }
}

/// `Drawer --selftest` : vérifie le tri des copies sans toucher au vrai historique.
enum SelfTest {
    static func run() {
        check(Clip.kind(forText: "https://example.com/page") == .link)
        check(Clip.kind(forText: "  http://a.b/c \n") == .link)
        check(Clip.kind(forText: "voir https://a.b") == .text)
        check(Clip.kind(forText: "ftp://a.b") == .text)
        check(Clip.kind(forText: "bonjour") == .text)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("drawer-test-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let s = Store(directory: dir)
        let now = Date()
        s.add(Clip(kind: .text, text: "un", first: now, last: now))
        s.add(Clip(kind: .text, text: "deux", first: now, last: now))
        s.add(Clip(kind: .text, text: "un", first: now, last: now))
        check(s.clips.count == 2, "doublon remonté, pas recréé")
        check(s.clips[0].text == "un" && s.clips[0].count == 2)
        check(s.clips[0].matches("UN") && !s.clips[1].matches("un"))

        s.togglePin(s.clips[1].id)
        for i in 0..<(s.limit + 5) { s.add(Clip(kind: .text, text: "n\(i)", first: now, last: now)) }
        check(s.clips.filter { !$0.pinned }.count == s.limit, "limite respectée")
        check(s.clips.contains { $0.pinned && $0.text == "deux" }, "l'épinglé survit à la limite")

        let old = Date().addingTimeInterval(-3 * 86400)
        s.add(Clip(kind: .text, text: "vieux", first: old, last: old))
        check(s.victims(limit: s.limit, days: 2).map(\.text) == ["vieux"], "trop vieux : effacé")
        check(s.victims(limit: s.limit, days: 7).isEmpty, "assez récent : gardé")
        check(s.victims(limit: 10, days: 0).count == s.limit - 10, "réduire la taille efface les plus anciens")
        s.maxAgeDays = 2
        s.prune()
        check(!s.clips.contains { $0.text == "vieux" } && s.clips.contains { $0.pinned })

        let before = s.clips.map(\.id)
        s.remove([before[1], before[3]])
        check(s.clips.count == before.count - 2 && s.canUndo)
        check(s.undoRemove().count == 2 && s.clips.map(\.id) == before, "rétabli à sa place")
        check(!s.canUndo)

        let img = s.imageURL("essai.png")
        try? Data([1]).write(to: img)
        s.add(Clip(kind: .image, image: "essai.png", first: now, last: now))
        s.remove([s.clips[0].id])
        check(FileManager.default.fileExists(atPath: img.path), "image gardée tant qu'on peut annuler")
        s.undoRemove()
        try? Data([1]).write(to: s.imageURL("orpheline.png"))
        s.flush()
        check(!FileManager.default.fileExists(atPath: Store(directory: dir).imageURL("orpheline.png").path), "orpheline effacée")
        check(FileManager.default.fileExists(atPath: img.path), "image utilisée gardée")

        s.clearUnpinned()
        check(!FileManager.default.fileExists(atPath: img.path), "image effacée avec son élément")
        for i in 0..<(Store.pinLimit + 3) {
            s.add(Clip(kind: .text, text: "p\(i)", first: now, last: now))
            s.togglePin(s.clips[0].id)
        }
        check(s.clips.filter(\.pinned).count == Store.pinLimit, "limite d'épinglés")
        s.clips.filter(\.pinned).map(\.id).dropFirst().forEach(s.togglePin)
        s.clearUnpinned()
        check(s.clips.count == 1)
        s.flush()
        check(Store(directory: dir).clips.count == 1, "relu depuis le disque")

        // « Vider » ne laisse rien que ⌘Z puisse rétablir, ni image.
        try? Data([1]).write(to: img)
        s.add(Clip(kind: .image, image: "essai.png", first: now, last: now))
        s.add(Clip(kind: .text, text: "secret", first: now, last: now))
        s.remove(s.clips.filter { !$0.pinned }.map(\.id))
        s.clearUnpinned()
        check(!s.canUndo && s.undoRemove().isEmpty, "rien à rétablir après « Vider »")
        check(!FileManager.default.fileExists(atPath: img.path), "image de la corbeille effacée par « Vider »")

        // ⌘Z ne dépasse pas la limite d'épinglés.
        let pinned = s.clips[0].id
        s.remove([pinned])
        for i in 0..<Store.pinLimit {
            s.add(Clip(kind: .text, text: "q\(i)", first: now, last: now))
            s.togglePin(s.clips[0].id)
        }
        s.undoRemove()
        check(s.clips.count == Store.pinLimit + 1 && s.clips.filter(\.pinned).count == Store.pinLimit, "rétabli sans épingle")

        // Image disparue du disque : le presse-papiers n'est pas touché.
        check(!s.write(Clip(kind: .image, image: "absente.png", first: now, last: now), plain: false))

        // Historique illisible : mis de côté, et ses images survivent aux lancements suivants.
        let dir2 = FileManager.default.temporaryDirectory.appendingPathComponent("drawer-test-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir2) }
        let oldImage = Store(directory: dir2).imageURL("ancienne.png")
        try? Data([1]).write(to: oldImage)
        try? Data("pas du json".utf8).write(to: dir2.appendingPathComponent("items.json"))
        let s2 = Store(directory: dir2)
        check(s2.clips.isEmpty)
        s2.add(Clip(kind: .text, text: "nouveau", first: now, last: now))
        s2.flush()
        let aside = (try? FileManager.default.contentsOfDirectory(atPath: dir2.path))?.first { $0.hasPrefix("images-illisible-") }
        check(Store(directory: dir2).clips.count == 1 && aside != nil
              && FileManager.default.fileExists(atPath: dir2.appendingPathComponent("\(aside!)/ancienne.png").path),
              "images de l'historique mis de côté gardées, à part")
        check(!FileManager.default.fileExists(atPath: oldImage.path), "et plus mêlées aux nouvelles")

        check(PanelController.keyCode(for: "v", fallback: 9) < 128)

        check(Updates.isNewer("v1.1", than: "1.0") && Updates.isNewer("1.10", than: "1.9") && Updates.isNewer("2.0.1", than: "2.0"))
        check(!Updates.isNewer("v1.0", than: "1.0") && !Updates.isNewer("0.9", than: "1.0"), "même version ou plus ancienne")
        check(!Updates.isNewer("v1.0.0", than: "1.0") && !Updates.isNewer("1.0", than: "1.0.1") && Updates.isNewer("1.0.1", than: "1.0"),
              "« 1.0.0 » et « 1.0 » sont la même version")

        let file = Data("Lidproof".utf8), signed = Data(base64Encoded: "mKbn8ynN80NbNLaGwSd0LPYwWd3mmGU8knxvSAd6WQhhympGPFL+S1q+d49nCUW7NcdNKwYhLDMe7JJoKiUhgCyWImOVdTunvx6n5tA+leNGzgtLmPnKHEskIpU8VxIxDgipesqsgK2NONvwDFkAcbujG+Y3S/1Ptdt3MHZ//wh4HzslQJxyDDfoZUJdx1cCSV/mar90G6NSPxCAfEj8v9Aa76E29w1PLiUow1uQQHhXn5iA6SYJKPU4Jcqz/Fn1zaAZExZu+dP9A3ZP4ATbT3NzJ36NN9ZbnjJIvRlyYf3dUIILGWvXraYfCVTFGUdniuuNB6XULFM/VrP5i2qF+j+irZNDRwwal3aRjK1Lco5CNZcFfXjaBUyafRVdVv957SRq+Sll5YyxSSz2p3yIrFPPw7Q3xPdUHMxF+ia8+f+fx7MLwBZZ3Y0WARFHCwPf9YcjYUPuIhezkmiARd9L5JytRN4mY6kjoVIxGrgZNAv1X5TuUrNg+IgwsUZA9S22")!
        check(Updates.isGenuine(file, signature: signed), "signé avec la clé du développeur")
        check(!Updates.isGenuine(Data("Lidproog".utf8), signature: signed) && !Updates.isGenuine(file, signature: Data()), "modifié ou pas signé")
        check(UpdateMode(rawValue: "off") == .never && UpdateMode(rawValue: "notify") == .notify, "réglages des versions 1.0")

        let d4 = FileManager.default.temporaryDirectory.appendingPathComponent("drawer-test-\(UUID())")
        let s4 = Store(directory: d4)
        s4.add(Clip(kind: .text, text: "a", first: now, last: now))
        s4.stop()
        check(Store(directory: d4).clips.count == 1, "désinstallation : l'historique est écrit avant l'arrêt")
        try? FileManager.default.removeItem(at: d4)
        s4.flush()
        check(!FileManager.default.fileExists(atPath: d4.path), "et plus réécrit après")

        // Souris : le survol sélectionne, ⌘-clic et ⇧-clic partent du dernier élément choisi exprès.
        let d3 = FileManager.default.temporaryDirectory.appendingPathComponent("drawer-test-\(UUID())")
        defer { try? FileManager.default.removeItem(at: d3) }
        let s3 = Store(directory: d3)
        for t in ["d", "c", "b", "a"] { s3.add(Clip(kind: .text, text: t, first: now, last: now)) }
        let m = PanelModel(store: s3), rows = m.items // a, b, c, d
        func ids(_ r: [Int]) -> Set<UUID> { Set(r.map { rows[$0].id }) }
        m.selection = rows[2].id // ce que fait le survol
        m.click(rows[2], flags: .shift)
        check(m.marked == ids([0, 1, 2]), "⇧-clic sans repère : depuis le premier")
        m.click(rows[0], flags: [])
        m.selection = rows[2].id
        m.click(rows[2], flags: .command)
        check(m.marked == ids([0, 2]), "⌘-clic : ajoute à l'élément cliqué avant, malgré le survol")
        m.click(rows[2], flags: .command)
        check(m.marked == ids([0]), "⌘-clic : retire")
        m.click(rows[0], flags: [])
        m.selection = rows[3].id
        m.click(rows[3], flags: .shift)
        check(m.marked == ids([0, 1, 2, 3]), "⇧-clic : plage depuis l'élément cliqué avant")
        let m2 = PanelModel(store: s3)
        m2.selection = rows[1].id
        m2.click(rows[1], flags: .command)
        check(m2.marked == ids([1]), "⌘-clic sur l'élément survolé, sans rien de choisi avant")
        check(!Updates.isNewer("v9 <script>", than: "1.0") && !Updates.isNewer("", than: "1.0") && !Updates.isNewer("v2.0", than: ""),
              "une étiquette qui n'est pas un numéro de version est ignorée")
        func key(_ c: String, _ code: UInt16, _ f: NSEvent.ModifierFlags) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: f, timestamp: 0, windowNumber: 0,
                             context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: code)!
        }
        check(Shortcut(event: key("v", 9, .option))?.display == "⌥V")
        check(Shortcut(event: key("v", 9, .option)) == .standard)
        check(Shortcut(event: key("k", 40, [.command, .shift]))?.display == "⇧⌘K")
        check(Shortcut(event: key("v", 9, [])) == nil, "une seule touche refusée")
        check(Shortcut(event: key("V", 9, .shift)) == nil, "⇧ seul refusé : il sert à écrire")
        print("selftest ok")
    }
}
