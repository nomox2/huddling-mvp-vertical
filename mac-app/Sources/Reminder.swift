import Foundation

/// 할 일 하나. 화면이나 알림과 상관없는 계산만 이 파일에 둔다.
struct Reminder: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var dueAt: Date
    var createdAt: Date
    var doneAt: Date?
    /// 몇 분 전에 알릴지. 이 값이 없던 때 저장한 할 일은 그때의 기본값을 쓴다.
    var alertMinutes: Set<Int>?

    /// 처음 정한 시간. 시간을 한 번도 바꾸지 않았으면 비어 있다.
    var originalDueAt: Date?
    var changeCount: Int?
    /// 시간이 지난 뒤 끝내지 않고 지운 때. 이름은 지우고 기록 계산에 쓸 시각만 남긴다.
    var deletedAt: Date?

    var alerts: Set<Int> { alertMinutes ?? AlertPlan.legacyMinutes }
    var firstDueAt: Date { originalDueAt ?? dueAt }
    var isOpen: Bool { doneAt == nil && deletedAt == nil }

    mutating func reschedule(to newDue: Date) {
        guard newDue != dueAt else { return }
        originalDueAt = firstDueAt
        changeCount = (changeCount ?? 0) + 1
        dueAt = newDue
    }
}

struct PlannedAlert: Equatable {
    let id: String
    let minutesBefore: Int
    let fireAt: Date
    let message: String
}

enum AlertPlan {
    /// 앱을 처음 쓸 때 체크돼 있는 알림.
    static let defaultMinutes: Set<Int> = [30, 15, 10, 5, 0]
    /// 알림을 고를 수 없던 때 저장한 할 일의 알림. 기본값이 바뀌어도 그대로 둔다.
    static let legacyMinutes: Set<Int> = [15, 10, 5, 0]

    /// PRD '지킬 것' 2번: 고른 때에 한 번씩만 알린다.
    static let steps: [(minutesBefore: Int, message: String)] = [
        (30, "슬슬 준비하세요. 30분 남았습니다."),
        (20, "슬슬 마무리하세요. 20분 남았습니다."),
        (15, "슬슬 준비하세요. 15분 남았습니다."),
        (10, "10분 전입니다. 슬슬 마무리하세요."),
        (5, "5분 전입니다. 지금 마무리하셔도 됩니다."),
        (0, "시간이 됐습니다. 하던 일은 잠시 멈춰주세요"),
    ]

    /// 정한 시간이 지나도 끝내지 않은 일에 한 번씩만 더 알린다. 고르는 알림이 아니라서 화면의 체크 목록에는 없다.
    static let lateSteps: [(minutesLate: Int, message: String)] = [
        (5, "조금 늦어지고 있습니다. 더 늦기전에 마무리해주세요."),
        (10, "10분 늦어졌습니다. 이제는 더 이상 알림이 울리지 않습니다."),
    ]

    static func label(_ minutesBefore: Int) -> String {
        minutesBefore == 0 ? "정시" : "\(minutesBefore)분 전"
    }

    /// 예: "15분 전, 5분 전, 정시"
    static func labels(_ minutes: some Sequence<Int>) -> String {
        minutes.sorted(by: >).map(label).joined(separator: ", ")
    }

    static func ids(for reminder: Reminder) -> [String] {
        steps.map { "\(reminder.id.uuidString)-\($0.minutesBefore)" }
            + lateSteps.map { lateID(for: reminder, $0.minutesLate) }
    }

    private static func lateID(for reminder: Reminder, _ minutesLate: Int) -> String {
        "\(reminder.id.uuidString)-late-\(minutesLate)"
    }

