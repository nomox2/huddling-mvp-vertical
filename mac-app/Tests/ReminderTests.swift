import Foundation

@main
struct ReminderTests {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        func at(_ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
        }
        func check(_ ok: Bool, _ name: String) {
            print(ok ? "통과  \(name)" : "실패  \(name)")
            if !ok { exit(1) }
        }

        var medicine = Reminder(title: "강아지 약", dueAt: at(12, 21, 0), createdAt: at(12, 20, 0))
        let all = AlertPlan.upcoming(for: medicine, now: at(12, 20, 0))
        check(all.map(\.fireAt) == [at(12, 20, 45), at(12, 20, 50), at(12, 20, 55), at(12, 21, 0)],
              "알림을 고를 수 없던 때 저장한 할 일은 15·10·5분 전과 정시, 모두 4번")
        var fresh = medicine
        fresh.alertMinutes = AlertPlan.defaultMinutes
        check(AlertPlan.upcoming(for: fresh, now: at(12, 20, 0)).map(\.fireAt) == [at(12, 20, 30)] + all.map(\.fireAt), "새 할 일의 기본 알림은 30분 전부터, 모두 5번")
        var picked = medicine
        picked.alertMinutes = [30, 0]
        check(AlertPlan.upcoming(for: picked, now: at(12, 20, 0)).map(\.fireAt) == [at(12, 20, 30), at(12, 21, 0)], "고른 때에만 알림 (30분 전, 정시)")
        check(MenuBarText.text(for: [picked], now: at(12, 20, 30)) == "30분", "30분 전을 고르면 메뉴바도 30분 전부터 표시")
        picked.alertMinutes = [20, 0]
        check(AlertPlan.upcoming(for: picked, now: at(12, 20, 0)).map(\.fireAt) == [at(12, 20, 40), at(12, 21, 0)], "20분 전을 고르면 20분 전에 알림")
        check(AlertPlan.spoken(for: [picked], after: at(12, 20, 39, 59), through: at(12, 20, 40)) == ["강아지 약. 슬슬 마무리하세요. 20분 남았습니다."], "20분 전 문구를 읽음")
        picked.alertMinutes = [30]
        check(AlertPlan.upcoming(for: picked, now: at(12, 20, 50)).isEmpty, "고른 알림이 모두 지났으면 울릴 알림 없음")
        let old = #"{"id":"B9FB1985-8DEA-4610-A71C-BB2F2EBEE6DF","title":"옛 할 일","dueAt":1,"createdAt":0}"#
        check((try? JSONDecoder().decode(Reminder.self, from: Data(old.utf8)))?.alerts == [15, 10, 5, 0], "전에 저장한 할 일도 읽을 수 있음")
        check(Set(all.map(\.id)).count == 4, "알림 4개의 id가 서로 다름")
        check(AlertPlan.upcoming(for: medicine, now: at(12, 20, 52)).count == 2, "이미 지난 예고는 예약하지 않음")
        check(AlertPlan.upcoming(for: medicine, now: at(12, 21, 0)).isEmpty, "정한 시간 뒤에는 고른 알림이 남지 않음")
        check(AlertPlan.late(for: medicine, now: at(12, 20, 0)).map(\.fireAt) == [at(12, 21, 5), at(12, 21, 10)], "늦으면 5분, 10분 뒤에 한 번씩 알림")
        check(AlertPlan.late(for: medicine, now: at(12, 21, 10)).isEmpty, "10분이 지나면 더 알리지 않음")
        check(Set(AlertPlan.ids(for: medicine)).isSuperset(of: AlertPlan.late(for: medicine, now: at(12, 20, 0)).map(\.id)), "끝내면 늦음 알림도 함께 취소됨")
        check(Set(AlertPlan.ids(for: medicine)).count == 8, "알림 id가 모두 서로 다름")
        check(AlertPlan.spoken(for: [medicine], after: at(12, 21, 4, 59), through: at(12, 21, 5)) == ["강아지 약. 조금 늦어지고 있습니다. 더 늦기전에 마무리해주세요."], "5분 늦은 문구를 읽음")
        check(AlertPlan.spoken(for: [medicine], after: at(12, 21, 9, 59), through: at(12, 21, 10)) == ["강아지 약. 10분 늦어졌습니다. 이제는 더 이상 알림이 울리지 않습니다."], "10분 늦은 문구를 읽음")
        var postponed = medicine
        postponed.reschedule(to: at(12, 22, 0))
        check(AlertPlan.late(for: postponed, now: at(12, 21, 2)).map(\.fireAt) == [at(12, 22, 5), at(12, 22, 10)], "시간을 바꾸면 새 시간 기준으로 늦음을 알림")

