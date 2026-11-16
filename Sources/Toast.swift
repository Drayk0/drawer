import AppKit
import SwiftUI

/// Bulle discrète en haut de l'écran, quand Drawer n'a pas pu garder une copie.
final class Toast {
    private var panel: NSPanel?
    private var work: DispatchWorkItem?

    func show(_ text: String) {
        announce(text + " " + String(localized: "· pas gardé dans Drawer"))
        let p = panel ?? {
            let p = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                            backing: .buffered, defer: false)
            p.level = .statusBar
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = false
            p.ignoresMouseEvents = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            panel = p
            return p
        }()
        let host = NSHostingView(rootView: ToastView(text: text))
        host.frame.size = host.fittingSize
        p.contentView = host
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main
        else { return } // aucun écran (capot fermé)
        let vf = screen.visibleFrame
        p.setFrame(NSRect(x: vf.midX - host.frame.width / 2, y: vf.maxY - host.frame.height - 12,
                          width: host.frame.width, height: host.frame.height), display: true)
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.15; p.animator().alphaValue = 1 }
        work?.cancel()
        let w = DispatchWorkItem {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; p.animator().alphaValue = 0 }) { p.orderOut(nil) }
        }
        work = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: w)
    }
}

private struct ToastView: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
            Text(text).fontWeight(.medium)
            Text("· pas gardé dans Drawer").foregroundStyle(.secondary)
        }
        .font(.system(size: 13))
        .fixedSize()
        .padding(.horizontal, 16)
        .frame(height: 38)
        .background(.thickMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .padding(10) // place pour l'ombre
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
    }
}
