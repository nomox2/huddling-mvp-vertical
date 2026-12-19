import SwiftUI

/// 앱 창 맨 위에서 가장 가까운 할 일을 배달 현황처럼 보여 준다. 할 일이 없으면 "예약 없음"을 보여 준다.
struct DeliveryCard: View {
    let reminder: Reminder?
    let now: Date
    /// 알림으로 띄울 때만 보여 주는 문구
    var message: String?

    private static let mint = Color(nsColor: MenuBarIcon.mint)
    private static let rider = image("rider")
    private static let dropOff = image("courier-kneel")

    private var stage: DeliveryStage { reminder.map { .of($0.dueAt, now: now) } ?? .waiting }
    private var picture: NSImage? { stage == .arrived ? Self.dropOff : Self.rider }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(nsImage: MenuBarIcon.badge).accessibilityHidden(true)
                Text("할일배달부").font(.system(size: 13, weight: .bold))
                Spacer()
                if reminder != nil { Text(stage.label).font(.system(size: 13, weight: .semibold)) }
            }
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    // 날짜까지 붙어 길어질 때만 작은 글씨를 쓴다.
                    ViewThatFits(in: .horizontal) {
                        title(size: 21)
                        title(size: 17)
                    }
                    Text(detail).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let picture {
                    Image(nsImage: picture).resizable().scaledToFit()
                        .scaleEffect(1.2) // 그림 둘레의 빈 곳만큼 키운다.
                        .frame(width: 96, height: 64)
                        .accessibilityHidden(true)
                }
            }
            if let message {
                Text(message).font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
            }
            if reminder != nil { track }
        }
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

    /// 지나온 단계까지 색이 찬 막대와 점 4개
    private var track: some View {
        HStack(spacing: 0) {
            ForEach(DeliveryStage.allCases, id: \.self) { step in
                let reached = step.rawValue <= stage.rawValue
                if step != .waiting {
                    Rectangle().fill(reached ? AnyShapeStyle(Self.mint) : AnyShapeStyle(.primary.opacity(0.15))).frame(height: 3)
                }
                // 아직 오지 않은 단계는 속이 빈 점으로 그린다.
                Group {
                    if reached { Circle().fill(Self.mint) } else { Circle().strokeBorder(.primary.opacity(0.25), lineWidth: 2) }
                }
                .frame(width: 9, height: 9)
            }
        }
        .accessibilityHidden(true)
    }

    private static func image(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "delivery").flatMap(NSImage.init(contentsOf:))
    }
}
