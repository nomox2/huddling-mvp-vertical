import AppKit

/// 정한 시간에 배달원이 오토바이로 화면을 가로지른 뒤, 걸어 나와 치킨 상자를 놓고 가는 장면.
/// 상자를 뺀 나머지는 마우스를 막지 않으므로 하던 작업을 계속할 수 있다.
@MainActor
final class DeliveryShow: NSObject {
    private struct Art {
        let rider, kneel, box: NSImage
        let inbound, outbound: [NSImage] // 상자를 들고 오는 모습, 빈손으로 가는 모습
        let motion: Motion
    }

    private static let level = NSWindow.Level.screenSaver
    private static let behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

    private var art: Art?
    private var sounds: [String: NSSound] = [:]
    private var withSound = true
    private var arrival = Date()
    private var stage: NSWindow? // 비어 있지 않으면 장면이 나오는 중
    private var parcel: NSWindow?
    private var cardUntil: TimeInterval = 0

    /// 이미 나오는 중이면 다시 시작하지 않는다. 같은 시간에 할 일이 여러 개여도 한 번만 나온다.
    func play(arrival: Date, withSound: Bool) {
        guard stage == nil, let art = loadArt() else { return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        self.arrival = arrival
        self.withSound = withSound
        cardUntil = 0
        snow(on: screen)
        ride(on: screen, art: art)
    }

    // MARK: 장면

    private func snow(on screen: NSScreen) {
        let window = overlay(frame: screen.frame, level: Self.level.rawValue - 1)
        let view = SnowView(frame: NSRect(origin: .zero, size: screen.frame.size))
        window.contentView = view
        window.orderFrontRegardless()
        animate(fps: 30) { t in
            view.elapsed = t
            view.needsDisplay = true
            if t < SnowView.duration { return true }
            window.orderOut(nil)
            return false
        }
    }

    private func ride(on screen: NSScreen, art: Art) {
        let visible = screen.visibleFrame
        // 그림에서 배달원이 차지하는 높이는 82% 정도다.
        let height = min(min(360, visible.height * 0.42) * 1.2 / 0.82, (visible.width - 70) / 1.5)
        let size = NSSize(width: height * 1.5, height: height)
        let start = screen.frame.minX - size.width, end = screen.frame.maxX
        let y = visible.minY + 36
        let window = overlay(frame: NSRect(origin: NSPoint(x: start, y: y), size: size), level: Self.level.rawValue)
        let view = RiderView(frame: NSRect(origin: .zero, size: size))
        view.image = art.rider
        view.imageScaling = .scaleProportionallyUpOrDown
        window.contentView = view
        window.orderFrontRegardless()
        stage = window
        sound("engine", volume: 0.6)
        sound("jingle", volume: 0.38)

        let duration = 3.8
        let motion = art.motion
        animate { [weak self] t in
            guard t < duration else {
                self?.sounds["engine"]?.stop()
                self?.handOver(on: screen, window: window, riderHeight: size.height, art: art)
                return false
            }
            let f = t / duration
            let progress = f < 0.5
                ? 0.5 * motion.progress("Peppermint.translation", from: 0, to: 1.7, at: f * 2)
                : 0.5 + 0.5 * motion.progress("Peppermint.translation", from: 7.95, to: 9.15, at: f * 2 - 1)
            let wheelTime = f < 0.5 ? 3.4 * f : 7.95 + 1.2 * (f * 2 - 1)
            view.wheelAngle = 2 * atan2(motion.value("RearWheel.rotation", 2, at: wheelTime),
                                        motion.value("RearWheel.rotation", 3, at: wheelTime))
            view.travelTime = t
            view.needsDisplay = true
            window.setFrameOrigin(NSPoint(x: start + (end - start) * progress, y: y + sin(t * 2 * .pi * 9) * 0.28))
            return true
        }
    }

    /// 오른쪽에서 걸어 나와 상자를 놓고 다시 오른쪽으로 돌아간다.
    private func handOver(on screen: NSScreen, window: NSWindow, riderHeight: CGFloat, art: Art) {
        let frame = screen.frame
        // 오토바이에 탄 모습(70%)과 걷는 모습(94%)의 키를 맞춘다.
        let size = riderHeight * 0.7 / 0.94
        window.setFrame(frame, display: false)
        let root = NSView(frame: NSRect(origin: .zero, size: frame.size))
        let baseline = screen.visibleFrame.minY - frame.minY + 22
        let walker = NSImageView(frame: NSRect(x: frame.width, y: baseline, width: size, height: size))
        walker.imageScaling = .scaleProportionallyUpOrDown
        let sparks = SparkView(frame: NSRect(x: 0, y: 0, width: 220, height: 132))
        sparks.isHidden = true
        root.addSubview(walker)
        root.addSubview(sparks)
        window.contentView = root

        // x는 화면 오른쪽 끝에서 잰 거리다.
        let edge = -size, destination = size * 0.13, leavingFrom = destination + size * 0.35
        let walk = 1.48, putDown = 1.1, back = 1.44, total = walk + putDown + back + 8
        // 앉은 그림은 상자가 8% 크게 그려져 있어서, 걸을 때의 상자와 같은 크기가 되도록 줄인다.
        let kneelSize = size * 0.92
        // 발이 같은 바닥에, 줄이기 전과 같은 자리에 놓이게 맞춘다.
        let floor = baseline + size * 0.04
        let kneelOrigin = NSPoint(x: frame.width - destination - size * 1.27 + (size - kneelSize) * 0.71,
                                  y: floor - kneelSize * 0.215)
        var placed = false
        animate { [weak self] t in
            guard let self else { return false }
            let leaving = t >= walk + putDown
            let exit = min(1, max(0, (t - walk - putDown) / back))
            let distance = leaving ? exit * (leavingFrom - edge) : min(1, t / walk) * (destination - edge)
            // 걸은 거리에 맞춰 그림을 바꿔서 발이 미끄러져 보이지 않게 한다.
            let step = (distance / (size * 0.2)).truncatingRemainder(dividingBy: 1)
            let pose = step < 0.26 ? 0 : step < 0.74 ? 1 : 2
            let x = leaving ? leavingFrom - distance : edge + distance
            var place = NSRect(x: frame.width - x - size, y: baseline + 1.5 * sin(.pi * step), width: size, height: size)
            if leaving {
                walker.image = art.outbound[pose]
                walker.isHidden = exit >= 1
                if !placed {
                    placed = true
                    // 앉은 그림 속 상자가 있던 자리에 같은 크기로 놓는다. (그림에서 잰 값: 왼쪽 217, 너비 365 / 1536)
                    let box = self.placeParcel(art.box, left: frame.minX + kneelOrigin.x + kneelSize * 217 / 1536,
                                               bottom: frame.minY + floor, width: kneelSize * 365 / 1536)
                    sparks.setFrameOrigin(NSPoint(x: box.midX - frame.minX - 110, y: baseline + 12))
                }
                sparks.progress = min(1, (t - walk - putDown) / 0.72)
                sparks.isHidden = sparks.progress >= 1
                sparks.needsDisplay = true
            } else if t >= walk {
                walker.image = art.kneel
                place = NSRect(origin: kneelOrigin, size: NSSize(width: kneelSize, height: kneelSize))
            } else {
                walker.image = art.inbound[pose]
            }
            walker.frame = place
            self.parcel?.alphaValue = min(1, max(0, (total - t) / 0.25))
            guard t >= total, ProcessInfo.processInfo.systemUptime >= self.cardUntil else { return true }
            window.orderOut(nil)
            self.parcel?.orderOut(nil)
            self.parcel = nil
            self.stage = nil
            return false
        }
    }

    /// 상자만 누를 수 있도록 상자 크기에 맞춘 창을 만든다. left, bottom, width는 화면에 보이는 상자의 위치와 너비다.
    private func placeParcel(_ image: NSImage, left: CGFloat, bottom: CGFloat, width: CGFloat) -> NSRect {
        sound("bell", volume: 1)
        // 상자 그림은 311×226이고, 그 안의 상자는 둘레를 4만큼 비우고 너비 303이다.
        let scale = width / 303
        let frame = NSRect(x: left - 4 * scale, y: bottom - 4 * scale, width: 311 * scale, height: 226 * scale)
        let button = ParcelButton(frame: NSRect(origin: .zero, size: frame.size))
        button.title = ""
        button.image = NSImage(size: frame.size, flipped: false) { rect in
            image.draw(in: rect)
            return true
        }
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleAxesIndependently
        button.isBordered = false
        button.target = self
        button.action = #selector(openParcel)
        button.setAccessibilityLabel("치킨 상자 열기")
        let window = overlay(frame: frame, level: Self.level.rawValue + 1)
        window.ignoresMouseEvents = false
        window.contentView = button
        window.orderFrontRegardless()
        parcel = window
        return frame
    }

    @objc private func openParcel() {
        guard let parcel, let screen = parcel.screen else { return }
        let visible = screen.visibleFrame
        let size = NSSize(width: 342, height: 126)
        let x = max(visible.minX + 8, min(parcel.frame.midX - size.width / 2, visible.maxX - size.width - 8))
        parcel.orderOut(nil)
        self.parcel = nil
        cardUntil = ProcessInfo.processInfo.systemUptime + 3
        let window = overlay(frame: NSRect(origin: NSPoint(x: x, y: visible.minY + 22), size: size), level: Self.level.rawValue + 1)
        window.contentView = card(size: size)
        window.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { window.orderOut(nil) }
    }

    private func card(size: NSSize) -> NSView {
        func box(_ frame: NSRect, _ color: NSColor, radius: CGFloat) -> NSView {
            let view = NSView(frame: frame)
            view.wantsLayer = true
            view.layer?.backgroundColor = color.cgColor
            view.layer?.cornerRadius = radius
            return view
        }
        func text(_ string: String, _ font: NSFont, _ color: NSColor, _ frame: NSRect) -> NSTextField {
            let label = NSTextField(labelWithString: string)
            label.font = font
            label.textColor = color
            label.frame = frame
            return label
        }
        let card = box(NSRect(origin: .zero, size: size), .white, radius: 19)
        card.layer?.masksToBounds = true
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor(red: 0.82, green: 0.92, blue: 0.88, alpha: 1).cgColor
        card.addSubview(text("할일배달부", .systemFont(ofSize: 11, weight: .semibold), NSColor(white: 0.25, alpha: 1),
                             NSRect(x: 16, y: 97, width: 110, height: 17)))
        let badge = text("시간 됨", .systemFont(ofSize: 11, weight: .semibold), NSColor(red: 0.09, green: 0.36, blue: 0.29, alpha: 1),
                         NSRect(x: size.width - 69, y: 94, width: 53, height: 20))
        badge.alignment = .center
        badge.wantsLayer = true
        badge.layer?.backgroundColor = NSColor(red: 0.84, green: 0.97, blue: 0.92, alpha: 1).cgColor
        badge.layer?.cornerRadius = 7
        card.addSubview(badge)
        card.addSubview(text(Self.clock(arrival), .monospacedDigitSystemFont(ofSize: 19, weight: .semibold),
                             NSColor(white: 0.08, alpha: 1), NSRect(x: 16, y: 62, width: 231, height: 26)))
        card.addSubview(text("이제 마무리하시고 일어나세요.", .systemFont(ofSize: 13, weight: .medium),
                             NSColor(white: 0.18, alpha: 1), NSRect(x: 16, y: 33, width: 231, height: 22)))
        card.addSubview(box(NSRect(x: 16, y: 15, width: size.width - 32, height: 3),
                            NSColor(red: 0.36, green: 0.78, blue: 0.67, alpha: 1), radius: 1.5))
        if let rider = art?.rider {
            let portrait = NSImageView(frame: NSRect(x: 251, y: 24, width: 75, height: 65))
            portrait.image = NSImage(size: NSSize(width: 74, height: 68), flipped: false) { rect in
                rider.draw(in: rect, from: NSRect(x: rider.size.width * 0.21, y: rider.size.height * 0.06,
                                                  width: rider.size.width * 0.6, height: rider.size.height * 0.86),
                           operation: .sourceOver, fraction: 1)
                return true
            }
            card.addSubview(portrait)
        }
        return card
    }

    /// 예: "오후 9시 정각입니다.", "오후 9시 5분입니다."
    private static func clock(_ date: Date) -> String {
        let onTheHour = Calendar.current.component(.minute, from: date) == 0
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = onTheHour ? "a h'시 정각입니다.'" : "a h'시' m'분입니다.'"
        return formatter.string(from: date)
    }

    // MARK: 도구

    private func overlay(frame: NSRect, level: Int) -> NSWindow {
        let window = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.isMovable = false
        window.hidesOnDeactivate = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: level)
        window.collectionBehavior = Self.behavior
        return window
    }

