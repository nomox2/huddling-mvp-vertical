import AppKit
import SwiftUI

/// 메뉴바와 앱 창에 쓰는 흰 바탕 아이콘과, 메뉴바의 남은 시간 앞에 그리는 막대.
enum MenuBarIcon {
    static let mint = NSColor(srgbRed: 0.2, green: 0.76, blue: 0.64, alpha: 1)

    private static let rider = Bundle.main.url(forResource: "rider", withExtension: "png", subdirectory: "delivery")
        .flatMap(NSImage.init(contentsOf:))

    /// 흰 바탕에 배달원. 밝은 메뉴바에서도 네모가 보이게 옅은 테두리를 두른다.
    private static func drawBadge(in rect: NSRect) {
        let shape = NSBezierPath(roundedRect: rect.insetBy(dx: 0.25, dy: 0.25), xRadius: 4.5, yRadius: 4.5)
        NSColor.white.setFill()
        shape.fill()
        NSColor(white: 0, alpha: 0.2).setStroke()
        shape.lineWidth = 0.5
        shape.stroke()
        guard let rider else { return }
        // 그림(1536×1024)에서 배달원이 있는 부분만 쓴다.
        let w = rider.size.width / 1536, h = rider.size.height / 1024
        let width = rect.width - 2, height = width * 840 / 876
        rider.draw(in: NSRect(x: rect.minX + 1, y: rect.midY - height / 2, width: width, height: height),
                   from: NSRect(x: 347 * w, y: 77 * h, width: 876 * w, height: 840 * h), operation: .sourceOver, fraction: 1)
    }

    static let badge = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { rect in
        drawBadge(in: rect)
        return true
    }

    /// 메뉴바 아이콘. progress가 있으면 0(비어 있음)~1(꽉 참)만큼 찬 막대를 옆에 붙인다.
    static func label(progress: Double?) -> NSImage {
        let width: CGFloat = progress == nil ? 18 : 51
        let image = NSImage(size: NSSize(width: width, height: 18), flipped: false) { _ in
            drawBadge(in: NSRect(x: 0, y: 0, width: 18, height: 18))
            guard let progress else { return true }
            let bar = NSRect(x: 23, y: 5.5, width: 28, height: 7)
            let shape = NSBezierPath(roundedRect: bar, xRadius: 3.5, yRadius: 3.5)
            // 밝은 메뉴바와 어두운 메뉴바에서 모두 보이는 색을 쓴다.
            NSColor(white: 0.55, alpha: 0.55).setFill()
            shape.fill()
            shape.addClip()
            mint.setFill()
            NSRect(x: bar.minX, y: bar.minY, width: bar.width * min(1, max(0, progress)), height: bar.height).fill()
            return true
        }
        image.accessibilityDescription = "할일배달부"
        return image
    }
}
