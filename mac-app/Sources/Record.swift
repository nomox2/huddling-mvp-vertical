import Foundation

/// "기록 복사"에 쓰는 숫자. 할 일 이름은 넣지 않는다. (docs/decisions.md 5, 8, 9번)
struct Record: Equatable {
    var onTime = 0, onTimeTotal = 0
    var rightAway = 0, rightAwayTotal = 0
    var addedWithinWeek: Int?
    var changes = 0

    init(reminders: [Reminder], now: Date) {
        for reminder in reminders {
            let due = reminder.firstDueAt // 시간을 바꿔도 처음 정한 시간으로 센다.
            changes += reminder.changeCount ?? 0

            // 제시간 처리율: 끝냈거나, 처음 시간에서 10분이 지나 결과가 정해진 것만 센다.
            if reminder.doneAt != nil || reminder.deletedAt != nil || now > due.addingTimeInterval(600) {
                onTimeTotal += 1
                if let done = reminder.doneAt, done <= due.addingTimeInterval(600) { onTime += 1 }
            }

            // 정한 시간에 바로: 정시 알림을 고르고, 그 전에 끝내지 않은 것만 센다.
            guard reminder.alerts.contains(0) else { continue }
            if let done = reminder.doneAt {
                guard done >= due else { continue }
                rightAwayTotal += 1
                if done <= due.addingTimeInterval(300) { rightAway += 1 }
            } else if reminder.deletedAt != nil || now > due.addingTimeInterval(300) {
                rightAwayTotal += 1
            }
        }
        if let first = reminders.compactMap(\.doneAt).min() {
            let week = first.addingTimeInterval(7 * 86400)
            addedWithinWeek = reminders.filter { $0.createdAt > first && $0.createdAt <= week }.count
        }
    }

    var text: String {
        """
        리마인더 Vertical 기록
        제시간 처리율: \(Self.rate(onTime, onTimeTotal))
        정한 시간 뒤 5분 안에 끝냄: \(Self.rate(rightAway, rightAwayTotal))
        첫 할 일을 끝낸 뒤 7일 안에 더 적은 할 일: \(addedWithinWeek.map { "\($0)개" } ?? "아직 없음")
        시간을 바꾼 횟수: \(changes)번
        """
    }

    private static func rate(_ count: Int, _ total: Int) -> String {
        total == 0 ? "아직 없음" : "\(Int((Double(count) / Double(total) * 100).rounded()))% (\(total)개 중 \(count)개)"
    }
}