    /// 앞으로 울릴 '늦었어요' 알림. 끝내거나 지운 일은 빠지고, 시간을 바꾸면 새 시간을 기준으로 한다.
    static func late(for reminder: Reminder, now: Date) -> [PlannedAlert] {
        guard reminder.isOpen else { return [] }
        return lateSteps.compactMap { step in
            let fireAt = reminder.dueAt.addingTimeInterval(Double(step.minutesLate) * 60)
            guard fireAt > now else { return nil }
            return PlannedAlert(id: lateID(for: reminder, step.minutesLate), minutesBefore: -step.minutesLate,
                                fireAt: fireAt, message: step.message)
        }
    }

    /// 고른 알림 중 앞으로 울릴 것만 돌려준다. 끝낸 일이나 이미 지난 알림은 빠진다.
    static func upcoming(for reminder: Reminder, now: Date) -> [PlannedAlert] {
        guard reminder.isOpen else { return [] }
        return zip(ids(for: reminder), steps).compactMap { id, step in
            let fireAt = reminder.dueAt.addingTimeInterval(-Double(step.minutesBefore) * 60)
            guard reminder.alerts.contains(step.minutesBefore), fireAt > now else { return nil }
            return PlannedAlert(id: id, minutesBefore: step.minutesBefore, fireAt: fireAt, message: step.message)
        }
    }

    /// 지난 확인 뒤로 시간이 된 알림. 카드로 띄우고 음성으로 읽는다.
    /// Mac이 잠들었다 깨면 남은 시간이 틀리므로, 30초 넘게 지난 알림은 빼고 Mac 기본 알림에 맡긴다.
    static func due(for reminders: [Reminder], after last: Date, through now: Date) -> [(reminder: Reminder, alert: PlannedAlert)] {
        reminders.flatMap { reminder in
            (upcoming(for: reminder, now: last) + late(for: reminder, now: last))
                .filter { $0.fireAt <= now && now.timeIntervalSince($0.fireAt) <= 30 }
                .map { (reminder, $0) }
        }
    }

    static func spoken(for reminders: [Reminder], after last: Date, through now: Date) -> [String] {
        due(for: reminders, after: last, through: now).map { "\($0.reminder.title). \($0.alert.message)" }
    }

    /// Mac 기본 알림은 이만큼 늦게 예약한다. 앱이 켜져 있으면 그 전에 카드를 띄우고 기본 알림은 취소한다.
    static let systemDelay: TimeInterval = 3

    /// 지난 확인 뒤로 정한 시간이 된 할 일의 시간. 배달원이 이때 나온다. 정시 알림을 고른 할 일만 해당한다.
    static func arrival(for reminders: [Reminder], after last: Date, through now: Date) -> Date? {
        reminders.filter { $0.isOpen && $0.alerts.contains(0) }.map(\.dueAt)
            .first { $0 > last && $0 <= now && now.timeIntervalSince($0) <= 30 }
    }

    /// 정시 전 카운트다운. "10초 남았습니다"를 말하는 동안 숫자가 겹치지 않게 5부터 센다.
    static let countdown: [(secondsBefore: Int, message: String)] = [
        (10, "10초 남았습니다."), (5, "오"), (4, "사"), (3, "삼"), (2, "이"), (1, "일"),
    ]

    /// 지난 확인 뒤로 시간이 된 카운트다운 말. 정시 알림을 고른 할 일만 세고, 여러 개가 겹쳐도 한 번만 센다.
    /// 1.5초 넘게 늦은 숫자는 틀린 말이 되므로 읽지 않는다.
    static func countdownWord(for reminders: [Reminder], after last: Date, through now: Date) -> String? {
        let dues = reminders.filter { $0.isOpen && $0.alerts.contains(0) }.map(\.dueAt)
        return countdown.last { step in
            dues.contains { due in
                let at = due.addingTimeInterval(-Double(step.secondsBefore))
                return at > last && at <= now && now.timeIntervalSince(at) <= 1.5
            }
        }?.message
    }
}

enum DueTime {
    /// 고른 날짜와 시각에서 초를 뗀다. 수정할 때 시각을 바꾸지 않았으면 원래 시간을 그대로 쓴다.
    static func picked(_ date: Date, original: Date? = nil, calendar: Calendar = .current) -> Date {
        let minute = calendar.dateInterval(of: .minute, for: date)?.start ?? date
        if let original, calendar.isDate(original, equalTo: minute, toGranularity: .minute) { return original }
        return minute
    }

