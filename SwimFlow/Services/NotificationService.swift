import Combine
import Foundation
@preconcurrency import UserNotifications

/// 负责调度本地训练提醒（iPhone 锁屏与 Apple Watch 会自动镜像弹窗并震动提醒）
@MainActor
final class NotificationService: ObservableObject {
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var scheduledReminderCount: Int = 0
    @Published private(set) var lastMessage: String?

    private let identifierPrefix = "swimflow.session."

    var isAuthorized: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional
    }

    func refreshStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        scheduledReminderCount = pending.filter { $0.identifier.hasPrefix(identifierPrefix) }.count
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .sound, .badge]
            )
            await refreshStatus()
            lastMessage = granted ? "已开启训练开始提醒（将自动推送至手表）" : "通知权限未开启，可在系统设置中重新允许"
            return granted
        } catch {
            lastMessage = "通知授权请求失败：\(error.localizedDescription)"
            return false
        }
    }

    /// 按当前排期重新刷新未来 14 天内的本地通知（智能区分游泳与健身文案）
    func rescheduleReminders(
        sessions: [ScheduledSession],
        planLookup: (UUID) -> SwimPlan?
    ) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus

        let existing = await center.pendingNotificationRequests()
        let oldIDs = existing
            .map(\.identifier)
            .filter { $0.hasPrefix(identifierPrefix) }
        if !oldIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: oldIDs)
        }

        guard authorizationStatus == .authorized || authorizationStatus == .provisional else {
            scheduledReminderCount = 0
            return
        }

        let now = Date()
        let upcoming = sessions
            .filter { !$0.isCompleted && $0.reminderLeadTime != .none }
            .sorted { $0.scheduledDate < $1.scheduledDate }
            .prefix(32)

        var addedCount = 0
        for session in upcoming {
            guard let fireDate = session.reminderFireDate, fireDate > now else { continue }
            guard let plan = planLookup(session.planId) else { continue }

            let content = UNMutableNotificationContent()
            if plan.isSwimming {
                content.title = "🏊 该准备去游泳啦"
                content.subtitle = plan.name
                if session.reminderLeadTime == .atTime {
                    content.body = "训练时间已到！今日计划 \(plan.totalDistanceMeters)m（约 \(plan.estimatedMinutes) 分钟），打开 Apple Watch「体能训练」→「泳池游泳」即可开游。"
                } else {
                    content.body = "\(session.reminderLeadTime.rawValue) 分钟后开始：\(plan.totalDistanceMeters)m（\(plan.totalLaps) 趟），记得带好泳镜、泳帽和 Apple Watch。"
                }
            } else {
                content.title = "🏋️ 该开始今日健身啦"
                content.subtitle = plan.name
                if session.reminderLeadTime == .atTime {
                    content.body = "训练时间已到！今日计划 \(plan.totalWorkSets) 组（约 \(plan.estimatedMinutes) 分钟），打开 Apple Watch「体能训练」→「\(plan.category.watchAppEntryName)」即可按组开练。"
                } else {
                    content.body = "\(session.reminderLeadTime.rawValue) 分钟后开始「\(plan.category.displayName)」：共 \(plan.totalWorkSets) 组（约 \(plan.estimatedMinutes) 分钟），热身准备一下吧！"
                }
            }

            content.sound = .default
            content.interruptionLevel = .timeSensitive
            content.userInfo = [
                "sessionId": session.id.uuidString,
                "planId": plan.id.uuidString
            ]

            let comps = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: fireDate
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(
                identifier: "\(identifierPrefix)\(session.id.uuidString)",
                content: content,
                trigger: trigger
            )

            do {
                try await center.add(request)
                addedCount += 1
            } catch {
                lastMessage = "部分提醒调度失败：\(error.localizedDescription)"
            }
        }

        scheduledReminderCount = addedCount
    }

    /// 发送一条 5 秒后触发的测试提醒，方便真机马上验证 iPhone 和 Apple Watch 提醒效果
    func sendTestReminder() async {
        if !isAuthorized {
            let granted = await requestAuthorization()
            guard granted else { return }
        }
        let content = UNMutableNotificationContent()
        content.title = "🏋️ SwimFlow 测试提醒"
        content.subtitle = "训练提醒通道已就绪"
        content.body = "游泳与健身计划提醒均可正常送达！锁屏状态下会自动推送到你的 Apple Watch 震动提示。"
        content.sound = .default
        content.interruptionLevel = .timeSensitive

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let request = UNNotificationRequest(
            identifier: "swimflow.test.\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        do {
            try await UNUserNotificationCenter.current().add(request)
            lastMessage = "测试提醒已发送，5 秒后弹出（可锁屏观察手表震动）"
        } catch {
            lastMessage = "测试提醒发送失败：\(error.localizedDescription)"
        }
    }
}