    /// step이 false를 돌려줄 때까지 지난 시간(초)을 넘기며 되풀이해 부른다.
    private func animate(fps: Double = 60, _ step: @escaping @MainActor (TimeInterval) -> Bool) {
        let begin = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1 / fps, repeats: true) { timer in
            let goesOn = MainActor.assumeIsolated { step(ProcessInfo.processInfo.systemUptime - begin) }
            if !goesOn { timer.invalidate() }
        }
        RunLoop.main.add(timer, forMode: .common)
    }

    private func sound(_ name: String, volume: Float) {
        guard withSound else { return }
        if sounds[name] == nil, let url = Self.url(name, "aiff") { sounds[name] = NSSound(contentsOf: url, byReference: false) }
        sounds[name]?.volume = volume
        sounds[name]?.play()
    }

    private static func url(_ name: String, _ type: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: type, subdirectory: "delivery")
    }

    private func loadArt() -> Art? {
        if let art { return art }
        func image(_ name: String) -> NSImage? { Self.url(name, "png").flatMap(NSImage.init(contentsOf:)) }
        guard let rider = image("rider"), let kneel = image("courier-kneel"), let walk = image("courier-short-walk"),
              let sheet = image("chicken-delivery"),
              let motion = Self.url("delivery-motion", "json").flatMap(Motion.init(url:)) else { return nil }
        func picture(_ source: NSImage, _ crop: NSRect, size: NSSize, inset: NSSize = .zero, mirrored: Bool) -> NSImage {
            NSImage(size: size, flipped: false) { rect in
                if mirrored { flipHorizontally(width: size.width) }
                source.draw(in: rect.insetBy(dx: inset.width, dy: inset.height), from: crop, operation: .sourceOver, fraction: 1)
                return true
            }
        }
        // 걷는 그림 한 장에 윗줄은 상자를 든 모습 3개, 아랫줄은 빈손인 모습 3개가 들어 있다.
        func steps(carrying: Bool) -> [NSImage] {
            let w = walk.size.width / 1536, h = walk.size.height / 1024
            return [273.0, 752, 1244].map { center in
                picture(walk, NSRect(x: (center - 215) * w, y: (carrying ? 542 : 30) * h, width: 430 * w, height: 465 * h),
                        size: NSSize(width: 512, height: 512), inset: NSSize(width: 512 * 0.057, height: 512 * 0.025),
                        mirrored: carrying)
            }
        }
        // 상자는 세 칸 중 마지막 칸에 있다. 앉은 그림과 방향이 같도록 뒤집는다.
        let unit = sheet.size.width / 2172
        let boxCrop = NSRect(x: 1663 * unit, y: 252 * unit, width: 311 * unit, height: 226 * unit)
        art = Art(rider: rider,
                  kneel: picture(kneel, NSRect(origin: .zero, size: kneel.size), size: kneel.size, mirrored: true),
                  box: picture(sheet, boxCrop, size: boxCrop.size, mirrored: true),
                  inbound: steps(carrying: true), outbound: steps(carrying: false), motion: motion)
        return art
    }
}

