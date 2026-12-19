import SwiftUI

/// 앱 창 맨 위에서 가장 가까운 할 일을 배달 현황처럼 보여 준다. 할 일이 없으면 "예약 없음"을 보여 준다.
struct DeliveryCard: View {
    let reminder: Reminder?
    let now: Date
    /// 알림으로 띄울 때만 보여 주는 문구
    var message: String?

    private var stage: DeliveryStage { reminder.map { .of($0.dueAt, now: now) } ?? .waiting }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                CardHeader()
                // 날짜까지 붙어 길어질 때만 작은 글씨를 쓴다.
                ViewThatFits(in: .horizontal) {
                    title(size: 21)
                    title(size: 17)
                }
                Text(detail).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
            }
            if let message {
                Text(message).font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
            }
            DeliveryRoad(stage: reminder == nil ? nil : stage)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func title(size: CGFloat) -> some View {
        Text(reminder.map(headline) ?? "예약 없음")
            .font(.system(size: size, weight: .bold).monospacedDigit())
            .lineLimit(1)
    }

    /// 예: "12분 남음 · 빨래 널기". 이름이 길면 이름만 줄어든다.
    private var detail: String {
        guard let reminder else { return "할일을 배달받을 시각을 정해 주세요." }
        return "\(DueTime.status(of: reminder.dueAt, now: now)) · \(reminder.title)"
    }

    /// 예: "오후 9:00 도착 예정", "내일 오후 9:00 도착 예정", "오후 9:00 도착했어요"
    private func headline(_ reminder: Reminder) -> String {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "a h:mm"
        var time = formatter.string(from: reminder.dueAt)
        if stage == .arrived { return "\(time) 도착했어요" }
        if !calendar.isDate(reminder.dueAt, inSameDayAs: now) {
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: now).map { calendar.isDate(reminder.dueAt, inSameDayAs: $0) } ?? false
            formatter.dateFormat = "M/d"
            time = "\(tomorrow ? "내일" : formatter.string(from: reminder.dueAt)) \(time)"
        }
        return "\(time) 도착 예정"
    }
}

/// 아이콘과 앱 이름. 배달 현황과 카드의 첫 줄에 쓴다.
struct CardHeader: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(nsImage: MenuBarIcon.badge).accessibilityHidden(true)
            Text("할일배달부").font(.system(size: 13, weight: .bold))
        }
    }
}

/// 배달원이 달리는 길. 지나온 만큼 색이 차고, 배달원은 지금 단계의 점 위에 있다.
/// stage가 없으면 할 일이 없는 것이므로 빈 길에 배달원만 세워 둔다.
struct DeliveryRoad: View {
    let stage: DeliveryStage?

    private static let mint = Color(nsColor: MenuBarIcon.mint)
    private static let rider = image("rider")
    private static let dropOff = image("courier-kneel")
    /// 배달원이 길 밖으로 나가지 않도록 첫 점과 끝 점을 안쪽으로 들인다.
    private static let inset: CGFloat = 36
    private static let lineY: CGFloat = 62

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let here = x(stage ?? .waiting, width: width)
            ZStack(alignment: .topLeading) {
                Capsule().fill(.primary.opacity(0.15)).frame(width: width, height: 3).position(x: width / 2, y: Self.lineY)
                if let stage {
                    let filled = stage == .arrived ? width : here
                    Capsule().fill(Self.mint).frame(width: filled, height: 3).position(x: filled / 2, y: Self.lineY)
                    ForEach(DeliveryStage.allCases, id: \.self) { step in
                        dot(reached: step.rawValue <= stage.rawValue).position(x: x(step, width: width), y: Self.lineY)
                        Text(step.label)
                            .font(.system(size: 10, weight: step == stage ? .bold : .regular))
                            .foregroundStyle(step == stage ? .primary : .secondary)
                            .fixedSize()
                            .position(x: x(step, width: width), y: Self.lineY + 15)
                    }
                }
                courier.position(x: here, y: Self.lineY - 30.5)
            }
        }
        .frame(height: stage == nil ? Self.lineY + 4 : Self.lineY + 22)
        .accessibilityElement()
        .accessibilityLabel(stage?.label ?? "")
        .accessibilityHidden(stage == nil)
    }

    private func x(_ step: DeliveryStage, width: CGFloat) -> CGFloat {
        Self.inset + (width - Self.inset * 2) * CGFloat(step.rawValue) / CGFloat(DeliveryStage.allCases.count - 1)
    }

    /// 아직 오지 않은 단계는 속이 빈 점으로 그린다. 길이 비치지 않게 바탕색으로 속을 채운다.
    private func dot(reached: Bool) -> some View {
        Group {
            if reached {
                Circle().fill(Self.mint)
            } else {
                Circle().fill(Color(nsColor: .windowBackgroundColor))
                    .overlay(Circle().strokeBorder(.primary.opacity(0.25), lineWidth: 2))
            }
        }
        .frame(width: 9, height: 9)
    }

    @ViewBuilder private var courier: some View {
        if let picture = stage == .arrived ? Self.dropOff : Self.rider {
            Image(nsImage: picture).resizable().frame(width: 102, height: 68)
        }
    }

    private static func image(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "delivery").flatMap(NSImage.init(contentsOf:))
    }
}

/// 배달원이 놓고 간 상자를 누르면 보이는 카드. 미리 보기인데 다음 일정이 없으면 message 없이 시간만 보여 준다.
struct ParcelCard: View {
    let title: String
    let message: String?

    static func view(title: String, message: String?) -> NSView {
        NSHostingView(rootView: ParcelCard(title: title, message: message).frame(width: 340))
    }

    /// 미리 보기에서 다음 일정을 보여 줄 때
    static func view(next: Reminder) -> NSView {
        NSHostingView(rootView: DeliveryCard(reminder: next, now: Date()).modifier(FloatingCard()).frame(width: 340))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                CardHeader()
                Text(title).font(.system(size: 21, weight: .bold).monospacedDigit()).lineLimit(1)
            }
            if let message {
                Text(message).font(.system(size: 13, weight: .medium))
                DeliveryRoad(stage: .arrived)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(FloatingCard())
        .accessibilityElement(children: .combine)
    }
}

/// 화면 위에 뜨는 카드의 바탕
struct FloatingCard: ViewModifier {
    static let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(Color(nsColor: .windowBackgroundColor), in: Self.shape)
            .overlay(Self.shape.strokeBorder(.primary.opacity(0.12)))
    }
}

extension View {
    /// 앱 창 안에서 내용을 묶는 옅은 칸
    func panel() -> some View {
        padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}
