import AppKit
import UserNotifications

/// Regarde une fois par jour si GitHub a une version plus récente, et prévient.
/// C'est le seul accès réseau de Drawer ; il se coupe dans les Réglages.
final class Updates: NSObject, UNUserNotificationCenterDelegate {
    static let page = URL(string: "https://github.com/Drayk0/drawer/releases/latest")!
    private static let api = URL(string: "https://api.github.com/repos/Drayk0/drawer/releases/latest")!
    private static let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    private let d = UserDefaults.standard
    private let session = URLSession(configuration: .ephemeral) // ni cookies ni cache
    private var timer: Timer?
    var enabled = false { didSet { if enabled, timer != nil { check() } } }

    /// La version à proposer dans le menu. Redevient nil toute seule une fois l'appli mise à jour.
    var available: String? {
        guard enabled, let v = d.string(forKey: "updateAvailable"), Updates.isNewer(v, than: Updates.current) else { return nil }
        return v
    }

    func start() {
        guard Bundle.main.bundleIdentifier != nil else { return } // binaire lancé hors du paquet : pas de notifications possibles
        UNUserNotificationCenter.current().delegate = self
        let t = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in self?.check() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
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

    private func check() {
        guard enabled, Date().timeIntervalSince1970 - d.double(forKey: "updateCheckedAt") > 86400 else { return }
        var req = URLRequest(url: Updates.api, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        session.dataTask(with: req) { [weak self] data, resp, _ in
            // 404 : pas encore de version publiée. Toute autre réponse (panne, limite) : on réessaie dans une heure.
            guard let code = (resp as? HTTPURLResponse)?.statusCode, code == 200 || code == 404 else { return }
            let tag = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["tag_name"] as? String
            DispatchQueue.main.async { self?.found(tag) }
        }.resume()
    }

    private func found(_ tag: String?) {
        d.set(Date().timeIntervalSince1970, forKey: "updateCheckedAt")
        guard let tag, Updates.isNewer(tag, than: Updates.current), let v = Updates.version(fromTag: tag) else { return }
        d.set(v, forKey: "updateAvailable")
        guard d.string(forKey: "updateNotified") != v else { return } // une seule notification par version
        d.set(v, forKey: "updateNotified")
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { ok, _ in
            guard ok else { return } // refusé : il reste la ligne du menu
            let n = UNMutableNotificationContent()
            n.title = "Drawer"
            n.body = String(localized: "La version \(v) est disponible.")
            center.add(UNNotificationRequest(identifier: "update-\(v)", content: n, trigger: nil))
        }
    }

    @objc func openPage() { NSWorkspace.shared.open(Updates.page) }

    // Clic sur la notification : la page de la version.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        openPage()
        done()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list])
    }
}
