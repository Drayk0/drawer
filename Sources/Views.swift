import AppKit
import SwiftUI

struct PanelView: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var store: Store
    @FocusState private var focused: Bool

    var body: some View {
        let items = model.items
        let selected = model.selected(in: items)
        let chosen = model.chosen(in: items)
        VStack(spacing: 0) {
            header
            Divider().opacity(0.6)
            HStack(spacing: 0) {
                list(items, selected: selected).frame(width: 340)
                Divider().opacity(0.6)
                Preview(clip: selected, store: store)
            }
            Divider().opacity(0.6)
            footer(chosen)
        }
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .onAppear { focused = true }
        .onChange(of: model.focusToken) { focused = true }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Rechercher", text: $model.query)
                .accessibilityLabel("Rechercher") // l'invite seule n'est pas lue comme un nom de champ
                .textFieldStyle(.plain)
                .font(.system(size: 17))
                .focused($focused)
            FilterBar(filter: $model.filter)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(DragArea())
    }

    @ViewBuilder
    private func list(_ items: [Clip], selected: Clip?) -> some View {
        if items.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: model.query.isEmpty ? "tray" : "magnifyingglass")
                    .font(.system(size: 26, weight: .light))
                Text(model.query.isEmpty ? "Rien de copié pour l'instant" : "Aucun résultat")
                    .font(.system(size: 13))
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, c in
                            Row(clip: c, index: i, selected: model.isHighlighted(c, in: items), store: store)
                                .id(c.id)
                                .onContinuousHover { if case .active = $0 { model.hover(c) } }
                                .onTapGesture {
                                    // Un clic sélectionne, un double-clic colle et ferme (sans attendre un éventuel 2e clic).
                                    let plainClick = (NSApp.currentEvent?.modifierFlags ?? []).isDisjoint(with: [.command, .shift])
                                    if (NSApp.currentEvent?.clickCount ?? 1) >= 2, plainClick {
                                        model.paste([c], false)
                                    } else {
                                        model.click(c)
                                    }
                                }
                                .contextMenu { menu(model.marked.contains(c.id) ? model.chosen(in: items) : [c]) }
                                // VoiceOver : une ligne = un bouton avec son état ; l'activer colle, le reste est en actions.
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(c.spoken)
                                .accessibilityValue(c.pinned ? Text("Épinglé") : Text(verbatim: ""))
                                .accessibilityAddTraits(model.isHighlighted(c, in: items) ? [.isButton, .isSelected] : .isButton)
                                .accessibilityAction { model.paste([c], false) }
                                .accessibilityAction(named: Text("Copier")) { model.copy([c]) }
                                .accessibilityAction(named: Text(c.pinned ? "Désépingler" : "Épingler")) { model.togglePin([c]) }
                                .accessibilityAction(named: Text("Supprimer")) { model.delete([c]) }
                        }
                    }
                    .padding(8)
                }
                .onChange(of: model.selection) { _, id in
                    if let id { proxy.scrollTo(id) }
                    // Les flèches déplacent la sélection sans déplacer VoiceOver : on lui dit ce qui est choisi.
                    if let c = items.first(where: { $0.id == id }) { announce(c.spoken) }
                }
                .onChange(of: model.filter) { if let f = items.first { proxy.scrollTo(f.id, anchor: .top) } }
                .onChange(of: model.focusToken) { if let f = items.first { proxy.scrollTo(f.id, anchor: .top) } }
            }
        }
    }

    @ViewBuilder
    private func menu(_ cs: [Clip]) -> some View {
        Button("Copier") { model.copy(cs) }
        Button("Coller") { model.paste(cs, false) }
        if cs.contains(where: { $0.kind != .image }) { Button("Coller sans mise en forme") { model.paste(cs, true) } }
        Button(cs.contains { !$0.pinned } ? "Épingler" : "Désépingler") { model.togglePin(cs) }
        Divider()
        Button("Supprimer", role: .destructive) { model.delete(cs) }
    }

    private func footer(_ cs: [Clip]) -> some View {
        HStack(spacing: 16) {
            if let n = model.notice {
                Label(n.text, systemImage: n.undo ? "trash" : "exclamationmark.circle.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(n.undo ? Color.secondary : Color.orange)
                if n.undo {
                    Button { _ = model.undo() } label: { Hint(key: "⌘Z", label: "undo.hint") }
                        .buttonStyle(.plain)
                }
                Spacer()
            } else {
                Hint(key: "⌘C", label: "Copier")
                Hint(key: "⌘V", label: "Coller")
                Hint(key: "⌘P", label: !cs.isEmpty && cs.allSatisfy(\.pinned) ? "Désépingler" : "Épingler")
                Hint(key: "⌘⌫", label: "Supprimer")
                Spacer()
                Hint(key: "⇥", label: "Filtre")
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.notice)
        .padding(.horizontal, 16)
        .frame(height: 32)
        .background(DragArea())
    }
}

/// Zone vide par laquelle on attrape le panneau pour le déplacer (il se rouvre quand même près du curseur).
private struct DragArea: NSViewRepresentable {
    final class Grip: NSView {
        override func mouseDown(with e: NSEvent) { window?.performDrag(with: e) }
    }
    func makeNSView(context: Context) -> NSView { Grip() }
    func updateNSView(_ v: NSView, context: Context) {}
}

private struct FilterBar: View {
    @Binding var filter: Filter
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Filter.allCases, id: \.self) { f in
                let on = f == filter
                Text(f.title)
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .foregroundStyle(on ? Color.white : Color.secondary)
                    .background {
                        if on {
                            Capsule().fill(Color.accentColor).matchedGeometryEffect(id: "chip", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                    .onTapGesture { filter = f }
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { filter = f }
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
        .animation(.spring(duration: 0.28, bounce: 0.15), value: filter)
    }
}

private struct Hint: View {
    let key: String
    let label: LocalizedStringKey

    var body: some View {
        HStack(spacing: 5) {
            Text(key)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 4)
                .frame(minWidth: 18, minHeight: 17)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.primary.opacity(0.08)))
            Text(label)
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
    }
}

private struct AppIcon: View {
    let image: NSImage?

    var body: some View {
        if let image {
            Image(nsImage: image).resizable().interpolation(.high)
        } else {
            Image(systemName: "app.dashed").resizable().scaledToFit().foregroundStyle(.tertiary).padding(1)
        }
    }
}

private struct Row: View {
    let clip: Clip
    let index: Int
    let selected: Bool
    let store: Store

    var body: some View {
        HStack(spacing: 10) {
            AppIcon(image: store.icon(for: clip.appID)).frame(width: 18, height: 18)
            content.frame(maxWidth: .infinity, alignment: .leading)
            if clip.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(selected ? Color.white.opacity(0.9) : Color.orange)
                    .rotationEffect(.degrees(45))
            }
            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(selected ? Color.white.opacity(0.7) : Color.secondary.opacity(0.6))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: clip.kind == .image ? 64 : 34)
        .foregroundStyle(selected ? Color.white : Color.primary)
        .background {
            if selected { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.accentColor) }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var content: some View {
        switch clip.kind {
        case .text:
            // Une ligne n'affiche que le début : inutile de découper un texte d'un million de caractères.
            Text(oneLine(String((clip.text ?? "").prefix(300)))).lineLimit(1).font(.system(size: 13))
        case .link:
            HStack(spacing: 6) {
                Image(systemName: "link").font(.system(size: 11, weight: .semibold)).opacity(0.7)
                Text(shortURL(clip.text ?? "")).lineLimit(1).truncationMode(.middle).font(.system(size: 13))
            }
        case .image:
            HStack(spacing: 10) {
                Group {
                    if let n = clip.image, let img = store.thumb(n, max: 240) {
                        Image(nsImage: img).resizable().scaledToFill()
                    } else {
                        Color.primary.opacity(0.06)
                    }
                }
                .frame(width: 52, height: 52, alignment: .top) // le haut d'une capture est le plus parlant
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
                VStack(alignment: .leading, spacing: 2) {
                    Text(firstLine(clip.ocr) ?? String(localized: "Image")).lineLimit(1).font(.system(size: 13))
                    if let s = sizeText(clip.pixels) { Text(s).font(.system(size: 11)).opacity(0.6) }
                }
            }
        case .file:
            let files = clip.files ?? []
            HStack(spacing: 6) {
                if let f = files.first {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: f)).resizable().frame(width: 18, height: 18)
                    Text((f as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle).font(.system(size: 13))
                }
                if files.count > 1 { Text("+\(files.count - 1)").font(.system(size: 12)).opacity(0.6) }
            }
        }
    }
}

