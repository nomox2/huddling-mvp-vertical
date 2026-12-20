import SwiftUI
import UserNotifications

@main
enum Main {
    static func main() {
        if CommandLine.arguments.contains("--cancel-scheduled-alerts") { cancelScheduledAlerts() }
        ReminderApp.main()
    }

    /// macOS는 새로 만든 앱을 다른 앱으로 여겨서, 이전 앱이 예약한 알림을 새 앱이 취소하지 못한다.
    /// 그래서 build.sh가 앱을 바꾸기 직전에 이전 앱을 이 명령으로 실행한다. 할 일은 지우지 않는다.
    private static func cancelScheduledAlerts() -> Never {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { before in
            center.removeAllPendingNotificationRequests()
            center.removeAllDeliveredNotifications()
            center.getPendingNotificationRequests { after in
                print("예약된 알림 \(before.count)개 중 \(before.count - after.count)개 취소")
                exit(after.isEmpty ? 0 : 1)
            }
        }
        dispatchMain()
    }
}

struct ReminderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = ReminderStore.shared

    var body: some Scene {
        MenuBarExtra {
            // 메뉴바 창은 원래 뒤가 비친다. 따로 뜨는 창과 같은 색으로 채워 글자가 잘 보이게 한다.
            ContentView().environmentObject(store)
                .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
        } label: {
            if let status = MenuBarText.status(for: store.reminders, now: store.now) {
                Image(nsImage: MenuBarIcon.label(progress: status.progress))
                Text(status.text)
            } else {
                // 보여 줄 할 일이 없어도 앱을 누를 곳은 있어야 한다.
                Image(nsImage: MenuBarIcon.label(progress: nil))
            }
        }
        .menuBarExtraStyle(.window)
    }
}

