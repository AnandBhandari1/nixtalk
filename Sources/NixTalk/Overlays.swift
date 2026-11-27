import AppKit
import SwiftUI

final class BarModel: ObservableObject {
    @Published var levels: [Float] = Array(repeating: 0, count: 28)
    @Published var processing = false

    func push(_ v: Float) {
        levels.removeFirst()
        levels.append(v)
    }
}

struct BarView: View {
    @ObservedObject var model: BarModel
    @State private var phase = false

    var body: some View {
        HStack(spacing: 3) {
            ForEach(model.levels.indices, id: \.self) { i in
                Capsule()
                    .fill(Color.white.opacity(model.processing ? 0.5 : 0.9))
                    .frame(width: 3, height: model.processing ? (phase ? 10 : 4) + CGFloat(i % 3) * 2 : max(3, CGFloat(model.levels[i]) * 18))
            }
        }
        .padding(.horizontal, 12)
        .frame(width: 180, height: 26)
        .background(Capsule().fill(Color.black.opacity(0.85)))
        .animation(.easeInOut(duration: 0.12), value: model.levels)
        .onAppear { withAnimation(.easeInOut(duration: 0.5).repeatForever()) { phase.toggle() } }
    }
}

final class WaveBar {
    let model = BarModel()
    private lazy var panel: NSPanel = {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 180, height: 26), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.hasShadow = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = NSHostingView(rootView: BarView(model: model))
        return p
    }()

    func show(processing: Bool) {
        model.processing = processing
        if !processing { model.levels = Array(repeating: 0, count: model.levels.count) }
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let f = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: f.midX - 90, y: f.maxY - 34))
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}

final class Toast {
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    func show(_ message: String) {
        hideWork?.cancel()
        panel?.orderOut(nil)
        let label = Text(message)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: 420)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.85)))
            .fixedSize(horizontal: false, vertical: true)
        let host = NSHostingView(rootView: label)
        let size = host.fittingSize
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = host
        let f = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        p.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: f.maxY - size.height - 44))
        p.orderFrontRegardless()
        panel = p
        let work = DispatchWorkItem { [weak self] in
            self?.panel?.orderOut(nil)
            self?.panel = nil
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
    }
}

final class ToneModel: ObservableObject {
    @Published var busy = false
}

struct ToneView: View {
    @ObservedObject var model: ToneModel
    var pick: (Tone) -> Void

    var body: some View {
        HStack(spacing: 4) {
            if model.busy {
                ProgressView().controlSize(.small).padding(.horizontal, 8)
                Text("Rewriting…").font(.system(size: 12)).foregroundColor(.secondary).padding(.trailing, 8)
            } else {
                ForEach(Tone.allCases) { t in
                    Button(t.rawValue) { pick(t) }
                        .buttonStyle(.borderless)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                }
            }
        }
        .padding(6)
        .background(VisualEffect().clipShape(RoundedRectangle(cornerRadius: 10)))
        .fixedSize()
    }
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

final class TonePanel {
    private var panel: NSPanel?
    private var monitors: [Any] = []
    let model = ToneModel()

    func show(near rect: NSRect?, pick: @escaping (Tone) -> Void) {
        close()
        model.busy = false
        let host = NSHostingView(rootView: ToneView(model: model, pick: pick))
        let size = host.fittingSize
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .popUpMenu
        p.hasShadow = true
        p.becomesKeyOnlyIfNeeded = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = host
        let anchor = rect ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        var origin = NSPoint(x: anchor.minX, y: anchor.minY - size.height - 6)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(anchor.origin) }) ?? NSScreen.main {
            let f = screen.visibleFrame
            if origin.y < f.minY { origin.y = anchor.maxY + 6 }
            origin.x = min(max(origin.x, f.minX + 4), f.maxX - size.width - 4)
            origin.y = min(max(origin.y, f.minY + 4), f.maxY - size.height - 4)
        }
        p.setFrameOrigin(origin)
        p.orderFrontRegardless()
        panel = p
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            if self?.model.busy == false { self?.close() }
        } as Any)
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in
            if e.keyCode == 53, self?.model.busy == false { self?.close() }
        } as Any)
    }

    func close() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
        panel?.orderOut(nil)
        panel = nil
    }
}
