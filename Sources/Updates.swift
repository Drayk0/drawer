import AppKit
import UserNotifications

/// Que faire d'une nouvelle version. « notify » par défaut : rien ne s'installe sans l'accord de la personne.
enum UpdateMode: String { case auto, notify, never = "off" }

/// Regarde une fois par jour si GitHub a une version plus récente. C'est le seul accès réseau de Drawer ; il se coupe dans les Réglages.
/// Un téléchargement n'est installé que s'il porte la signature du développeur, dont la clé n'est pas sur GitHub.
final class Updates: NSObject, UNUserNotificationCenterDelegate {
    static let page = URL(string: "https://github.com/Drayk0/drawer/releases/latest")!
    private static let api = URL(string: "https://api.github.com/repos/Drayk0/drawer/releases/latest")!
    private static let files = "https://github.com/Drayk0/drawer/releases/download/"
    private static let publicKey = "MIIBigKCAYEA2VyGk9iG0m/fqGKX0//Zboa8Pp/QuJGWquXpadXU4ABJflOy3/dCSXZwVijvQelnA8+4bjgU3ebZQC11d7ADHo4c74z3OncPcAtyOpGNHDhYFLIj1/5SJymyJ2tw31m0LKKnCKx+cU7Rj1dR5RSrKq5iMFT7LSaicJapQnwOQqkukh1XYAPT5/LrkFwRDNKC2wN0aqnIJcN9CF3j9ykVkHKMLhO4YCCUNHryMwZ6U0h7+h0XmRFm7yrdieheoI1KSMsM+wANhPiBGxuZFHO5niMI9oFO2lBH8xnlpCfZKtRmWUX9m3DMRTk7/s6N+i8qDjTwAGxP/xoTrXisxU/YWBsIDCHnzpZJClVHX1aK1dlrwWGnSMQ0kWcrhPtR2ULJF5Hu8UfEImKX2cg2OFAZ6JDu1UrQx3NY39BY1dt8hLeKp/1xbxMf9nKJjiqqOr2SvC+NsrODHmpgqPU9kx+h4KRT4ObyTbQQx4vsuf9L3n0anuJ1D4lgRuyRvdvOVMfnAgMBAAE="
    static let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    private let d = UserDefaults.standard
    private let session = URLSession(configuration: .ephemeral) // ni cookies ni cache
    private var timer: Timer?
    private var busy = false
    /// Une mise à jour automatique relance l'appli : elle attend que ce soit vrai.
    var isIdle: () -> Bool = { true }

    var mode: UpdateMode {
        get { UpdateMode(rawValue: d.string(forKey: "updates") ?? "") ?? .notify }
        set { d.set(newValue.rawValue, forKey: "updates"); tick() }
    }

    /// La version à proposer dans le menu. Redevient nil toute seule une fois l'appli mise à jour.
    var available: String? {
        guard let v = d.string(forKey: "updateAvailable"), Self.isNewer(v, than: Self.current) else { return nil }
        return v
    }

