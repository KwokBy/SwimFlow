import Combine
import Foundation
@preconcurrency import HealthKit
@preconcurrency import WorkoutKit

/// 负责把自定义游泳/健身计划转换为 Apple Watch 原生 WorkoutKit 计划，并同步排期到手表
@MainActor
final class WorkoutKitService: ObservableObject {
    @Published private(set) var authorizationState: WorkoutScheduler.AuthorizationState = .notDetermined
    @Published private(set) var watchScheduledCount: Int = 0
    @Published private(set) var lastSyncDate: Date?
    @Published private(set) var lastStatusMessage: String?

    var isSupported: Bool {
        WorkoutScheduler.isSupported
    }

    var isAuthorized: Bool {
        authorizationState == .authorized
    }

    func refreshStatus() async {
        guard WorkoutScheduler.isSupported else {
            authorizationState = .restricted
            watchScheduledCount = 0
            return
        }
        authorizationState = await WorkoutScheduler.shared.authorizationState
        if authorizationState == .authorized {
            let scheduled = await WorkoutScheduler.shared.scheduledWorkouts
            watchScheduledCount = scheduled.count
        }
    }

    @discardableResult
    func requestAuthorization() async -> WorkoutScheduler.AuthorizationState {
        guard WorkoutScheduler.isSupported else {
            authorizationState = .restricted
            lastStatusMessage = "当前设备不支持 Apple Watch 体能训练同步"
            return .restricted
        }
        let state = await WorkoutScheduler.shared.requestAuthorization()
        authorizationState = state
        switch state {
        case .authorized:
            lastStatusMessage = "已授权同步到 Apple Watch「体能训练」"
            await refreshStatus()
        case .denied:
            lastStatusMessage = "未获得同步权限，请在「设置 > 健康 > 数据访问」中开启"
        case .restricted:
            lastStatusMessage = "系统限制了体能训练同步权限"
        case .notDetermined:
            lastStatusMessage = "尚未决定授权状态"
        @unknown default:
            break
        }
        return state
    }

    // MARK: - SwimPlan -> WorkoutKit CustomWorkout（同时支持泳池游泳与力量/HIIT/核心健身）

    nonisolated static func makeCustomWorkout(from plan: SwimPlan) -> CustomWorkout {
        let category = plan.category
        let warmupStep = plan.warmup.map { makeWorkoutStep($0, category: category) }
        let cooldownStep = plan.cooldown.map { makeWorkoutStep($0, category: category) }

        var intervalBlocks: [IntervalBlock] = plan.blocks.compactMap { block in
            let intervalSteps = block.steps.map { step in
                let purpose: IntervalStep.Purpose = step.purpose == .work ? .work : .recovery
                return IntervalStep(purpose, step: makeWorkoutStep(step, category: category))
            }
            guard !intervalSteps.isEmpty else { return nil }
            return IntervalBlock(steps: intervalSteps, iterations: max(1, block.iterations))
        }

        // CustomWorkout 至少需要一个训练块，兜底防止空块异常
        if intervalBlocks.isEmpty {
            let fallbackStep = IntervalStep(
                .work,
                step: WorkoutStep(goal: .open, displayName: category.isSwimming ? "自由游泳" : "自由力量训练")
            )
            intervalBlocks = [IntervalBlock(steps: [fallbackStep], iterations: 1)]
        }

        return CustomWorkout(
            activity: category.hkActivityType,
            location: .indoor,
            displayName: plan.name,
            warmup: warmupStep,
            blocks: intervalBlocks,
            cooldown: cooldownStep
        )
    }

    nonisolated static func makeWorkoutPlan(from plan: SwimPlan, planId: UUID = UUID()) -> WorkoutPlan {
        let customWorkout = makeCustomWorkout(from: plan)
        return WorkoutPlan(.custom(customWorkout), id: planId)
    }

    private nonisolated static func makeWorkoutStep(_ item: SwimStepItem, category: WorkoutCategory) -> WorkoutStep {
        let goal = makeGoal(item.goal, category: category)
        return WorkoutStep(goal: goal, alert: nil, displayName: item.watchDisplayName(for: category))
    }

