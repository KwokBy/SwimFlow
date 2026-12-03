import SwiftUI
import UserNotifications

/// 支持在前台展示本地训练提醒横幅
final class NotificationCenterDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

@main
struct SwimFlowApp: App {
    @StateObject private var planStore = PlanStore()
    @StateObject private var workoutKitService = WorkoutKitService()
    @StateObject private var healthKitService = HealthKitService()
    @StateObject private var notificationService = NotificationService()
    @StateObject private var aiCoachService = AICoachService()

    private let notificationDelegate = NotificationCenterDelegate()

    init() {
        UNUserNotificationCenter.current().delegate = notificationDelegate
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(planStore)
                .environmentObject(workoutKitService)
                .environmentObject(healthKitService)
                .environmentObject(notificationService)
                .environmentObject(aiCoachService)
                .task {
                    planStore.regenerateRuleSessions()
                    await workoutKitService.refreshStatus()
                    await notificationService.refreshStatus()
                    await notificationService.rescheduleReminders(
                        sessions: planStore.sessions,
                        planLookup: { planStore.plan(for: $0) }
                    )
                }
        }
    }
}
