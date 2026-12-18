import AppKit

/// 메뉴바의 남은 시간 앞에 그리는 막대.
enum MenuBarIcon {
    /// 0(비어 있음)~1(꽉 참)만큼 찬 막대
    static func bar(progress: Double) -> NSImage {
        let image = NSImage(size: NSSize(width: 32, height: 18), flipped: false) { _ in
            let bar = NSRect(x: 0, y: 5.5, width: 32, height: 7)
            let shape = NSBezierPath(roundedRect: bar, xRadius: 3.5, yRadius: 3.5)
            NSColor.black.withAlphaComponent(0.3).setFill()
            shape.fill()
            shape.addClip()
            NSColor.black.setFill()
            NSRect(x: bar.minX, y: bar.minY, width: bar.width * min(1, max(0, progress)), height: bar.height).fill()
            return true
        }
        image.isTemplate = true // 밝은 메뉴바와 어두운 메뉴바에 맞춰 색이 바뀐다.
        image.accessibilityDescription = "리마인더 Vertical"
        return image
    }
}
