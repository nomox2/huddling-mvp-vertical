import AppKit
import SwiftUI

/// Mac 기본 알림은 모양을 바꿀 수 없어서, 앱이 켜져 있을 때는 화면 오른쪽 위에 이 카드를 대신 띄운다.
@MainActor
final class AlertCards {
    private static let width: CGFloat = 340
    private static let seconds: TimeInterval = 8
    private var cards: [(reminder: UUID, panel: NSPanel)] = []

    /// 여러 개가 겹치면 아래로 차례로 쌓는다. 누르거나 8초가 지나면 사라진다.
    func show(_ reminder: Reminder, message: String, now: Date) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let view = ClickableHostingView(rootView: AlertCardView(reminder: reminder, message: message, now: now) { [weak self, weak panel] in
            if let panel { self?.close(panel) }
        }.frame(width: Self.width))
        let size = NSSize(width: Self.width, height: view.fittingSize.height)
        panel.contentView = view
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let area = screen.visibleFrame
        let below = cards.map(\.panel.frame).filter { area.intersects($0) }.map(\.minY).min() ?? area.maxY
        var top = below - 10
        if top - size.height < area.minY { top = area.maxY - 10 } // 더 쌓을 자리가 없으면 맨 위에 겹친다.
        let place = NSRect(x: area.maxX - size.width - 12, y: top - size.height, width: size.width, height: size.height)
        panel.setFrame(place.offsetBy(dx: 40, dy: 0), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            panel.animator().setFrame(place, display: true)
            panel.animator().alphaValue = 1
        }
        cards.append((reminder.id, panel))
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.seconds) { [weak self, weak panel] in
            if let panel { self?.close(panel) }
        }
    }

    /// 끝내거나 지우거나 고친 할 일의 카드는 바로 치운다.
    func close(reminder id: UUID) {
        cards.filter { $0.reminder == id }.forEach { close($0.panel) }
    }

    private func close(_ panel: NSPanel) {
        guard cards.contains(where: { $0.panel === panel }) else { return }
        cards.removeAll { $0.panel === panel }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            panel.animator().alphaValue = 0
        }, completionHandler: { panel.orderOut(nil) })
    }
}

struct AlertCardView: View {
    let reminder: Reminder
    let message: String
    let now: Date
    let close: () -> Void

    var body: some View {
        DeliveryCard(reminder: reminder, now: now, message: message)
            .padding(16)
            .background(Color(nsColor: .windowBackgroundColor), in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.12)))
            .contentShape(shape)
            .onTapGesture(perform: close)
            .accessibilityAction(named: "닫기", close)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 24, style: .continuous) }
}

/// 다른 앱을 쓰는 중에도 한 번만 눌러 닫을 수 있게 한다.
private final class ClickableHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