/// 시각마다 적힌 위치와 회전 값. 사이 값은 이어서 계산한다.
private struct Motion {
    private let tracks: [String: [[Double]]]

    init?(url: URL) {
        guard let data = try? Data(contentsOf: url),
              let tracks = try? JSONDecoder().decode([String: [[Double]]].self, from: data) else { return nil }
        let needed = ["Peppermint.translation": 2, "RearWheel.rotation": 5]
        guard needed.allSatisfy({ name, columns in
            guard let keys = tracks[name] else { return false }
            return keys.count > 1 && keys.allSatisfy { $0.count >= columns }
        }) else { return nil }
        self.tracks = tracks
    }

    func value(_ name: String, _ component: Int, at t: Double) -> Double {
        let keys = tracks[name]!
        var low = 0, high = keys.count - 1
        while high - low > 1 {
            let middle = (low + high) / 2
            if keys[middle][0] <= t { low = middle } else { high = middle }
        }
        let a = keys[low], b = keys[high], span = b[0] - a[0]
        let mix = span > 0 ? min(1, max(0, (t - a[0]) / span)) : 0
        return a[component + 1] * (1 - mix) + b[component + 1] * mix
    }

    /// from~to 구간에서 얼마나 움직였는지 0~1로 돌려준다.
    func progress(_ name: String, from: Double, to: Double, at fraction: Double) -> Double {
        let a = value(name, 0, at: from), b = value(name, 0, at: to)
        return min(1, max(0, (value(name, 0, at: from + (to - from) * fraction) - a) / (b - a)))
    }
}