/// 앱을 켜면 메뉴바에만 있는다. 메뉴바 아이콘은 자리가 모자라면 가려질 수 있어서,
/// 켜진 앱을 한 번 더 열면 같은 화면을 창으로 띄운다.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?

    // 이미 켜진 앱을 다시 열었을 때 불린다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    private func showWindow() {
        if window == nil {
            // 창 크기 자동 맞추기는 화면을 그리는 도중에 되풀이되어 앱이 꺼질 수 있다.
            // 그래서 끄고, 내용의 높이가 바뀌면 다 그린 뒤에 직접 맞춘다.
            let root = ContentView()
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { proxy in
                    Color.clear.onChange(of: proxy.size.height, initial: true) { _, height in
                        DispatchQueue.main.async { [weak self] in self?.fitWindow(height: height) }
                    }
                })
                .frame(maxHeight: .infinity, alignment: .top)
                .environmentObject(ReminderStore.shared)
            let content = NSHostingController(rootView: root)
            content.sizingOptions = []
            let window = NSWindow(contentViewController: content)
            window.title = "할일배달부"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 350, height: 400))
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// 위쪽 위치는 그대로 두고 아래로만 늘이거나 줄인다.
    private func fitWindow(height: CGFloat) {
        guard let window, height > 0, let old = window.contentView?.frame.height, abs(old - height) > 0.5 else { return }
        var frame = window.frame
        frame.origin.y -= height - old
        frame.size.height += height - old
        window.setFrame(frame, display: true)
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: ReminderStore
    @State private var title = ""
    @State private var time = Date().addingTimeInterval(30 * 60)
    @State private var alerts = AlertPlan.defaultMinutes
    @State private var editing: Reminder? // 비어 있으면 새 할 일을 적는 중
    @State private var confirmingQuit = false
    @FocusState private var titleFocused: Bool

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 지금 적고 있는 할 일의 시간.
    private var draftDue: Date { DueTime.picked(time, original: editing?.dueAt) }

    /// 지난 할 일의 이름만 고치는 경우가 아니면, 이미 지난 시간은 저장할 수 없다.
    private var dueIsPast: Bool { draftDue <= Date() && draftDue != editing?.dueAt }

    /// 지금 적고 있는 할 일을 저장하면 실제로 울릴 알림.
    private var draftAlerts: Set<Int> {
        let now = Date()
        let draft = Reminder(title: trimmedTitle, dueAt: draftDue, createdAt: now, alertMinutes: alerts)
        return Set(AlertPlan.upcoming(for: draft, now: now).map(\.minutesBefore))
    }

    private var canSubmit: Bool {
        guard !trimmedTitle.isEmpty, !alerts.isEmpty else { return false }
        if dueIsPast { return false }
        // 이미 지난 할 일도 시간을 그대로 두고 이름은 고칠 수 있다.
        return !draftAlerts.isEmpty || draftDue == editing?.dueAt
    }

    /// isError가 아니면 그대로 등록해도 되는 안내다.
    private var alertNotice: (text: String, isError: Bool)? {
        if dueIsPast { return ("이미 지난 시간이에요. 날짜와 시간을 다시 골라 주세요.", true) }
        if alerts.isEmpty { return ("알림을 하나 이상 골라 주세요.", true) }
        if draftDue == editing?.dueAt && draftDue <= Date() { return nil }
        if draftAlerts.isEmpty { return ("고른 알림이 모두 지났어요. 정시처럼 남은 알림을 골라 주세요.", true) }
        let missed = alerts.subtracting(draftAlerts)
        if missed.isEmpty { return nil }
        return ("\(AlertPlan.labels(missed)) 알림은 이미 지나서 울리지 않아요.", false)
    }

    private func alertBinding(_ minutes: Int) -> Binding<Bool> {
        Binding {
            alerts.contains(minutes)
        } set: { isOn in
            if isOn { alerts.insert(minutes) } else { alerts.remove(minutes) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DeliveryCard(reminder: MenuBarText.focus(for: store.reminders, now: store.now), now: store.now)
            form
            if let message = store.errorMessage {
                Text(message).font(.caption).foregroundStyle(.red)
            }
            list
            VStack(alignment: .leading, spacing: 8) {
                Toggle("음성으로 읽어 주기", isOn: $store.speechEnabled)
                HStack {
                    Toggle("정한 시간에 배달원 보기", isOn: $store.deliveryEnabled)
                    Spacer()
                    Button("미리 보기") { store.preview() }
                }
                Toggle("Mac을 켤 때 자동으로 열기", isOn: Binding {
                    store.opensAtLogin
                } set: { store.setOpensAtLogin($0) })
            }
            .panel()
            quitControl
            // Mac에서 이 앱의 알림이 꺼져 있을 때만 보인다.
            if store.notificationsBlocked {
                Button("알림이 꺼져 있어요 · 켜기") { store.openNotificationSettings() }
            }
            Text("이 앱은 배달앱을 패러디한 작품으로, 특정 배달앱과 관련이 없습니다.").font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 350)
        .toggleStyle(MintCheckbox())
        .onAppear {
            titleFocused = true
            confirmingQuit = false
            if editing == nil && trimmedTitle.isEmpty { alerts = store.alertMinutes }
            Task { await store.refreshPermission() }
        }
        // 설정에서 알림을 켜고 돌아오면 안내가 바로 사라지게 한다.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await store.refreshPermission() }
        }
    }

    // 이미 맞춘 알람으로 오해하지 않도록, 시간은 할 일을 적기 시작한 뒤에만 보여 준다.
    private var form: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(editing == nil ? "새 할 일" : "할 일 수정").font(.headline)
            VStack(alignment: .leading, spacing: 8) {
                TextField("할 일 (예: 강아지 약)", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .focused($titleFocused)
                    .onSubmit(submit)
                    .onChange(of: trimmedTitle.isEmpty) { _, isEmpty in
                        if !isEmpty && editing == nil { time = Date().addingTimeInterval(30 * 60) }
                    }
                if !trimmedTitle.isEmpty || editing != nil {
                    HStack {
                        Text("언제 할까요?")
                        Spacer()
                        Text(dayLabel(draftDue)).foregroundStyle(.secondary)
                    }
                    HStack {
                        DatePicker("날짜", selection: $time, displayedComponents: .date).labelsHidden()
                        DatePicker("할 시간", selection: $time, displayedComponents: .hourAndMinute).labelsHidden()
                    }
                    .environment(\.locale, Locale(identifier: "ko_KR"))
                    Text("언제 알릴까요?")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), spacing: 6) {
                        ForEach(AlertPlan.steps.map(\.minutesBefore).reversed(), id: \.self) { minutes in
                            Toggle(AlertPlan.label(minutes), isOn: alertBinding(minutes))
                        }
                    }
                    if let alertNotice {
                        Text(alertNotice.text).font(.caption).foregroundStyle(alertNotice.isError ? .red : .secondary)
                    }
                    HStack {
                        if editing != nil {
                            Button(action: resetForm) { Text("취소").frame(maxWidth: .infinity) }
                        }
                        Button(action: submit) { Text(editing == nil ? "일정 등록하기" : "확인").frame(maxWidth: .infinity) }
                            .buttonStyle(MintButton())
                            .disabled(!canSubmit)
                    }
                }
            }
            .panel()
        }
    }

    // 따로 뜨는 확인 창은 메뉴바 창을 닫아 버릴 수 있어서, 같은 자리에서 묻는다.
    @ViewBuilder private var quitControl: some View {
        if confirmingQuit {
            VStack(alignment: .leading, spacing: 6) {
                Text("정말 종료할까요?")
                Text("알림은 오지만, 음성과 메뉴바의 남은 시간은 나오지 않아요.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("취소") { confirmingQuit = false }
                    Button("종료", role: .destructive) { NSApp.terminate(nil) }
                }
            }
            .panel()
        } else {
            Button("앱 종료") { confirmingQuit = true }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
    }

    // 할 일이 많으면 창이 화면보다 길어지지 않게 목록만 스크롤한다.
    @ViewBuilder private var list: some View {
        if store.active.count + store.doneToday.count > 3 {
            ScrollView { listContent.padding(.trailing, 12) }.frame(height: 260)
        } else {
            listContent
        }
    }

    private var listContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !store.overdue.isEmpty {
                Text("기다리고 있는 할 일").font(.headline)
                ForEach(store.overdue) { row($0, editLabel: "시간 바꾸기") }
            }
            Text("배달 중인 할 일").font(.headline)
            if store.upcoming.isEmpty {
                Text("배달 중인 할 일이 없어요.").foregroundStyle(.secondary).panel()
            }
            ForEach(store.upcoming) { row($0, editLabel: "수정") }
            if !store.doneToday.isEmpty {
                Text("오늘 받은 할 일").font(.headline)
                VStack(spacing: 8) {
                    ForEach(store.doneToday) { reminder in
                        HStack {
                            Text(reminder.title).strikethrough().lineLimit(1)
                            Spacer()
                            Text(reminder.doneAt.map(clock) ?? "").font(.caption)
                            deleteButton(reminder)
                        }
                        .foregroundStyle(.secondary)
                    }
                }
                .panel()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 배달 현황처럼 시간을 먼저, 크게 보여 준다.
    private func row(_ reminder: Reminder, editLabel: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(clock(reminder.dueAt)).font(.system(size: 17, weight: .bold).monospacedDigit())
                Text(dayLabel(reminder.dueAt)).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(DueTime.status(of: reminder.dueAt, now: store.now)).font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            HStack {
                Text(reminder.title).lineLimit(2)
                Spacer()
                Button(editLabel) { startEditing(reminder) }
                Button("끝냄") {
                    store.markDone(reminder)
                    if editing?.id == reminder.id { resetForm() }
                }
                deleteButton(reminder)
            }
        }
        .panel()
    }

    private func deleteButton(_ reminder: Reminder) -> some View {
        Button {
            store.delete(reminder)
            if editing?.id == reminder.id { resetForm() }
        } label: { Image(systemName: "trash") }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel("\(reminder.title) 지우기")
    }

    private func startEditing(_ reminder: Reminder) {
        editing = reminder
        title = reminder.title
        time = reminder.dueAt
        alerts = reminder.alerts
        titleFocused = true
    }

    private func submit() {
        // 시간 칸에 숫자를 한 자리만 치면 아직 값이 바뀌지 않으므로, 칸에서 나와 먼저 확정한다.
        NSApp.keyWindow?.makeFirstResponder(nil)
        guard canSubmit else { return }
        if let editing {
            store.update(editing, title: trimmedTitle, dueAt: draftDue, alerts: alerts)
        } else {
            store.add(title: trimmedTitle, dueAt: draftDue, alerts: alerts)
        }
        resetForm()
    }

    private func resetForm() {
        editing = nil
        title = ""
        alerts = store.alertMinutes
        titleFocused = true
    }

    private func clock(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: "ko_KR"))
        )
    }

    private func dayLabel(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "오늘" }
        if calendar.isDateInTomorrow(date) { return "내일" }
        return date.formatted(.dateTime.month().day().locale(Locale(identifier: "ko_KR")))
    }
}