        check(MenuBarText.text(for: [medicine], now: at(12, 20, 14)) == "46분", "예고 전에도 남은 시간 표시")
        check(MenuBarText.text(for: [medicine], now: at(12, 18, 30)) == "2시간", "메뉴바는 큰 단위 하나만 표시")
        check(MenuBarText.text(for: [medicine], now: at(10, 20, 0)) == "2일", "하루 넘게 남으면 일로 표시")
        check(MenuBarText.text(for: [medicine], now: at(12, 21, 10)) == nil, "정한 시간에서 10분이 지나면 조용히 사라짐")
        check(MenuBarText.text(for: [medicine], now: at(12, 20, 45)) == "15분", "15분 전부터 남은 시간 표시")
        check(MenuBarText.text(for: [medicine], now: at(12, 20, 59, 30)) == "1분", "남은 초는 올림")
        check(MenuBarText.text(for: [medicine], now: at(12, 21, 0)) == "지금", "정한 시간 표시")
        let laundry = Reminder(title: "세탁기", dueAt: at(12, 21, 10), createdAt: at(12, 20, 0))
        check(MenuBarText.focus(for: [medicine, laundry], now: at(12, 21, 5)) == laundry, "카드도 메뉴바와 같은 할 일을 보여 줌")
        check(MenuBarText.focus(for: [medicine], now: at(12, 21, 10)) == nil, "10분이 지나면 카드도 사라짐")
        check(DeliveryStage.of(medicine.dueAt, now: at(12, 20, 44)) == .waiting, "15분보다 많이 남으면 예정")
        check(DeliveryStage.of(medicine.dueAt, now: at(12, 20, 45)) == .preparing, "15분 전부터 준비하기")
        check(DeliveryStage.of(medicine.dueAt, now: at(12, 20, 55)) == .arriving, "5분 전부터 곧 도착")
        check(DeliveryStage.of(medicine.dueAt, now: at(12, 21, 0)) == .arrived, "정한 시간이 되면 도착")
        check(MenuBarText.text(for: [medicine, laundry], now: at(12, 21, 5)) == "5분", "지난 일보다 다가오는 일을 먼저 표시")
        func bar(_ now: Date) -> Double? { MenuBarText.status(for: [medicine], now: now)?.progress }
        check(bar(at(12, 20, 0)) == 0, "적은 때에는 막대가 비어 있음")
        check(bar(at(12, 20, 30)) == 0.5, "절반이 지나면 막대도 절반")
        check(bar(at(12, 21, 0)) == 1, "정한 시간에는 막대가 꽉 참")
        check(bar(at(12, 21, 10)) == nil, "보여 줄 일이 없으면 막대도 없음")

        check(AlertPlan.spoken(for: [medicine], after: at(12, 20, 54, 59), through: at(12, 20, 55)) == ["강아지 약. 5분 전입니다. 지금 마무리하셔도 됩니다."], "시간이 되면 할 일 이름과 문구를 읽음")
        check(AlertPlan.spoken(for: [medicine], after: at(12, 20, 55), through: at(12, 20, 55, 1)).isEmpty, "같은 알림을 두 번 읽지 않음")
        check(AlertPlan.spoken(for: [medicine], after: at(12, 20, 40), through: at(12, 20, 58)).isEmpty, "Mac이 잠든 사이 지난 알림은 읽지 않음")