    func start() {
        guard Bundle.main.bundleIdentifier != nil else { return } // binaire lancé hors du paquet : pas de notifications possibles
        UNUserNotificationCenter.current().delegate = self
        if d.string(forKey: "updateInstalled") == Self.current {
            notify(String(localized: "Mis à jour en version \(Self.current)."), id: "updated")
        }
        d.removeObject(forKey: "updateInstalled")
        let t = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    /// `tag` vient du réseau : on n'y accepte qu'un numéro de version (« v1.2 » ou « 1.2.3 »).
    static func version(fromTag tag: String) -> String? {
        let v = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        guard !v.isEmpty, v.count <= 20, v.first != ".", v.allSatisfy({ ("0"..."9").contains($0) || $0 == "." }) else { return nil }
        return v
    }

    static func isNewer(_ tag: String, than current: String) -> Bool {
        guard let v = version(fromTag: tag), !current.isEmpty else { return false }
        // Morceau par morceau, les manquants valant 0 : « 1.0.0 » n'est pas plus récent que « 1.0 ».
        let a = v.split(separator: ".").map { Int($0) ?? 0 }, b = current.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    static func isGenuine(_ file: Data, signature: Data, key: String = publicKey) -> Bool {
        let kind = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic] as CFDictionary
        guard let der = Data(base64Encoded: key), let k = SecKeyCreateWithData(der as CFData, kind, nil) else { return false }
        return SecKeyVerifySignature(k, .rsaSignatureMessagePKCS1v15SHA256, file as CFData, signature as CFData, nil)
    }

    // MARK: Chercher une version

    private func tick() {
        guard mode != .never, !busy else { return }
        Task { @MainActor in
            if Date().timeIntervalSince1970 - d.double(forKey: "updateCheckedAt") > 86400 {
                guard (try? await look()) != nil else { return } // hors ligne ou GitHub en panne : on réessaie dans une heure
            }
            guard let v = available else { return }
            if mode == .auto {
                guard isIdle() else { return }
                do { return try await install(v) } catch { } // raté : on prévient à la place, une fois
            }
            guard d.string(forKey: "updateNotified") != v else { return }
            d.set(v, forKey: "updateNotified")
            notify(String(localized: "La version \(v) est disponible."), id: "update")
        }
    }

    @MainActor private func look() async throws {
        var r = URLRequest(url: Self.api, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let json = try JSONSerialization.jsonObject(with: await get(r)) as? [String: Any]
        guard let tag = json?["tag_name"] as? String, let v = Self.version(fromTag: tag) else { throw URLError(.cannotParseResponse) }
        d.set(Date().timeIntervalSince1970, forKey: "updateCheckedAt")
        d.set(v, forKey: "updateAvailable")
    }

    private func get(_ r: URLRequest) async throws -> Data {
        let (data, answer) = try await session.data(for: r)
        guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    @objc func checkNow() {
        Task { @MainActor in
            do { try await look() } catch {
                return ask(String(localized: "Impossible de vérifier les mises à jour"), String(localized: "Vérifiez votre connexion, puis réessayez."), [String(localized: "OK")]) { _ in }
            }
            if available != nil { return offer() }
            ask(String(localized: "Drawer est à jour"), String(localized: "Version \(Self.current)"), [String(localized: "OK")]) { _ in }
        }
    }

    @objc func offer() {
        guard let v = available else { return }
        ask(String(localized: "Drawer \(v) est disponible"),
            String(localized: "Vous avez la version \(Self.current). Drawer se relance pour se mettre à jour ; l'historique est gardé."),
            [String(localized: "Mettre à jour"), String(localized: "Voir les nouveautés"), String(localized: "Plus tard")]) { button in
            if button == 1 { return self.openPage() }
            guard button == 0 else { return }
            Task { @MainActor in
                do { try await self.install(v) } catch {
                    self.ask(String(localized: "La mise à jour n'a pas été installée"), String(localized: "Rien n'a changé. Vous pouvez la télécharger sur GitHub."),
                             [String(localized: "Ouvrir GitHub"), String(localized: "Annuler")]) { if $0 == 0 { self.openPage() } }
                }
            }
        }
    }

    // MARK: L'installer

    @MainActor private func install(_ v: String) async throws {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let zip = URL(string: "\(Self.files)v\(v)/Drawer.zip")!
        let signature = try await get(URLRequest(url: zip.appendingPathExtension("sig")))
        let data = try await get(URLRequest(url: zip))
        guard Self.isGenuine(data, signature: signature) else { throw CocoaError(.fileReadCorruptFile) }

        let here = Bundle.main.bundleURL, fm = FileManager.default
        let folder = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: here, create: true)
        defer { try? fm.removeItem(at: folder) }
        let file = folder.appendingPathComponent("update.zip"), app = folder.appendingPathComponent("Drawer.app")
        try data.write(to: file)
        try Process.run(URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-x", "-k", file.path, folder.path]).waitUntilExit()
        // La signature dit qui a fait le fichier, pas que c'est le bon : une ancienne version est signée aussi.
        let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier, info?["CFBundleShortVersionString"] as? String == v
        else { throw CocoaError(.fileReadCorruptFile) }
        _ = try fm.replaceItemAt(here, withItemAt: app)

        d.set(v, forKey: "updateInstalled")
        // Juste après la fermeture, macOS croit parfois l'appli encore ouverte (erreur -600) : on réessaie.
        let wait = "while /bin/kill -0 \(getpid()) 2>/dev/null; do /bin/sleep 0.2; done; for i in 1 2 3 4 5 6 7 8 9 10; do /usr/bin/open \"$0\" && exit; /bin/sleep 0.5; done"
        _ = try Process.run(URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", wait, here.path])
        NSApp.terminate(nil)
    }

    // MARK: Messages

    @objc func openPage() { NSWorkspace.shared.open(Self.page) }

    private func ask(_ title: String, _ text: String, _ buttons: [String], then: (Int) -> Void) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        buttons.forEach { a.addButton(withTitle: $0) }
        NSApp.activate(ignoringOtherApps: true)
        then(a.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue)
    }

    private func notify(_ text: String, id: String) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { ok, _ in
            guard ok else { return } // refusé : il reste la ligne du menu
            let c = UNMutableNotificationContent()
            c.title = "Drawer"
            c.body = text
            center.add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
        }
    }

    // Clic sur « La version X est disponible » : sa page.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        if response.notification.request.identifier == "update" { openPage() }
        done()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list])
    }
}