private struct Preview: View {
    let clip: Clip?
    let store: Store

    var body: some View {
        VStack(spacing: 0) {
            if let c = clip {
                content(c).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Divider().opacity(0.6)
                meta(c).padding(.horizontal, 16).frame(height: 38)
            } else {
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DragArea())
    }

    @ViewBuilder
    private func content(_ c: Clip) -> some View {
        switch c.kind {
        case .text:
            ScrollView {
                Text(String((c.text ?? "").prefix(6000)))
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
        case .link:
            VStack(alignment: .leading, spacing: 6) {
                Text(URL(string: c.text ?? "")?.host() ?? "")
                    .font(.system(size: 20, weight: .semibold))
                Text(c.text ?? "")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(8)
            }
            .padding(16)
        case .image:
            if let n = c.image, let img = store.thumb(n, max: 900) {
                Image(nsImage: img).resizable().scaledToFit()
                    .accessibilityLabel(c.spoken)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    .padding(18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .file:
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(c.files ?? [], id: \.self) { f in
                        HStack(spacing: 10) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: f)).resizable().frame(width: 32, height: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text((f as NSString).lastPathComponent).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                Text(((f as NSString).deletingLastPathComponent as NSString).abbreviatingWithTildeInPath)
                                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
        }
    }

    private func meta(_ c: Clip) -> some View {
        HStack(spacing: 6) {
            AppIcon(image: store.icon(for: c.appID)).frame(width: 14, height: 14).accessibilityHidden(true) // le nom de l'appli suit
            let parts = [c.appName, relative(c.last), exact(c.last)].compactMap { $0 }
            let count = c.count > 1 ? [String(localized: "copié \(c.count) fois")] : []
            ViewThatFits(in: .horizontal) { // faute de place, « copié n fois » cède avant la date
                Text((parts + count).joined(separator: " · ")).lineLimit(1)
                Text(parts.joined(separator: " · ")).lineLimit(1)
            }
            Spacer()
            if let d = detail(c) { Text(d).monospacedDigit() }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
    }

    private func detail(_ c: Clip) -> String? {
        switch c.kind {
        case .text:
            let n = c.text?.count ?? 0
            return n > 1 ? String(localized: "\(n.formatted()) caractères") : String(localized: "1 caractère")
        case .image: return sizeText(c.pixels)
        case .file:
            let n = c.files?.count ?? 0
            return n > 1 ? String(localized: "\(n) fichiers") : nil
        case .link: return nil
        }
    }
}

// MARK: VoiceOver

extension Clip {
    /// Ce que VoiceOver lit pour un élément.
    var spoken: String {
        switch kind {
        case .text, .link: return oneLine(String((text ?? "").prefix(200)))
        case .image: return [String(localized: "Image"), firstLine(ocr)].compactMap { $0 }.joined(separator: ", ")
        case .file: return (files ?? []).map { ($0 as NSString).lastPathComponent }.joined(separator: ", ")
        }
    }
}

/// Fait dire un message à VoiceOver (changement de sélection, « Supprimé », copie non gardée).
func announce(_ text: String) {
    guard NSWorkspace.shared.isVoiceOverEnabled, let app = NSApp else { return }
    NSAccessibility.post(element: app.keyWindow ?? app, notification: .announcementRequested,
                         userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
}

// MARK: Petits formats

private func oneLine(_ s: String) -> String {
    s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
}

/// Première ligne lisible du texte d'une image (on saute les heures, numéros et bouts de symboles).
private func firstLine(_ s: String?) -> String? {
    s?.split(whereSeparator: \.isNewline).lazy.map { oneLine(String($0)) }
        .first { $0.filter(\.isLetter).count >= 6 }
}

private func shortURL(_ s: String) -> String {
    var t = s
    for p in ["https://", "http://", "www."] where t.hasPrefix(p) { t.removeFirst(p.count) }
    return t
}

private func sizeText(_ s: CGSize?) -> String? {
    guard let s else { return nil }
    return "\(Int(s.width)) × \(Int(s.height))"
}

private let uiLocale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en") // langue de l'interface, pas la région

private let relFormatter: RelativeDateTimeFormatter = {
    let f = RelativeDateTimeFormatter()
    f.locale = uiLocale
    f.unitsStyle = .full
    return f
}()

/// Aujourd'hui « 9:27 », sinon « 16 nov. à 9:27 » ; l'année seulement quand ce n'est pas celle en cours.
private func exact(_ d: Date) -> String {
    let cal = Calendar.current, time = Date.FormatStyle(locale: uiLocale).hour().minute()
    if cal.isDateInToday(d) { return d.formatted(time) }
    let day = time.day().month(.abbreviated)
    return d.formatted(cal.isDate(d, equalTo: Date(), toGranularity: .year) ? day : day.year())
}

private func relative(_ d: Date) -> String {
    Date().timeIntervalSince(d) < 10 ? String(localized: "à l'instant") : relFormatter.localizedString(for: d, relativeTo: Date())
}
