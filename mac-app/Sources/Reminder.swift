import Foundation

/// 할 일 하나. 화면이나 알림과 상관없는 계산만 이 파일에 둔다.
struct Reminder: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var dueAt: Date
    var createdAt: Date
    var doneAt: Date?
    /// 몇 분 전에 알릴지. 이 값이 없던 때 저장한 할 일은 기본값을 쓴다.
    var alertMinutes: Set<Int>?

    /// 처음 정한 시간. 시간을 한 번도 바꾸지 않았으면 비어 있다.
    var originalDueAt: Date?
    var changeCount: Int?
    /// 시간이 지난 뒤 끝내지 않고 지운 때. 이름은 지우고 기록 계산에 쓸 시각만 남긴다.
    var deletedAt: Date?

    var alerts: Set<Int> { alertMinutes ?? AlertPlan.defaultMinutes }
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
    static let defaultMinutes: Set<Int> = [15, 10, 5, 0]

    /// PRD '지킬 것' 2번: 고른 때에 한 번씩만 알리고, 정한 시간 뒤에는 알리지 않는다.
    static let steps: [(minutesBefore: Int, message: String)] = [
        (30, "자, 슬슬 준비하세요. 30분 남았습니다."),
        (20, "슬슬 마무리하세요. 20분 남았습니다."),
        (15, "슬슬 준비하세요. 15분 남았습니다."),
        (10, "10분 전입니다. 슬슬 마무리하세요."),
        (5, "5분 전입니다. 지금 끝내셔도 됩니다."),
        (0, "시간이 됐습니다. 하던 일은 잠시 멈춰주세요"),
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
    }

    /// 앞으로 울릴 알림만 돌려준다. 끝낸 일이나 이미 지난 알림은 빠진다.
    static func upcoming(for reminder: Reminder, now: Date) -> [PlannedAlert] {
        guard reminder.isOpen else { return [] }
        return zip(ids(for: reminder), steps).compactMap { id, step in
            let fireAt = reminder.dueAt.addingTimeInterval(-Double(step.minutesBefore) * 60)
            guard reminder.alerts.contains(step.minutesBefore), fireAt > now else { return nil }
            return PlannedAlert(id: id, minutesBefore: step.minutesBefore, fireAt: fireAt, message: step.message)
        }
    }

    /// 지난 확인 뒤로 시간이 된 알림을 음성으로 읽을 문장으로 바꾼다.
    /// Mac이 잠들었다 깨면 남은 시간이 틀리므로, 30초 넘게 지난 알림은 읽지 않는다.
    static func spoken(for reminders: [Reminder], after last: Date, through now: Date) -> [String] {
        reminders.flatMap { reminder in
            upcoming(for: reminder, now: last)
                .filter { $0.fireAt <= now && now.timeIntervalSince($0.fireAt) <= 30 }
                .map { "\(reminder.title). \($0.message)" }
        }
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

enum MenuBarText {
    /// 글자가 길면 메뉴바가 꽉 찼을 때 macOS가 아이콘째 숨기므로, 할 일 이름 없이 큰 단위 하나만 쓴다.
    /// 예: "12분", "2시간"(2시간 이상 3시간 미만), "3일"
    static func text(for reminders: [Reminder], now: Date) -> String? {
        let open = reminders.filter(\.isOpen).sorted { $0.dueAt < $1.dueAt }
        let next = open.first { $0.dueAt > now }
        let left = next.map { DueTime.minutesLeft(until: $0.dueAt, now: now) }
        // 곧 할 일이 먼저, 그다음 방금 시간이 된 일(10분 동안), 마지막이 아직 먼 할 일이다.
        if let next, let left, left <= next.alerts.max() ?? 0 { return short(left) }
        if open.contains(where: { $0.dueAt <= now && now.timeIntervalSince($0.dueAt) < 600 }) { return "지금" }
        return left.map(short)
    }

    private static func short(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes)분" : minutes < 1440 ? "\(minutes / 60)시간" : "\(minutes / 1440)일"
    }
}