private final class ParcelButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private func flipHorizontally(width: CGFloat) {
    let transform = NSAffineTransform()
    transform.translateX(by: width, yBy: 0)
    transform.scaleX(by: -1, yBy: 1)
    transform.concat()
}

private func drawStar(_ center: NSPoint, radius: CGFloat, _ color: NSColor) {
    let star = NSBezierPath()
    for corner in 0..<8 {
        let angle = Double(corner) * .pi / 4, r = corner % 2 == 1 ? radius * 0.3 : radius
        let point = NSPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
        corner == 0 ? star.move(to: point) : star.line(to: point)
    }
    star.close()
    color.setFill()
    star.fill()
}

/// 오토바이 그림에 바퀴 자국과 반짝이를 더한다.
private final class RiderView: NSImageView {
    var wheelAngle = 0.0
    var travelTime = 0.0

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let scale = bounds.width / 1536 // 바퀴 위치는 원래 그림 크기를 기준으로 쟀다.
        for wheel in [NSPoint(x: 506, y: 206), NSPoint(x: 1095, y: 209)] {
            for mark in 0..<18 {
                let angle = Double(mark) * 2 * .pi / 18 - wheelAngle
                let opacity = max(0, -sin(angle) - 0.22) * 0.32
                guard opacity > 0 else { continue }
                let tread = NSBezierPath()
                tread.move(to: NSPoint(x: (wheel.x + 116 * cos(angle)) * scale, y: (wheel.y + 116 * sin(angle)) * scale))
                tread.line(to: NSPoint(x: (wheel.x + 122 * cos(angle + 0.03)) * scale, y: (wheel.y + 122 * sin(angle + 0.03)) * scale))
                tread.lineWidth = max(0.6, scale * 3)
                NSColor(white: 0.76, alpha: opacity).setStroke()
                tread.stroke()
            }
        }
        for i in 0..<12 {
            let n = Double(i), phase = (travelTime * 1.25 + n * 0.618).truncatingRemainder(dividingBy: 1)
            let point = NSPoint(x: bounds.width * (0.23 - phase * 0.21),
                                y: bounds.height * (0.34 + 0.16 * sin(n * 2.4) + 0.13 * phase))
            let color = i % 2 == 1 ? NSColor.systemMint : .systemYellow
            drawStar(point, radius: 2 + Double(i % 4) * (1 - phase), color.withAlphaComponent(sin(phase * .pi) * 0.88))
        }
    }
}