    private nonisolated static func makeGoal(_ goal: SwimStepGoal, category: WorkoutCategory) -> WorkoutGoal {
        if category.isFitness {
            // 力量/HIIT/核心训练在 WorkoutKit 中原生支持 .open（按次数做完切组）和 .time（计时/休间倒计时）
            switch goal {
            case .time(let seconds):
                return .time(Double(max(5, seconds)), .seconds)
            case .distanceWithTime(_, let seconds):
                return .time(Double(max(10, seconds)), .seconds)
            case .open, .distance:
                return .open
            }
        }

        switch goal {
        case .distance(let meters):
            return .distance(Double(max(25, meters)), .meters)
        case .time(let seconds):
            return .time(Double(max(5, seconds)), .seconds)
        case .distanceWithTime(let meters, let seconds):
            return .poolSwimDistanceWithTime(
                Measurement(value: Double(max(25, meters)), unit: .meters),
                Measurement(value: Double(max(10, seconds)), unit: .seconds)
            )
        case .open:
            return .open
        }
    }

    // MARK: - 同步排期至 Apple Watch

    /// 批量将未来游泳+健身排期同步至 Apple Watch 原生「体能训练」App，返回同步成功的 session ID 集合
    func syncSessions(
        _ sessions: [ScheduledSession],
        planLookup: (UUID) -> SwimPlan?
    ) async -> Set<UUID> {
        guard WorkoutScheduler.isSupported else {
            lastStatusMessage = "当前设备不支持同步到 Apple Watch（模拟器暂不支持手表排期）"
            return []
        }

        let state = await WorkoutScheduler.shared.authorizationState
        authorizationState = state
        if state != .authorized {
            let requested = await requestAuthorization()
            guard requested == .authorized else { return [] }
        }

        // 先清空旧排期，避免重复堆积或残留已删除日程
        await WorkoutScheduler.shared.removeAllWorkouts()

        let now = Date()
        let horizon = Calendar.current.date(byAdding: .day, value: 14, to: now) ?? now.addingTimeInterval(14 * 86400)

        let upcoming = sessions
            .filter { !$0.isCompleted && $0.scheduledDate >= now.addingTimeInterval(-1800) && $0.scheduledDate <= horizon }
            .sorted { $0.scheduledDate < $1.scheduledDate }
            .prefix(24)

        var syncedIDs: Set<UUID> = []
        for session in upcoming {
            guard let plan = planLookup(session.planId) else { continue }
            let workoutPlan = Self.makeWorkoutPlan(from: plan, planId: session.watchWorkoutPlanId)
            let dateComponents = session.workoutScheduleDateComponents()
            await WorkoutScheduler.shared.schedule(workoutPlan, at: dateComponents)
            syncedIDs.insert(session.id)
        }

        lastSyncDate = Date()
        let watchItems = await WorkoutScheduler.shared.scheduledWorkouts
        watchScheduledCount = watchItems.count
        if syncedIDs.isEmpty {
            lastStatusMessage = "已清空手表上的过期排期（未来 14 天暂无待同步训练）"
        } else {
            lastStatusMessage = "已成功同步 \(syncedIDs.count) 场训练到 Apple Watch「体能训练」"
        }
        return syncedIDs
    }

    /// 单独推送某一场训练到 Apple Watch
    @discardableResult
    func scheduleSingleSession(_ session: ScheduledSession, plan: SwimPlan) async -> Bool {
        guard WorkoutScheduler.isSupported else {
            lastStatusMessage = "当前设备不支持同步到 Apple Watch"
            return false
        }
        if await WorkoutScheduler.shared.authorizationState != .authorized {
            let newState = await requestAuthorization()
            guard newState == .authorized else { return false }
        }
        let workoutPlan = Self.makeWorkoutPlan(from: plan, planId: session.watchWorkoutPlanId)
        await WorkoutScheduler.shared.schedule(workoutPlan, at: session.workoutScheduleDateComponents())
        lastSyncDate = Date()
        await refreshStatus()
        lastStatusMessage = "已将「\(plan.name)」同步到 Apple Watch「\(plan.category.watchAppEntryName)」"
        return true
    }

    /// 从 Apple Watch 移除单场排期
    func removeSingleSession(_ session: ScheduledSession, plan: SwimPlan) async {
        guard WorkoutScheduler.isSupported else { return }
        guard await WorkoutScheduler.shared.authorizationState == .authorized else { return }
        let workoutPlan = Self.makeWorkoutPlan(from: plan, planId: session.watchWorkoutPlanId)
        await WorkoutScheduler.shared.remove(workoutPlan, at: session.workoutScheduleDateComponents())
        await refreshStatus()
    }
}
