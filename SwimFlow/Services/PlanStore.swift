import Combine
import Foundation

/// 持久化状态数据结构（新增字段全部使用 decodeIfPresent 保证老版本无损迁移）
private struct PersistedSwimFlowState: Codable {
    var plans: [SwimPlan]
    var weeklyRules: [WeeklyScheduleRule]
    var sessions: [ScheduledSession]
    var recordPlanLinks: [String: UUID]
    var athleteProfile: AthleteProfile
    var recordFeedbacks: [String: WorkoutSubjectiveFeedback]
    var workoutAnalyses: [String: WorkoutAnalysisReport]
    var coachHistory: [AICoachSessionLog]
    var hasCompletedOnboarding: Bool
    var sessionOverridePlans: [String: SwimPlan]

    enum CodingKeys: String, CodingKey {
        case plans, weeklyRules, sessions, recordPlanLinks
        case athleteProfile, recordFeedbacks, workoutAnalyses, coachHistory
        case hasCompletedOnboarding, sessionOverridePlans
    }

    init(
        plans: [SwimPlan],
        weeklyRules: [WeeklyScheduleRule],
        sessions: [ScheduledSession],
        recordPlanLinks: [String: UUID],
        athleteProfile: AthleteProfile,
        recordFeedbacks: [String: WorkoutSubjectiveFeedback],
        workoutAnalyses: [String: WorkoutAnalysisReport],
        coachHistory: [AICoachSessionLog],
        hasCompletedOnboarding: Bool,
        sessionOverridePlans: [String: SwimPlan]
    ) {
        self.plans = plans
        self.weeklyRules = weeklyRules
        self.sessions = sessions
        self.recordPlanLinks = recordPlanLinks
        self.athleteProfile = athleteProfile
        self.recordFeedbacks = recordFeedbacks
        self.workoutAnalyses = workoutAnalyses
        self.coachHistory = coachHistory
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.sessionOverridePlans = sessionOverridePlans
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        plans = try c.decode([SwimPlan].self, forKey: .plans)
        weeklyRules = try c.decodeIfPresent([WeeklyScheduleRule].self, forKey: .weeklyRules) ?? []
        sessions = try c.decodeIfPresent([ScheduledSession].self, forKey: .sessions) ?? []
        recordPlanLinks = try c.decodeIfPresent([String: UUID].self, forKey: .recordPlanLinks) ?? [:]
        athleteProfile = try c.decodeIfPresent(AthleteProfile.self, forKey: .athleteProfile) ?? AthleteProfile()
        recordFeedbacks = try c.decodeIfPresent([String: WorkoutSubjectiveFeedback].self, forKey: .recordFeedbacks) ?? [:]
        workoutAnalyses = try c.decodeIfPresent([String: WorkoutAnalysisReport].self, forKey: .workoutAnalyses) ?? [:]
        coachHistory = try c.decodeIfPresent([AICoachSessionLog].self, forKey: .coachHistory) ?? []
        hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        sessionOverridePlans = try c.decodeIfPresent([String: SwimPlan].self, forKey: .sessionOverridePlans) ?? [:]
    }
}

/// 全局训练计划（游泳 + 健身）、周排期规则、初始化引导与动态次日微调管理中心
@MainActor
final class PlanStore: ObservableObject {
    @Published var plans: [SwimPlan] = []
    @Published var weeklyRules: [WeeklyScheduleRule] = []
    @Published var sessions: [ScheduledSession] = []
    @Published var recordPlanLinks: [String: UUID] = [:]
    @Published var athleteProfile: AthleteProfile = AthleteProfile()
    @Published var recordFeedbacks: [String: WorkoutSubjectiveFeedback] = [:]
    @Published var workoutAnalyses: [String: WorkoutAnalysisReport] = [:]
    @Published var coachHistory: [AICoachSessionLog] = []
    @Published var hasCompletedOnboarding: Bool = false
    @Published var sessionOverridePlans: [String: SwimPlan] = [:]

    private let storageURL: URL
    private let persistQueue = DispatchQueue(label: "com.swimflow.planstore.persist", qos: .utility)
    private let syncPersistForTests: Bool
    private var pendingPersistWorkItem: DispatchWorkItem?

    init(storageURL: URL? = nil) {
        if let storageURL {
            self.storageURL = storageURL
            self.syncPersistForTests = true
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.storageURL = docs.appendingPathComponent("swimflow_state.json")
            self.syncPersistForTests = false
        }
        load()
    }

    // MARK: - 计划增删改查

    func plan(for id: UUID) -> SwimPlan? {
        if let regular = plans.first(where: { $0.id == id }) {
            return regular
        }
        if let overridePlan = sessionOverridePlans.values.first(where: { $0.id == id }) {
            return overridePlan
        }
        return SwimTemplates.all.first(where: { $0.id == id })
    }