/// 배달원이 올 때 화면에 흩날리는 작은 반짝이
private final class SnowView: NSView {
    static let duration = 7.4
    var elapsed = 0.0

    override func draw(_ dirtyRect: NSRect) {
        let fade = min(1, elapsed / 0.55, (Self.duration - elapsed) / 0.85)
        guard fade > 0 else { return }
        for i in 0..<56 {
            let n = Double(i), size = 1.3 + Double(i % 5) * 0.47, speed = 16 + Double(i % 9) * 4
            let x = 12 + (n * 0.618034).truncatingRemainder(dividingBy: 1) * (bounds.width - 24) + 11 * sin(elapsed * 0.8 + n)
            let fallen = (n * 0.414214).truncatingRemainder(dividingBy: 1) * bounds.height + speed * elapsed
            let y = bounds.height + 8 - fallen.truncatingRemainder(dividingBy: bounds.height + 16)
            let dot = NSRect(x: x - size, y: y - size, width: 2 * size, height: 2 * size)
            NSColor.black.withAlphaComponent(0.12 * fade).setFill()
            NSBezierPath(ovalIn: dot.insetBy(dx: -1, dy: -1)).fill()
            let color = i % 3 == 0 ? NSColor.systemMint : .white
            if i % 6 == 0 {
                drawStar(NSPoint(x: x, y: y), radius: size + 1.5, color.withAlphaComponent(0.72 * fade))
            } else {
                color.withAlphaComponent((0.38 + Double(i % 5) * 0.085) * fade).setFill()
                NSBezierPath(ovalIn: dot).fill()
            }
        }
    }
}

/// 상자를 내려놓을 때 튀는 반짝이
private final class SparkView: NSView {
    var progress = 0.0

    override func draw(_ dirtyRect: NSRect) {
        let colors = [NSColor.systemMint, .systemYellow, .systemOrange]
        for i in 0..<13 {
            let angle = 0.18 + Double(i) * 2.78 / 12, distance = progress * (48 + Double(i % 4) * 14)
            let center = NSPoint(x: bounds.midX + cos(angle) * distance,
                                 y: 22 + sin(angle) * distance - 17 * progress * progress)
            drawStar(center, radius: 3 + Double(i % 3), colors[i % 3].withAlphaComponent(1 - progress))
        }
    }
}
