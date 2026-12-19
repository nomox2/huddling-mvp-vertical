import AppKit
import AVFoundation
import ServiceManagement
import UserNotifications

@MainActor
final class ReminderStore: NSObject, ObservableObject {
    /// 메뉴바 창과 따로 뜨는 창이 같은 할 일을 본다.
    static let shared = ReminderStore()

    @Published private(set) var reminders: [Reminder] = []
    @Published private(set) var now = Date()
    @Published private(set) var notificationsBlocked = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    @Published var speechEnabled: Bool {
        didSet {
            UserDefaults.standard.set(speechEnabled, forKey: "speechEnabled")
            if !speechEnabled { synthesizer.stopSpeaking(at: .immediate) }
        }
    }

    @Published var deliveryEnabled: Bool {
        didSet { UserDefaults.standard.set(deliveryEnabled, forKey: "deliveryEnabled") }
    }

    /// 새 할 일에 쓸 알림 시간. 마지막에 고른 것을 기억한다.
    @Published var alertMinutes: Set<Int> {
        didSet { UserDefaults.standard.set(alertMinutes.sorted(), forKey: "alertMinutes") }
    }

    private let center = UNUserNotificationCenter.current()
    private let fileURL: URL
    private let synthesizer = AVSpeechSynthesizer()
    private let delivery = DeliveryShow()
    private let alertCards = AlertCards()
    private var timer: Timer?
    private var activity: NSObjectProtocol?

    var active: [Reminder] {
        reminders.filter(\.isOpen).sorted { $0.dueAt < $1.dueAt }
    }
    var overdue: [Reminder] { active.filter { $0.dueAt <= now } }
    var upcoming: [Reminder] { active.filter { $0.dueAt > now } }
    var doneToday: [Reminder] {
        reminders.filter { $0.doneAt.map(Calendar.current.isDateInToday) ?? false }
            .sorted { $0.doneAt! > $1.doneAt! }
    }