        // 정시 전 카운트다운. 1초마다 확인하는 앱처럼 20:59:45부터 21:00:05까지 돌려 본다.
        func count(_ reminders: [Reminder]) -> [String] {
            (0..<20).compactMap { i in
                let last = at(12, 20, 59, 45).addingTimeInterval(Double(i) + 0.4)
                return AlertPlan.countdownWord(for: reminders, after: last, through: last.addingTimeInterval(1))
            }
        }
        let words = ["10초 남았습니다.", "오", "사", "삼", "이", "일"]
        check(count([medicine]) == words, "10초 전에 알리고 5부터 셈")
        var twin = medicine
        twin.id = UUID()
        check(count([medicine, twin]) == words, "같은 시간에 할 일이 여러 개여도 한 번만 셈")
        var noZero = medicine
        noZero.alertMinutes = [5]
        check(count([noZero]).isEmpty, "정시 알림을 고르지 않으면 세지 않음")
        var finished = medicine
        finished.doneAt = at(12, 20, 58)
        check(count([finished]).isEmpty, "끝낸 일은 세지 않음")
        let dueNow = AlertPlan.due(for: [medicine], after: at(12, 20, 59, 59), through: at(12, 21, 0))
        check(dueNow.count == 1 && dueNow[0].alert.minutesBefore == 0, "정한 시간에 카드가 하나 뜸")
        check(AlertPlan.due(for: [medicine], after: at(12, 21, 0), through: at(12, 21, 0, 1)).isEmpty, "같은 카드는 한 번만 뜸")
        check(AlertPlan.due(for: [medicine], after: at(12, 21, 4, 59), through: at(12, 21, 5)).map(\.alert.minutesBefore) == [-5], "늦음 알림도 카드로 뜸")
        check(AlertPlan.arrival(for: [medicine], after: at(12, 20, 59, 59), through: at(12, 21, 0)) == at(12, 21, 0), "정한 시간에 배달원이 옴")
        check(AlertPlan.arrival(for: [medicine], after: at(12, 21, 0), through: at(12, 21, 0, 1)) == nil, "배달원은 한 번만 옴")
        check(AlertPlan.arrival(for: [noZero], after: at(12, 20, 59, 59), through: at(12, 21, 0)) == nil, "정시 알림을 고르지 않으면 배달원이 오지 않음")
        check(AlertPlan.arrival(for: [finished], after: at(12, 20, 59, 59), through: at(12, 21, 0)) == nil, "끝낸 일에는 배달원이 오지 않음")
        check(AlertPlan.arrival(for: [medicine], after: at(12, 20, 50), through: at(12, 21, 5)) == nil, "Mac이 잠든 사이 지난 배달은 나오지 않음")
        check(AlertPlan.countdownWord(for: [medicine], after: at(12, 20, 50), through: at(12, 20, 59, 53)) == nil, "늦은 카운트다운은 읽지 않음")

        medicine.doneAt = at(12, 20, 50)
        check(AlertPlan.upcoming(for: medicine, now: at(12, 20, 51)).isEmpty, "끝낸 일은 알리지 않음")
        check(AlertPlan.late(for: medicine, now: at(12, 21, 1)).isEmpty, "끝낸 일은 늦었다고 알리지 않음")
        check(MenuBarText.text(for: [medicine], now: at(12, 20, 51)) == nil, "끝낸 일은 메뉴바에서 사라짐")

        let late = at(12, 21, 0)
        check(DueTime.picked(at(12, 21, 0, 37), calendar: calendar) == late, "고른 시간에서 초를 뗌")
        check(DueTime.picked(at(12, 21, 0), original: at(12, 21, 0, 5), calendar: calendar) == at(12, 21, 0, 5), "시각을 안 바꾸면 원래 시간 그대로")
        check(DueTime.status(of: late, now: at(12, 18, 30)) == "2시간 30분 남음", "목록에 남은 시간 표시")
        check(DueTime.status(of: late, now: at(12, 21, 0, 30)) == "할 시간이에요", "정한 시간 표시")
        check(DueTime.status(of: late, now: at(12, 21, 30)) == "30분 지남", "지난 시간 표시")

        // 시간 바꾸기와 지우기
        var moved = Reminder(title: "약", dueAt: at(12, 9, 0), createdAt: at(12, 8, 0))
        moved.reschedule(to: at(12, 9, 0))
        check(moved.changeCount == nil, "같은 시간이면 바꾼 횟수가 늘지 않음")
        moved.reschedule(to: at(12, 10, 0))
        moved.reschedule(to: at(12, 11, 0))
        check(moved.firstDueAt == at(12, 9, 0) && moved.changeCount == 2 && moved.dueAt == at(12, 11, 0), "처음 시간과 바꾼 횟수를 남김")
        var deleted = Reminder(title: "", dueAt: at(12, 9, 0), createdAt: at(12, 8, 0))
        deleted.deletedAt = at(12, 9, 3)
        check(AlertPlan.upcoming(for: deleted, now: at(12, 8, 0)).isEmpty, "지운 일은 알리지 않음")
        print("모두 통과했어요.")
    }
}