    func plan(named name: String) -> SwimPlan? {
        let target = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !target.isEmpty else { return nil }
        return plans.first(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == target })
    }

    func savePlan(_ plan: SwimPlan) {
        var updated = plan
        updated.updatedAt = Date()
        if let idx = plans.firstIndex(where: { $0.id == updated.id }) {
            plans[idx] = updated
        } else {
            plans.insert(updated, at: 0)
        }
        persist()
    }

    func duplicateTemplate(_ template: SwimPlan) -> SwimPlan {
        let copy = template.duplicated(newName: template.name)
        plans.insert(copy, at: 0)
        persist()
        return copy
    }

    /// 批量多选添加专业模板
    @discardableResult
    func duplicateTemplates(_ templates: [SwimPlan]) -> [SwimPlan] {
        guard !templates.isEmpty else { return [] }
        let copies = templates.map { $0.duplicated(newName: $0.name) }
        plans.insert(contentsOf: copies, at: 0)
        persist()
        return copies
    }

    func duplicatePlan(_ plan: SwimPlan) -> SwimPlan {
        let copy = plan.duplicated()
        plans.insert(copy, at: 0)
        persist()
        return copy
    }

    func deletePlan(id: UUID) {
        plans.removeAll { $0.id == id }
        weeklyRules.removeAll { $0.planId == id }
        sessions.removeAll { $0.planId == id }
        persist()
    }

    // MARK: - 个人档案 & 主观体感反馈

    func saveAthleteProfile(_ profile: AthleteProfile) {
        athleteProfile = profile
        persist()
    }

    func feedback(for recordId: UUID) -> WorkoutSubjectiveFeedback? {
        recordFeedbacks[recordId.uuidString]
    }

    func saveFeedback(_ feedback: WorkoutSubjectiveFeedback, for recordId: UUID, debounced: Bool = false) {
        var updated = feedback
        updated.updatedAt = Date()
        recordFeedbacks[recordId.uuidString] = updated
        persist(debounced: debounced)
    }

    // MARK: - 单次训练本地 AI 复盘缓存

    func analysis(for recordId: UUID) -> WorkoutAnalysisReport? {
        workoutAnalyses[recordId.uuidString]
    }

    func saveAnalysis(_ report: WorkoutAnalysisReport, for recordId: UUID) {
        workoutAnalyses[recordId.uuidString] = report
        persist()
    }

    func deleteAnalysis(for recordId: UUID) {
        workoutAnalyses.removeValue(forKey: recordId.uuidString)
        persist()
    }

    // MARK: - 应用 AI 教练方案（原子更新计划 + 可选更新周排期 + 写闭环日志）

    @discardableResult
    func applyCoachProposal(
        _ proposal: AICoachProposal,
        applySchedule: Bool,
        sourceLabel: String
    ) -> AICoachApplyResult {
        var createdCount = 0
        var updatedCount = 0
        var nameToPlanId: [String: UUID] = [:]
        for existing in plans {
            nameToPlanId[existing.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = existing.id
        }

        // 1. 新增或覆盖更新训练计划（优先保留同名计划的 UUID，保持排期/历史关联不断裂）
        for proposed in proposal.plansToUpsert {
            let replaceKey = proposed.replaceExistingPlanName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let newNameKey = proposed.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

            let matchedExistingId: UUID? = {
                if let replaceKey, !replaceKey.isEmpty, let id = nameToPlanId[replaceKey] {
                    return id
                }
                return nameToPlanId[newNameKey]
            }()

            let converted = proposed.toSwimPlan(preservingId: matchedExistingId)
            if let existingIdx = plans.firstIndex(where: { $0.id == converted.id }) {
                plans[existingIdx] = converted
                updatedCount += 1
            } else {
                plans.insert(converted, at: 0)
                createdCount += 1
            }

            nameToPlanId[converted.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = converted.id
            if let replaceKey, !replaceKey.isEmpty {
                nameToPlanId[replaceKey] = converted.id
            }
        }

        // 2. 应用 AI 给出的周排期调整
        var appliedRulesCount = 0
        if applySchedule, let proposedRules = proposal.weeklySchedule, !proposedRules.isEmpty {
            var newRules: [WeeklyScheduleRule] = []
            for item in proposedRules {
                let weekdays = item.parsedWeekdays
                guard !weekdays.isEmpty else { continue }
                let key = item.planName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let resolvedPlanId = nameToPlanId[key]
                    ?? plans.first(where: { $0.name.lowercased().contains(key) || key.contains($0.name.lowercased()) })?.id
                guard let planId = resolvedPlanId else { continue }

                newRules.append(
                    WeeklyScheduleRule(
                        planId: planId,
                        weekdays: weekdays,
                        hour: item.hour,
                        minute: item.minute,
                        reminderLeadTime: item.parsedLeadTime,
                        isEnabled: true,
                        syncToWatch: true
                    )
                )
            }

            if !newRules.isEmpty {
                if proposal.replaceAllWeeklyRules ?? true {
                    weeklyRules = newRules
                } else {
                    weeklyRules.append(contentsOf: newRules)
                }
                appliedRulesCount = newRules.count
                regenerateRuleSessions()
            }
        }

        // 3. 记录闭环调优日志
        let log = AICoachSessionLog(
            source: sourceLabel,
            summary: proposal.summary,
            readinessAdvice: proposal.readinessAdvice,
            changeHighlights: proposal.changeHighlights,
            appliedPlanCount: createdCount + updatedCount,
            updatedScheduleCount: appliedRulesCount
        )
        coachHistory.insert(log, at: 0)
        if coachHistory.count > 20 {
            coachHistory = Array(coachHistory.prefix(20))
        }

        persist()
        return AICoachApplyResult(
            createdPlans: createdCount,
            updatedPlans: updatedCount,
            appliedScheduleRules: appliedRulesCount
        )
    }

    // MARK: - 复盘后动态调整下一次训练计划（支持「仅改下一次」或「更新常规模板」）

    @discardableResult
    func applyDynamicNextSessionAdaptation(
        _ proposal: AICoachProposal,
        targetSessionId: UUID?,
        scope: PlanAdaptationScope,
        sourceLabel: String
    ) -> AICoachApplyResult {
        switch scope {
        case .updateRecurringPlan:
            // 若目标场次曾有旧的单次覆盖，切回常规更新后同步清除覆盖，使下一次直接吃新常规模板
            if let sid = targetSessionId,
               let idx = sessions.firstIndex(where: { $0.id == sid }),
               sessions[idx].isDynamicallyAdapted {
                sessionOverridePlans.removeValue(forKey: sid.uuidString)
                if let ruleId = sessions[idx].ruleId,
                   let rule = weeklyRules.first(where: { $0.id == ruleId }) {
                    sessions[idx].planId = rule.planId
                }
                sessions[idx].isDynamicallyAdapted = false
                sessions[idx].adaptationNote = nil
                sessions[idx].isSyncedToWatch = false
            }
            return applyCoachProposal(
                proposal,
                applySchedule: !(proposal.weeklySchedule ?? []).isEmpty,
                sourceLabel: sourceLabel
            )

        case .nextSessionOnly:
            guard let firstProposed = proposal.plansToUpsert.first else {
                return AICoachApplyResult(createdPlans: 0, updatedPlans: 0, appliedScheduleRules: 0)
            }

            let adaptedPlan = firstProposed.toSwimPlan()
            let resolvedSessionId: UUID? = {
                if let tid = targetSessionId, sessions.contains(where: { $0.id == tid && !$0.isCompleted }) {
                    return tid
                }
                return nextUpcomingSession(matchingCategory: adaptedPlan.category)?.id
            }()

            if let sid = resolvedSessionId,
               let idx = sessions.firstIndex(where: { $0.id == sid }) {
                sessionOverridePlans[sid.uuidString] = adaptedPlan
                sessions[idx].planId = adaptedPlan.id
                sessions[idx].isDynamicallyAdapted = true
                sessions[idx].adaptationNote = proposal.summary
                sessions[idx].isSyncedToWatch = false
            } else {
                // 用户当前若没有预约任何未来日程，自动在明天偏好时间创建一条动态微调日程
                let cal = Calendar.current
                let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86400)
                var comps = cal.dateComponents([.year, .month, .day], from: tomorrow)
                comps.hour = athleteProfile.preferredHour
                comps.minute = athleteProfile.preferredMinute
                let scheduledDate = cal.date(from: comps) ?? tomorrow

                let oneOff = ScheduledSession(
                    planId: adaptedPlan.id,
                    ruleId: nil,
                    scheduledDate: scheduledDate,
                    reminderLeadTime: .thirtyMinutes,
                    isSyncedToWatch: false,
                    isDynamicallyAdapted: true,
                    adaptationNote: proposal.summary
                )
                sessionOverridePlans[oneOff.id.uuidString] = adaptedPlan
                sessions.append(oneOff)
                sessions.sort { $0.scheduledDate < $1.scheduledDate }
            }

            let log = AICoachSessionLog(
                source: "\(sourceLabel) · 动态微调下一次",
                summary: proposal.summary,
                readinessAdvice: proposal.readinessAdvice,
                changeHighlights: proposal.changeHighlights,
                appliedPlanCount: 1,
                updatedScheduleCount: 1
            )
            coachHistory.insert(log, at: 0)
            if coachHistory.count > 20 {
                coachHistory = Array(coachHistory.prefix(20))
            }

            persist()
            return AICoachApplyResult(createdPlans: 0, updatedPlans: 1, appliedScheduleRules: 1)
        }
    }

    // MARK: - 初始化引导完成（写入现状+目标并落盘专属初始计划与周排期）

    func completeOnboarding(
        profile: AthleteProfile,
        proposal: AICoachProposal?,
        sourceLabel: String,
        markCompleted: Bool = true
    ) {
        athleteProfile = profile
        if markCompleted {
            hasCompletedOnboarding = true
        }

        let effectiveProposal = (proposal?.isActionable == true)
            ? proposal!
            : buildLocalStarterProposal(for: profile)

        // 初始化时重置基础计划与周排期，让用户直接拿到贴合自己现状与目标的干净初始课表
        var generatedPlans: [SwimPlan] = []
        var nameToId: [String: UUID] = [:]

        for item in effectiveProposal.plansToUpsert {
            let plan = item.toSwimPlan()
            generatedPlans.append(plan)
            nameToId[plan.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = plan.id
        }

        if !generatedPlans.isEmpty {
            plans = generatedPlans
            sessionOverridePlans.removeAll()
        }

        var newRules: [WeeklyScheduleRule] = []
        if let proposedRules = effectiveProposal.weeklySchedule, !proposedRules.isEmpty {
            for item in proposedRules {
                let weekdays = item.parsedWeekdays
                guard !weekdays.isEmpty else { continue }
                let key = item.planName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let resolvedId = nameToId[key]
                    ?? plans.first(where: { $0.name.lowercased().contains(key) || key.contains($0.name.lowercased()) })?.id
                    ?? plans.first?.id
                guard let planId = resolvedId else { continue }
                newRules.append(
                    WeeklyScheduleRule(
                        planId: planId,
                        weekdays: weekdays,
                        hour: item.hour,
                        minute: item.minute,
                        reminderLeadTime: item.parsedLeadTime,
                        isEnabled: true,
                        syncToWatch: true
                    )
                )
            }
        }

        if !newRules.isEmpty {
            weeklyRules = newRules
        } else if let firstPlan = plans.first {
            let days = profile.weeklyAvailableDays.isEmpty ? [.tuesday, .thursday, .saturday] : profile.weeklyAvailableDays
            weeklyRules = [
                WeeklyScheduleRule(
                    planId: firstPlan.id,
                    weekdays: days,
                    hour: profile.preferredHour,
                    minute: profile.preferredMinute,
                    reminderLeadTime: .thirtyMinutes,
                    isEnabled: true,
                    syncToWatch: true
                )
            ]
        }

        sessions.removeAll { !$0.isCompleted }
        regenerateRuleSessions()

        let log = AICoachSessionLog(
            source: sourceLabel,
            summary: effectiveProposal.summary,
            readinessAdvice: effectiveProposal.readinessAdvice,
            changeHighlights: effectiveProposal.changeHighlights,
            appliedPlanCount: plans.count,
            updatedScheduleCount: weeklyRules.count
        )
        coachHistory.insert(log, at: 0)
        persist()
    }

    func markOnboardingSkipped() {
        hasCompletedOnboarding = true
        persist()
    }

    func markOnboardingCompleted() {
        hasCompletedOnboarding = true
        persist()
    }

    /// 离线 / 网络不可达时的本地智能初始化兜底方案（原生支持健身+游泳同日双练、各自独立时段与多选运动方向）
    func buildLocalStarterProposal(for profile: AthleteProfile) -> AICoachProposal {
        var proposedPlans: [AIProposedPlan] = []
        var proposedRules: [AIProposedScheduleRule] = []

        let wantsSwim = profile.includesSwimming
        let wantsFitness = profile.includesFitness

        let swimDays: [Weekday] = profile.swimWeekdays.isEmpty
            ? [.tuesday, .thursday, .saturday]
            : profile.swimWeekdays.sorted()

        let fitnessDays: [Weekday] = profile.fitnessWeekdays.isEmpty
            ? [.monday, .tuesday, .thursday, .friday]
            : profile.fitnessWeekdays.sorted()

        if wantsSwim {
            let pool = profile.preferredPoolLength.rawValue
            let (planName, warmupMeters, mainIters, mainStepMeters, restSecs, focus): (String, Int, Int, Int, Int, String) = {
                switch profile.swimLevel {
                case .beginner:
                    return ("自由泳起步耐力 700m", 150, 8, 50, 30, "technique")
                case .intermediate:
                    return ("自由泳稳频有氧 1000m", 200, 6, 100, 25, "endurance")
                case .advanced:
                    return ("自由泳包干进阶 1500m", 200, 10, 100, 20, "interval")
                }
            }()

            let mainStep: AIProposedStep = profile.swimLevel == .advanced
                ? AIProposedStep(purpose: "work", stroke: "freestyle", exerciseName: nil, muscleGroup: nil, targetReps: nil, targetWeightKg: nil, goalType: "distanceWithTime", meters: mainStepMeters, seconds: 130, note: "2'10包干稳频")
                : AIProposedStep(purpose: "work", stroke: "freestyle", exerciseName: nil, muscleGroup: nil, targetReps: nil, targetWeightKg: nil, goalType: "distance", meters: mainStepMeters, seconds: nil, note: "保持呼吸与高肘")

            let blockSteps: [AIProposedStep] = profile.swimLevel == .advanced
                ? [mainStep]
                : [mainStep, AIProposedStep(purpose: "recovery", stroke: "choice", exerciseName: nil, muscleGroup: nil, targetReps: nil, targetWeightKg: nil, goalType: "time", meters: nil, seconds: restSecs, note: "池边换气恢复")]

            proposedPlans.append(
                AIProposedPlan(
                    replaceExistingPlanName: nil,
                    name: planName,
                    category: "poolSwim",
                    focus: focus,
                    summary: "根据你\(profile.swimLevel.title)水平与 \(pool)m 泳池定制",
                    poolLengthMeters: pool,
                    warmup: AIProposedStep(purpose: "work", stroke: "freestyle", exerciseName: nil, muscleGroup: nil, targetReps: nil, targetWeightKg: nil, goalType: "distance", meters: warmupMeters, seconds: nil, note: "轻松热身舒肩"),
                    blocks: [AIProposedBlock(title: "主项训练", iterations: mainIters, steps: blockSteps)],
                    cooldown: AIProposedStep(purpose: "work", stroke: "breaststroke", exerciseName: nil, muscleGroup: nil, targetReps: nil, targetWeightKg: nil, goalType: "distance", meters: 150, seconds: nil, note: "慢游放松冷身")
                )
            )
            proposedRules.append(
                AIProposedScheduleRule(
                    planName: planName,
                    weekdays: swimDays.map(\.apiToken),
                    hour: profile.swimPreferredHour,
                    minute: profile.swimPreferredMinute,
                    reminderMinutesBefore: 30
                )
            )
        }

        if wantsFitness {
            let selectedFitnessCategories = profile.selectedSports.filter(\.isFitness)
            let primaryFitCat = selectedFitnessCategories.first ?? .traditionalStrength
            let (fitName, fitFocus, reps, rest): (String, String, Int, Int) = {
                switch primaryFitCat {
                case .hiit:
                    return ("高效燃脂 HIIT 20分钟", "fatBurn", 12, 30)
                case .core:
                    return ("游泳与体态核心 18分钟", "coreStability", 15, 40)
                default:
                    let label = profile.fitnessLevel == .beginner ? "基础力量护肩 35分钟" : "午间高效力量与护肩 40分钟"
                    return (label, "hypertrophy", profile.fitnessLevel == .beginner ? 12 : 10, 75)
                }
            }()

            let block: AIProposedBlock = {
                if primaryFitCat == .hiit {
                    return AIProposedBlock(
                        title: "间歇燃脂循环（10组）",
                        iterations: 10,
                        steps: [
                            AIProposedStep(purpose: "work", stroke: nil, exerciseName: "高抬腿/波比间歇", muscleGroup: "fullBody", targetReps: nil, targetWeightKg: nil, goalType: "time", meters: nil, seconds: 40, note: "心率拉至 Z4"),
                            AIProposedStep(purpose: "recovery", stroke: nil, exerciseName: nil, muscleGroup: nil, targetReps: nil, targetWeightKg: nil, goalType: "time", meters: nil, seconds: 25, note: "慢走恢复")
                        ]
                    )
                } else if primaryFitCat == .core {
                    return AIProposedBlock(
                        title: "核心稳定循环（4组）",
                        iterations: 4,
                        steps: [
                            AIProposedStep(purpose: "work", stroke: nil, exerciseName: "平板支撑与死虫式", muscleGroup: "core", targetReps: reps, targetWeightKg: nil, goalType: "time", meters: nil, seconds: 60, note: "骨盆中立收腹"),
                            AIProposedStep(purpose: "recovery", stroke: nil, exerciseName: nil, muscleGroup: nil, targetReps: nil, targetWeightKg: nil, goalType: "time", meters: nil, seconds: rest, note: "放松呼吸")
                        ]
                    )
                } else {
                    return AIProposedBlock(
                        title: "复合推拉与护肩（4组）",
                        iterations: 4,
                        steps: [
                            AIProposedStep(purpose: "work", stroke: nil, exerciseName: "哑铃推举 / 高位下拉", muscleGroup: "back", targetReps: reps, targetWeightKg: nil, goalType: "open", meters: nil, seconds: nil, note: "控制离心 2 秒"),
                            AIProposedStep(purpose: "recovery", stroke: nil, exerciseName: nil, muscleGroup: nil, targetReps: nil, targetWeightKg: nil, goalType: "time", meters: nil, seconds: rest, note: "组间恢复")
                        ]
                    )
                }
            }()

            proposedPlans.append(
                AIProposedPlan(
                    replaceExistingPlanName: nil,
                    name: fitName,
                    category: primaryFitCat.rawValue,
                    focus: fitFocus,
                    summary: "结合你\(profile.fitnessLevel.title)水平与器械条件定制，适配同日双练体能分配",
                    poolLengthMeters: nil,
                    warmup: AIProposedStep(purpose: "work", stroke: nil, exerciseName: "肩袖与动态关节热身", muscleGroup: "mobility", targetReps: nil, targetWeightKg: nil, goalType: "time", meters: nil, seconds: 300, note: "充分激活"),
                    blocks: [block],
                    cooldown: AIProposedStep(purpose: "work", stroke: nil, exerciseName: "胸肩与下背拉伸", muscleGroup: "mobility", targetReps: nil, targetWeightKg: nil, goalType: "time", meters: nil, seconds: 240, note: "慢呼吸放松")
                )
            )

            proposedRules.append(
                AIProposedScheduleRule(
                    planName: fitName,
                    weekdays: fitnessDays.map(\.apiToken),
                    hour: profile.fitnessPreferredHour,
                    minute: profile.fitnessPreferredMinute,
                    reminderMinutesBefore: 30
                )
            )

            // 若同时多选了第 2 种健身类型（如 力量 + 核心/HIIT），一并加入计划库方便随时排期
            if selectedFitnessCategories.count >= 2, let secondCat = selectedFitnessCategories.dropFirst().first {
                let extraTemplate = secondCat == .hiit
                    ? SwimTemplates.hiitFullBody20Min
                    : SwimTemplates.swimmerCoreStability15Min
                proposedPlans.append(
                    AIProposedPlan(
                        replaceExistingPlanName: nil,
                        name: extraTemplate.name,
                        category: secondCat.rawValue,
                        focus: extraTemplate.focus.rawValue,
                        summary: extraTemplate.summary,
                        poolLengthMeters: nil,
                        warmup: nil,
                        blocks: [
                            AIProposedBlock(
                                title: secondCat == .hiit ? "高燃间歇主项" : "核心稳定循环",
                                iterations: 4,
                                steps: [
                                    AIProposedStep(purpose: "work", stroke: nil, exerciseName: secondCat == .hiit ? "高抬腿/开合跳" : "平板支撑与死虫式", muscleGroup: secondCat == .hiit ? "fullBody" : "core", targetReps: 15, targetWeightKg: nil, goalType: "time", meters: nil, seconds: 45, note: "保持核心收紧"),
                                    AIProposedStep(purpose: "recovery", stroke: nil, exerciseName: nil, muscleGroup: nil, targetReps: nil, targetWeightKg: nil, goalType: "time", meters: nil, seconds: 25, note: "调整呼吸")
                                ]
                            )
                        ],
                        cooldown: nil
                    )
                )
            }
        }

        let doubleDays = profile.sameDayDoubleSessionDays
        var highlights = proposedPlans.map { "专属初始计划：\($0.name)" }
        if !doubleDays.isEmpty {
            let dayText = doubleDays.map(\.shortTitle).joined(separator: "、")
            highlights.append("同日双练日（\(dayText)）：\(profile.formattedFitnessTime) 健身 + \(profile.formattedSwimTime) 游泳")
        }

        return AICoachProposal(
            summary: doubleDays.isEmpty
                ? "已按你的现状、目标与偏好时段生成专属起步课表"
                : "已生成同日双练专属课表（\(profile.formattedFitnessTime) 健身 + \(profile.formattedSwimTime) 游泳）",
            readinessAdvice: doubleDays.isEmpty
                ? "前两周先稳住动作质量与节奏，练完点一键复盘即可动态优化下一次计划。"
                : "双练日注意午间力量避免力竭并及时补充碳水蛋白质，保证晚间游泳划水效率。",
            changeHighlights: highlights,
            recommendedScope: .updateRecurringPlan,
            plansToUpsert: proposedPlans,
            weeklySchedule: proposedRules,
            replaceAllWeeklyRules: true
        )
    }

    // MARK: - 周排期规则管理

    func saveWeeklyRule(_ rule: WeeklyScheduleRule) {
        if let idx = weeklyRules.firstIndex(where: { $0.id == rule.id }) {
            weeklyRules[idx] = rule
        } else {
            weeklyRules.append(rule)
        }
        regenerateRuleSessions()
        persist()
    }

    /// 批量保存多条周排期规则（支持一次多选多个计划添加排期）
    func saveWeeklyRules(_ rules: [WeeklyScheduleRule]) {
        guard !rules.isEmpty else { return }
        for rule in rules {
            if let idx = weeklyRules.firstIndex(where: { $0.id == rule.id }) {
                weeklyRules[idx] = rule
            } else {
                weeklyRules.append(rule)
            }
        }
        regenerateRuleSessions()
        persist()
    }

    func toggleRuleEnabled(id: UUID) {
        guard let idx = weeklyRules.firstIndex(where: { $0.id == id }) else { return }
        weeklyRules[idx].isEnabled.toggle()
        regenerateRuleSessions()
        persist()
    }

    func deleteWeeklyRule(id: UUID) {
        weeklyRules.removeAll { $0.id == id }
        sessions.removeAll { $0.ruleId == id && !$0.isCompleted }
        persist()
    }

    // MARK: - 单次排期与状态管理

    @discardableResult
    func addOneOffSession(
        planId: UUID,
        date: Date,
        reminderLeadTime: ReminderLeadTime
    ) -> ScheduledSession {
        let session = ScheduledSession(
            planId: planId,
            ruleId: nil,
            scheduledDate: date,
            reminderLeadTime: reminderLeadTime,
            isSyncedToWatch: false
        )
        sessions.append(session)
        sessions.sort { $0.scheduledDate < $1.scheduledDate }
        persist()
        return session
    }

    func deleteSession(id: UUID) {
        sessions.removeAll { $0.id == id }
        persist()
    }

    func toggleSessionCompleted(id: UUID) {
        guard let idx = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[idx].isCompleted.toggle()
        persist()
    }

    func markSessionsSynced(_ syncedIDs: Set<UUID>) {
        for idx in sessions.indices {
            if syncedIDs.contains(sessions[idx].id) {
                sessions[idx].isSyncedToWatch = true
            } else if !sessions[idx].isCompleted {
                sessions[idx].isSyncedToWatch = false
            }
        }
        persist()
    }

    func markSingleSessionSynced(id: UUID) {
        guard let idx = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[idx].isSyncedToWatch = true
        persist()
    }

    func regenerateRuleSessions(referenceDate: Date = Date(), daysAhead: Int = 14) {
        let calendar = Calendar.current
        let cutoffPast = referenceDate.addingTimeInterval(-86400 * 7)

        let preservedManualAndCompleted = sessions.filter { session in
            if session.ruleId == nil {
                return session.scheduledDate >= cutoffPast || session.isCompleted
            }
            return session.isCompleted && session.scheduledDate >= cutoffPast
        }

        let existingRuleSessions = sessions.filter { $0.ruleId != nil && !$0.isCompleted }

        var generated: [ScheduledSession] = []
        for rule in weeklyRules where rule.isEnabled {
            let dates = ScheduleGenerator.upcomingDates(
                for: rule,
                from: referenceDate,
                daysAhead: daysAhead,
                calendar: calendar
            )
            for date in dates {
                let alreadyCompleted = preservedManualAndCompleted.contains { item in
                    item.ruleId == rule.id && calendar.isDate(item.scheduledDate, inSameDayAs: date)
                }
                if alreadyCompleted { continue }

                if var existing = existingRuleSessions.first(where: {
                    $0.ruleId == rule.id &&
                    abs($0.scheduledDate.timeIntervalSince(date)) < 60
                }) {
                    // 若该场次已被单次 AI 复盘动态微调过，保留其定制 planId 不被周规则覆盖！
                    if !existing.isDynamicallyAdapted {
                        existing.planId = rule.planId
                    }
                    existing.reminderLeadTime = rule.reminderLeadTime
                    generated.append(existing)
                } else {
                    generated.append(
                        ScheduledSession(
                            planId: rule.planId,
                            ruleId: rule.id,
                            scheduledDate: date,
                            reminderLeadTime: rule.reminderLeadTime,
                            isSyncedToWatch: false
                        )
                    )
                }
            }
        }

        let nextSessions = (preservedManualAndCompleted + generated)
            .sorted { $0.scheduledDate < $1.scheduledDate }

        // 避免无变化时触发 @Published 造成跨 Tab 无效重绘卡顿
        if nextSessions != sessions {
            sessions = nextSessions
        }

        let activeSessionIds = Set(sessions.map { $0.id.uuidString })
        let prunedOverrides = sessionOverridePlans.filter { activeSessionIds.contains($0.key) }
        if prunedOverrides != sessionOverridePlans {
            sessionOverridePlans = prunedOverrides
        }
    }

    var upcomingSessions: [ScheduledSession] {
        let threshold = Date().addingTimeInterval(-3600)
        return sessions
            .filter { !$0.isCompleted && $0.scheduledDate >= threshold }
            .sorted { $0.scheduledDate < $1.scheduledDate }
    }

    var nextSession: ScheduledSession? {
        upcomingSessions.first
    }

    /// 查找下一次同大类（游泳 vs 健身）的待开始训练；若无同大类则回退为最近一场待开始训练
    func nextUpcomingSession(matchingCategory category: WorkoutCategory) -> ScheduledSession? {
        if let sameKind = upcomingSessions.first(where: { session in
            guard let p = plan(for: session.planId) else { return false }
            return p.isSwimming == category.isSwimming
        }) {
            return sameKind
        }
        return nextSession
    }

    func categories(for weekday: Weekday) -> [WorkoutCategory] {
        var result: [WorkoutCategory] = []
        for rule in weeklyRules where rule.isEnabled && rule.weekdays.contains(weekday) {
            if let cat = plan(for: rule.planId)?.category, !result.contains(cat) {
                result.append(cat)
            }
        }
        return result
    }

    // MARK: - 复盘记录与计划关联

    func matchedPlan(for record: SwimRecord) -> SwimPlan? {
        if let linkedId = recordPlanLinks[record.id.uuidString] {
            return plan(for: linkedId)
        }
        if let preMatched = record.matchedPlanId {
            return plan(for: preMatched)
        }
        let calendar = Calendar.current
        if let sameDaySameKind = sessions.first(where: { session in
            guard calendar.isDate(session.scheduledDate, inSameDayAs: record.startDate),
                  let candidate = plan(for: session.planId) else { return false }
            return candidate.isSwimming == record.isSwimming
        }) {
            return plan(for: sameDaySameKind.planId)
        }
        return nil
    }

    func linkRecord(_ recordId: UUID, toPlan planId: UUID?) {
        if let planId {
            recordPlanLinks[recordId.uuidString] = planId
        } else {
            recordPlanLinks.removeValue(forKey: recordId.uuidString)
        }
        persist()
    }

    // MARK: - 持久化读写

    private func load() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else {
            seedInitialData()
            return
        }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let state = try decoder.decode(PersistedSwimFlowState.self, from: data)
            self.plans = state.plans
            self.weeklyRules = state.weeklyRules
            self.sessions = state.sessions
            self.recordPlanLinks = state.recordPlanLinks
            self.athleteProfile = state.athleteProfile
            self.recordFeedbacks = state.recordFeedbacks
            self.workoutAnalyses = state.workoutAnalyses
            self.coachHistory = state.coachHistory
            self.hasCompletedOnboarding = state.hasCompletedOnboarding
            self.sessionOverridePlans = state.sessionOverridePlans
            if !self.plans.contains(where: \.isFitness) {
                let pushStarter = SwimTemplates.pushDayChestShoulders.duplicated(newName: SwimTemplates.pushDayChestShoulders.name)
                let coreStarter = SwimTemplates.swimmerCoreStability15Min.duplicated(newName: SwimTemplates.swimmerCoreStability15Min.name)
                self.plans.append(contentsOf: [pushStarter, coreStarter])
                persist()
            }
            regenerateRuleSessions()
        } catch {
            seedInitialData()
        }
    }

    private func seedInitialData() {
        let swim1 = SwimTemplates.aerobicEndurance1000.duplicated(newName: SwimTemplates.aerobicEndurance1000.name)
        let swim2 = SwimTemplates.freestyleInterval1500.duplicated(newName: SwimTemplates.freestyleInterval1500.name)
        let fit1 = SwimTemplates.pushDayChestShoulders.duplicated(newName: SwimTemplates.pushDayChestShoulders.name)
        let fit2 = SwimTemplates.swimmerCoreStability15Min.duplicated(newName: SwimTemplates.swimmerCoreStability15Min.name)
        plans = [swim1, swim2, fit1, fit2]

        let swimRule = WeeklyScheduleRule(
            planId: swim1.id,
            weekdays: [.tuesday, .thursday, .saturday],
            hour: 19,
            minute: 30,
            reminderLeadTime: .thirtyMinutes,
            isEnabled: true,
            syncToWatch: true
        )
        let fitnessRule = WeeklyScheduleRule(
            planId: fit1.id,
            weekdays: [.monday, .friday],
            hour: 19,
            minute: 0,
            reminderLeadTime: .thirtyMinutes,
            isEnabled: true,
            syncToWatch: true
        )
        weeklyRules = [swimRule, fitnessRule]
        regenerateRuleSessions()
        persist()
    }

    private func persist(debounced: Bool = false) {
        let state = PersistedSwimFlowState(
            plans: plans,
            weeklyRules: weeklyRules,
            sessions: sessions,
            recordPlanLinks: recordPlanLinks,
            athleteProfile: athleteProfile,
            recordFeedbacks: recordFeedbacks,
            workoutAnalyses: workoutAnalyses,
            coachHistory: coachHistory,
            hasCompletedOnboarding: hasCompletedOnboarding,
            sessionOverridePlans: sessionOverridePlans
        )
        let targetURL = self.storageURL

        if syncPersistForTests {
            Self.writeState(state, to: targetURL)
            return
        }

        pendingPersistWorkItem?.cancel()
        let workItem = DispatchWorkItem {
            Self.writeState(state, to: targetURL)
        }
        pendingPersistWorkItem = workItem
        if debounced {
            persistQueue.asyncAfter(deadline: .now() + 0.25, execute: workItem)
        } else {
            persistQueue.async(execute: workItem)
        }
    }

    private nonisolated static func writeState(_ state: PersistedSwimFlowState, to url: URL) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(state)
            try data.write(to: url, options: .atomic)
        } catch {
            // 静默忽略写入异常
        }
    }
}
