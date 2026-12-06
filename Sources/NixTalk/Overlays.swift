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
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let f = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: f.midX - 90, y: f.maxY - 34))
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}

final class Toast: @unchecked Sendable {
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
        guard let f = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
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