    override init() {
        fileURL = URL.applicationSupportDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "com.nomox2.reminder-vertical")
            .appending(path: "reminders.json")
        speechEnabled = UserDefaults.standard.object(forKey: "speechEnabled") as? Bool ?? true
        deliveryEnabled = UserDefaults.standard.object(forKey: "deliveryEnabled") as? Bool ?? true
        alertMinutes = (UserDefaults.standard.array(forKey: "alertMinutes") as? [Int]).map(Set.init)
            ?? AlertPlan.defaultMinutes
        super.init()
        center.delegate = self
        center.removeAllDeliveredNotifications() // 앱이 꺼진 동안 온 기본 알림이 화면에 남아 있으면 치운다.
        load()
        // macOS가 뒤에 있는 앱을 느리게 만들면 음성이 늦으므로 막는다. Mac이 잠드는 것은 막지 않는다.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "정해진 시간에 알림 읽기"
        )
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        Task { await refreshPermission() }
    }

    private func tick() {
        let last = now
        now = Date()
        if deliveryEnabled, let due = AlertPlan.arrival(for: reminders, after: last, through: now) {
            playDelivery(arrival: due)
        }
        let due = AlertPlan.due(for: reminders, after: last, through: now)
        if !due.isEmpty {
            // 같은 알림이 두 번 뜨지 않게, 뒤따라 올 Mac 기본 알림을 취소하고 카드를 띄운다.
            center.removePendingNotificationRequests(withIdentifiers: due.map(\.alert.id))
            center.removeAllDeliveredNotifications()
            due.forEach { alertCards.show($0.reminder, message: $0.alert.message, now: now) }
            NSSound(named: "Glass")?.play()
        }
        guard speechEnabled else { return }
        if let word = AlertPlan.countdownWord(for: reminders, after: last, through: now) {
            speak(word, delay: 0)
        }
        for text in AlertPlan.spoken(for: reminders, after: last, through: now) {
            speak(text, delay: 1) // 알림음이 끝난 뒤에 읽는다.
        }
    }

    /// 음성을 껐으면 조용히 쓰고 싶은 것이므로 배달원도 소리 없이 나온다.
    private func playDelivery(arrival: Date = Date()) {
        delivery.play(arrival: arrival, withSound: speechEnabled)
    }

    /// 시간이 됐을 때 나오는 카드와 배달원을 지금 한 번 보여 준다.
    func preview() {
        let sample = Reminder(title: "미리 보기", dueAt: Date(), createdAt: Date())
        alertCards.show(sample, message: AlertPlan.steps.last!.message, now: Date())
        playDelivery()
    }

    private func speak(_ text: String, delay: TimeInterval) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ko-KR")
        utterance.preUtteranceDelay = delay
        synthesizer.speak(utterance)
    }

    func add(title: String, dueAt: Date, alerts: Set<Int>) {
        reminders.append(Reminder(title: title, dueAt: dueAt, createdAt: Date(), alertMinutes: alerts))
        alertMinutes = alerts
        save()
        Task { await refreshPermission(asking: true) }
    }

    func update(_ reminder: Reminder, title: String, dueAt: Date, alerts: Set<Int>) {
        guard let index = reminders.firstIndex(where: { $0.id == reminder.id }) else { return }
        cancelAlerts(for: reminder)
        reminders[index].title = title
        reminders[index].reschedule(to: dueAt)
        reminders[index].alertMinutes = alerts
        save()
        Task { await refreshPermission(asking: true) }
    }

    func markDone(_ reminder: Reminder) {
        guard let index = reminders.firstIndex(where: { $0.id == reminder.id }) else { return }
        reminders[index].doneAt = Date()
        cancelAlerts(for: reminder)
        save()
    }

    func delete(_ reminder: Reminder) {
        guard let index = reminders.firstIndex(where: { $0.id == reminder.id }) else { return }
        cancelAlerts(for: reminder)
        if reminder.doneAt == nil && reminder.firstDueAt <= Date() {
            // 못 한 일을 지워서 제시간 처리율이 올라가지 않게, 이름만 지우고 시각은 남긴다.
            reminders[index].title = ""
            reminders[index].deletedAt = Date()
        } else {
            reminders.remove(at: index)
        }
        save()
    }

    func setOpensAtLogin(_ isOn: Bool) {
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            errorMessage = nil
        } catch {
            errorMessage = "자동으로 열기를 바꾸지 못했어요: \(error.localizedDescription)"
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    func openNotificationSettings() {
        // id를 붙이면 앱 목록이 아니라 이 앱의 알림 설정이 바로 열린다.
        let id = Bundle.main.bundleIdentifier ?? ""
        NSWorkspace.shared.open(
            URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)")!
        )
    }

    /// 알림 허용 여부를 확인하고, 허용돼 있으면 남은 알림을 모두 예약한다.
    /// 허용할지 묻는 창은 할 일을 저장할 때(asking)만 띄운다.
    func refreshPermission(asking: Bool = false) async {
        if asking { _ = try? await center.requestAuthorization(options: [.alert, .sound]) }
        let status = await center.notificationSettings().authorizationStatus
        notificationsBlocked = status == .denied || (asking && status == .notDetermined)
        guard status == .authorized || status == .provisional else { return }
        for reminder in active { await scheduleAlerts(for: reminder) }
    }

    // 같은 id로 다시 예약하면 덮어쓰므로 알림이 겹치지 않는다.
    private func scheduleAlerts(for reminder: Reminder) async {
        let now = Date()
        for alert in AlertPlan.upcoming(for: reminder, now: now) + AlertPlan.late(for: reminder, now: now) {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = alert.message
            content.sound = .default
            let parts = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second], from: alert.fireAt.addingTimeInterval(AlertPlan.systemDelay)
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            do {
                try await center.add(
                    UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger)
                )
            } catch {
                errorMessage = "알림을 예약하지 못했어요: \(error.localizedDescription)"
            }
        }
        // 예약하는 사이에 끝내거나 지운 할 일이면 다시 취소한다.
        if !active.contains(where: { $0.id == reminder.id }) { cancelAlerts(for: reminder) }
    }

    private func cancelAlerts(for reminder: Reminder) {
        alertCards.close(reminder: reminder.id)
        let ids = AlertPlan.ids(for: reminder)
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            reminders = try JSONDecoder().decode([Reminder].self, from: Data(contentsOf: fileURL))
        } catch {
            // 읽지 못한 파일은 덮어쓰지 않고 이름을 바꿔 남겨 둔다.
            let backup = fileURL.deletingPathExtension()
                .appendingPathExtension("broken-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            errorMessage = "저장된 할 일을 읽지 못했어요. 원래 파일은 따로 남겨 뒀어요."
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try JSONEncoder().encode(reminders).write(to: fileURL, options: .atomic)
            errorMessage = nil
        } catch {
            errorMessage = "할 일을 저장하지 못했어요: \(error.localizedDescription)"
        }
    }
}

extension ReminderStore: UNUserNotificationCenterDelegate {
    // 앱 창이 열려 있을 때도 알림을 보여 준다.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