    static func minutesLeft(until due: Date, now: Date) -> Int {
        max(0, Int((due.timeIntervalSince(now) / 60).rounded(.up)))
    }

    /// 예: "12분", "2시간 5분", "3일 4시간"
    static func length(minutes: Int) -> String {
        let (big, small): (String, String)
        switch minutes {
        case ..<60: return "\(minutes)분"
        case ..<1440: (big, small) = ("\(minutes / 60)시간", minutes % 60 == 0 ? "" : " \(minutes % 60)분")
        default: (big, small) = ("\(minutes / 1440)일", minutes % 1440 < 60 ? "" : " \(minutes % 1440 / 60)시간")
        }
        return big + small
    }

    static func status(of due: Date, now: Date) -> String {
        if due > now { return "\(length(minutes: minutesLeft(until: due, now: now))) 남음" }
        let passed = Int(now.timeIntervalSince(due) / 60)
        return passed == 0 ? "할 시간이에요" : "\(length(minutes: passed)) 지남"
    }
}

/// 앱 창의 카드에 보이는 배달 단계. 값은 막대에서 채워지는 점의 순서다.
enum DeliveryStage: Int, CaseIterable {
    case waiting, preparing, arriving, arrived

    var label: String {
        switch self {
        case .waiting: "예정"
        case .preparing: "준비하기"
        case .arriving: "곧 도착"
        case .arrived: "도착"
        }
    }

    static func of(_ due: Date, now: Date) -> DeliveryStage {
        if due <= now { return .arrived }
        switch DueTime.minutesLeft(until: due, now: now) {
        case ...5: return .arriving
        case ...15: return .preparing
        default: return .waiting
        }
    }
}

enum MenuBarText {
    /// 글자가 길면 메뉴바가 꽉 찼을 때 macOS가 아이콘째 숨기므로, 할 일 이름 없이 큰 단위 하나만 쓴다.
    /// 예: "12분", "2시간"(2시간 이상 3시간 미만), "3일"
    static func text(for reminders: [Reminder], now: Date) -> String? {
        status(for: reminders, now: now)?.text
    }

    /// 글자와 막대가 찬 정도. 막대는 할 일을 적은 때 0에서 시작해 정한 시간에 1이 된다.
    static func status(for reminders: [Reminder], now: Date) -> (text: String, progress: Double)? {
        guard let focus = focus(for: reminders, now: now) else { return nil }
        if focus.dueAt <= now { return ("지금", 1) }
        return (short(DueTime.minutesLeft(until: focus.dueAt, now: now)), progress(of: focus, now: now))
    }

    /// 메뉴바와 앱 창의 카드가 보여 줄 할 일 하나.
    /// 곧 할 일이 먼저, 그다음 방금 시간이 된 일(10분 동안), 마지막이 아직 먼 할 일이다.
    static func focus(for reminders: [Reminder], now: Date) -> Reminder? {
        let open = reminders.filter(\.isOpen).sorted { $0.dueAt < $1.dueAt }
        let next = open.first { $0.dueAt > now }
        if let next, DueTime.minutesLeft(until: next.dueAt, now: now) <= next.alerts.max() ?? 0 { return next }
        return open.last { $0.dueAt <= now && now.timeIntervalSince($0.dueAt) < 600 } ?? next
    }

    private static func progress(of reminder: Reminder, now: Date) -> Double {
        let total = reminder.dueAt.timeIntervalSince(reminder.createdAt)
        guard total > 0 else { return 1 }
        return min(1, max(0, now.timeIntervalSince(reminder.createdAt) / total))
    }

    private static func short(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes)분" : minutes < 1440 ? "\(minutes / 60)시간" : "\(minutes / 1440)일"
    }
}
