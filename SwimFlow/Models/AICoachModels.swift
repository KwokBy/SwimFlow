import Foundation

// MARK: - 1. 个人现状、长期目标与约束（纯本地存储，初始化填写并在单次复盘时附带给教练）

enum SwimExperienceLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case beginner
    case intermediate
    case advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .beginner: return "入门起步"
        case .intermediate: return "规律进阶"
        case .advanced: return "高阶耐力"
        }
    }

    var subtitle: String {
        switch self {
        case .beginner: return "单次约 400~800m，正在稳定换气与节奏"
        case .intermediate: return "单次约 1000~1400m，百米 2'10~2'30"
        case .advanced: return "单次 1500m+，能跑包干间歇、百米 ≤ 2'05"
        }
    }
}

enum FitnessExperienceLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case beginner
    case intermediate
    case advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .beginner: return "健身新手"
        case .intermediate: return "规律训练"
        case .advanced: return "资深力量"
        }
    }

    var subtitle: String {
        switch self {
        case .beginner: return "刚开始力量/核心，注重动作标准与体能建立"
        case .intermediate: return "每周 2~3 次，熟悉基础分化或核心/HIIT"
        case .advanced: return "有成熟负重分化，追求渐进超负荷与专项协同"
        }
    }
}

enum PlanAdaptationScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case nextSessionOnly
    case updateRecurringPlan

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nextSessionOnly: return "仅动态调整下一次训练"
        case .updateRecurringPlan: return "更新常规固定计划"
        }
    }

    var subtitle: String {
        switch self {
        case .nextSessionOnly: return "只改下一次预约的训练并推手表，保留原本固定模板"
        case .updateRecurringPlan: return "把改进写入常规计划，之后每次都会按新强度练"
        }
    }
}

struct AthleteProfile: Codable, Equatable, Hashable, Sendable {
    var primaryGoals: String
    var selectedGoalTags: [String]
    var currentStatusSummary: String
    var selectedSports: [WorkoutCategory]
    var swimLevel: SwimExperienceLevel
    var fitnessLevel: FitnessExperienceLevel
    /// 游泳每周可练日与偏好时段（支持与健身同日双练，如中午健身 + 晚上游泳）
    var swimWeekdays: [Weekday]
    var swimPreferredHour: Int
    var swimPreferredMinute: Int
    /// 健身每周可练日与偏好时段
    var fitnessWeekdays: [Weekday]
    var fitnessPreferredHour: Int
    var fitnessPreferredMinute: Int
    /// 兼容旧字段：合并后的所有可练日
    var weeklyAvailableDays: [Weekday]
    var selectedPoolLengths: [PoolLength]
    var preferredPoolLength: PoolLength
    var selectedEquipmentTags: [String]
    var fitnessEquipment: String
    var selectedInjuryTags: [String]
    var injuryOrLimitations: String
    var preferredHour: Int
    var preferredMinute: Int

    enum CodingKeys: String, CodingKey {
        case primaryGoals, selectedGoalTags, currentStatusSummary, selectedSports, swimLevel, fitnessLevel
        case swimWeekdays, swimPreferredHour, swimPreferredMinute
        case fitnessWeekdays, fitnessPreferredHour, fitnessPreferredMinute
        case weeklyAvailableDays, selectedPoolLengths, preferredPoolLength
        case selectedEquipmentTags, fitnessEquipment, selectedInjuryTags, injuryOrLimitations
        case preferredHour, preferredMinute
    }

    init(
        primaryGoals: String = "提升自由泳有氧耐力与划水效率（降低 SWOLF），每周配合力量/核心训练强健体能并预防肩伤。",
        selectedGoalTags: [String] = ["提升自由泳配速与划效", "强背护肩"],
        currentStatusSummary: String = "目前每次游泳约 1000m，每周配合 2~3 次力量或核心训练，工作日可中午健身、晚上游泳。",
        selectedSports: [WorkoutCategory] = [.poolSwim, .traditionalStrength, .core],
        swimLevel: SwimExperienceLevel = .intermediate,
        fitnessLevel: FitnessExperienceLevel = .intermediate,
        swimWeekdays: [Weekday] = [.tuesday, .thursday, .saturday],
        swimPreferredHour: Int = 19,
        swimPreferredMinute: Int = 30,
        fitnessWeekdays: [Weekday] = [.monday, .tuesday, .thursday, .friday],
        fitnessPreferredHour: Int = 12,
        fitnessPreferredMinute: Int = 15,
        weeklyAvailableDays: [Weekday]? = nil,
        selectedPoolLengths: [PoolLength] = [.short25m],
        preferredPoolLength: PoolLength = .short25m,
        selectedEquipmentTags: [String] = ["商业健身房", "自由重量(哑铃/杠铃)"],
        fitnessEquipment: String = "商业健身房 · 自由重量与固定器械",
        selectedInjuryTags: [String] = ["无明显伤病"],
        injuryOrLimitations: String = "无明显伤病；游泳前注意充分热身肩袖",
        preferredHour: Int? = nil,
        preferredMinute: Int? = nil
    ) {
        self.primaryGoals = primaryGoals
        self.selectedGoalTags = selectedGoalTags
        self.currentStatusSummary = currentStatusSummary
        self.selectedSports = selectedSports.isEmpty ? [.poolSwim] : selectedSports
        self.swimLevel = swimLevel
        self.fitnessLevel = fitnessLevel
        self.swimWeekdays = swimWeekdays.sorted()
        self.swimPreferredHour = min(23, max(0, preferredHour ?? swimPreferredHour))
        self.swimPreferredMinute = min(59, max(0, preferredMinute ?? swimPreferredMinute))
        self.fitnessWeekdays = fitnessWeekdays.sorted()
        self.fitnessPreferredHour = min(23, max(0, fitnessPreferredHour))
        self.fitnessPreferredMinute = min(59, max(0, fitnessPreferredMinute))

        let mergedDays = weeklyAvailableDays ?? Array(Set(swimWeekdays + fitnessWeekdays)).sorted()
        self.weeklyAvailableDays = mergedDays.isEmpty ? [.tuesday, .thursday, .saturday] : mergedDays.sorted()

        let pools = selectedPoolLengths.isEmpty ? [preferredPoolLength] : selectedPoolLengths
        self.selectedPoolLengths = pools
        self.preferredPoolLength = pools.first ?? preferredPoolLength

        self.selectedEquipmentTags = selectedEquipmentTags
        self.fitnessEquipment = fitnessEquipment
        self.selectedInjuryTags = selectedInjuryTags
        self.injuryOrLimitations = injuryOrLimitations
        self.preferredHour = min(23, max(0, preferredHour ?? swimPreferredHour))
        self.preferredMinute = min(59, max(0, preferredMinute ?? swimPreferredMinute))
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AthleteProfile()
        primaryGoals = try c.decodeIfPresent(String.self, forKey: .primaryGoals) ?? defaults.primaryGoals
        selectedGoalTags = try c.decodeIfPresent([String].self, forKey: .selectedGoalTags) ?? defaults.selectedGoalTags
        currentStatusSummary = try c.decodeIfPresent(String.self, forKey: .currentStatusSummary) ?? defaults.currentStatusSummary
        selectedSports = try c.decodeIfPresent([WorkoutCategory].self, forKey: .selectedSports) ?? defaults.selectedSports
        swimLevel = try c.decodeIfPresent(SwimExperienceLevel.self, forKey: .swimLevel) ?? .intermediate
        fitnessLevel = try c.decodeIfPresent(FitnessExperienceLevel.self, forKey: .fitnessLevel) ?? .intermediate

        let legacyDays = (try c.decodeIfPresent([Weekday].self, forKey: .weeklyAvailableDays) ?? defaults.weeklyAvailableDays).sorted()
        let legacyHour = min(23, max(0, try c.decodeIfPresent(Int.self, forKey: .preferredHour) ?? 19))
        let legacyMinute = min(59, max(0, try c.decodeIfPresent(Int.self, forKey: .preferredMinute) ?? 30))

        swimWeekdays = (try c.decodeIfPresent([Weekday].self, forKey: .swimWeekdays) ?? defaults.swimWeekdays).sorted()
        swimPreferredHour = min(23, max(0, try c.decodeIfPresent(Int.self, forKey: .swimPreferredHour) ?? legacyHour))
        swimPreferredMinute = min(59, max(0, try c.decodeIfPresent(Int.self, forKey: .swimPreferredMinute) ?? legacyMinute))
        fitnessWeekdays = (try c.decodeIfPresent([Weekday].self, forKey: .fitnessWeekdays) ?? defaults.fitnessWeekdays).sorted()
        fitnessPreferredHour = min(23, max(0, try c.decodeIfPresent(Int.self, forKey: .fitnessPreferredHour) ?? 12))
        fitnessPreferredMinute = min(59, max(0, try c.decodeIfPresent(Int.self, forKey: .fitnessPreferredMinute) ?? 15))
        weeklyAvailableDays = legacyDays

        let decodedPool = try c.decodeIfPresent(PoolLength.self, forKey: .preferredPoolLength) ?? .short25m
        let decodedPools = try c.decodeIfPresent([PoolLength].self, forKey: .selectedPoolLengths) ?? [decodedPool]
        selectedPoolLengths = decodedPools.isEmpty ? [decodedPool] : decodedPools
        preferredPoolLength = selectedPoolLengths.first ?? decodedPool

        selectedEquipmentTags = try c.decodeIfPresent([String].self, forKey: .selectedEquipmentTags) ?? defaults.selectedEquipmentTags
        fitnessEquipment = try c.decodeIfPresent(String.self, forKey: .fitnessEquipment) ?? defaults.fitnessEquipment
        selectedInjuryTags = try c.decodeIfPresent([String].self, forKey: .selectedInjuryTags) ?? defaults.selectedInjuryTags
        injuryOrLimitations = try c.decodeIfPresent(String.self, forKey: .injuryOrLimitations) ?? defaults.injuryOrLimitations
        preferredHour = legacyHour
        preferredMinute = legacyMinute
    }

    var formattedPreferredTime: String {
        String(format: "%02d:%02d", preferredHour, preferredMinute)
    }

    var formattedSwimTime: String {
        String(format: "%02d:%02d", swimPreferredHour, swimPreferredMinute)
    }

    var formattedFitnessTime: String {
        String(format: "%02d:%02d", fitnessPreferredHour, fitnessPreferredMinute)
    }

    var includesSwimming: Bool {
        selectedSports.contains(where: \.isSwimming)
    }

    var includesFitness: Bool {
        selectedSports.contains(where: \.isFitness)
    }

    /// 自动识别同日双练的日子（例如同一天中午健身 + 晚上游泳）
    var sameDayDoubleSessionDays: [Weekday] {
        guard includesSwimming && includesFitness else { return [] }
        return Array(Set(swimWeekdays).intersection(Set(fitnessWeekdays))).sorted()
    }

    /// 合并所有有效可练日（同步给旧字段与 AI 上下文）
    var combinedAvailableDays: [Weekday] {
        var set = Set<Weekday>()
        if includesSwimming { set.formUnion(swimWeekdays) }
        if includesFitness { set.formUnion(fitnessWeekdays) }
        return set.isEmpty ? weeklyAvailableDays : Array(set).sorted()
    }
}

// MARK: - 2. 身体恢复状态快照（来自本地 Apple Watch + HealthKit）

struct BodyReadinessSnapshot: Codable, Equatable, Hashable, Sendable {
    var capturedAt: Date
    /// 最新静息心率（bpm）
    var restingHeartRateBPM: Double?
    /// 近 7 天平均静息心率（bpm）
    var restingHeartRate7DayAvgBPM: Double?
    /// 最新心率变异性 HRV SDNN（ms，越高通常恢复越好）
    var hrvSDNNMs: Double?
    /// 近 7 天平均 HRV（ms）
    var hrv7DayAvgMs: Double?
    /// 昨晚有效睡眠时长（小时）
    var lastNightSleepHours: Double?
    /// 近 7 天平均睡眠时长（小时）
    var sleep7DayAvgHours: Double?
    /// 最新体重（kg）
    var bodyMassKg: Double?
    /// 最新有氧适能 VO2Max（mL/kg·min）
    var vo2Max: Double?
    var isSampleData: Bool

    init(
        capturedAt: Date = Date(),
        restingHeartRateBPM: Double? = nil,
        restingHeartRate7DayAvgBPM: Double? = nil,
        hrvSDNNMs: Double? = nil,
        hrv7DayAvgMs: Double? = nil,
        lastNightSleepHours: Double? = nil,
        sleep7DayAvgHours: Double? = nil,
        bodyMassKg: Double? = nil,
        vo2Max: Double? = nil,
        isSampleData: Bool = false
    ) {
        self.capturedAt = capturedAt
        self.restingHeartRateBPM = restingHeartRateBPM
        self.restingHeartRate7DayAvgBPM = restingHeartRate7DayAvgBPM
        self.hrvSDNNMs = hrvSDNNMs
        self.hrv7DayAvgMs = hrv7DayAvgMs
        self.lastNightSleepHours = lastNightSleepHours
        self.sleep7DayAvgHours = sleep7DayAvgHours
        self.bodyMassKg = bodyMassKg
        self.vo2Max = vo2Max
        self.isSampleData = isSampleData
    }

    var hasAnyMetric: Bool {
        restingHeartRateBPM != nil ||
        hrvSDNNMs != nil ||
        lastNightSleepHours != nil ||
        bodyMassKg != nil ||
        vo2Max != nil
    }

    /// 简明恢复状态定性评估
    var readinessSummaryLabel: String {
        var warnings = 0
        if let sleep = lastNightSleepHours, sleep < 6.0 { warnings += 1 }
        if let hrv = hrvSDNNMs, let avg = hrv7DayAvgMs, avg > 0, hrv < avg * 0.85 { warnings += 1 }
        if let rhr = restingHeartRateBPM, let avg = restingHeartRate7DayAvgBPM, avg > 0, rhr > avg + 5 { warnings += 1 }

        if !hasAnyMetric { return "待连接 Apple 健康" }
        switch warnings {
        case 0: return "恢复良好"
        case 1: return "轻度疲劳"
        default: return "疲劳偏高 · 建议减量"
        }
    }

    /// 紧凑 1 行指标摘要（用于复盘页顶部状态条）
    var compactMetricsLine: String {
        var parts: [String] = []
        if let hrv = hrvSDNNMs { parts.append("HRV \(Int(hrv.rounded()))ms") }
        if let rhr = restingHeartRateBPM { parts.append("静息 \(Int(rhr.rounded()))") }
        if let sleep = lastNightSleepHours { parts.append(String(format: "睡眠 %.1fh", sleep)) }
        if parts.isEmpty, let vo2 = vo2Max { parts.append(String(format: "VO2 %.1f", vo2)) }
        return parts.isEmpty ? "点按查看身体指标与长期目标" : parts.joined(separator: " · ")
    }
}

// MARK: - 3. 单次训练主观体感反馈（RPE 1-10 + 身体标签）

struct WorkoutSubjectiveFeedback: Codable, Equatable, Hashable, Sendable {
    /// 自感用力程度 RPE（1 非常轻松 ~ 10 极限力竭）
    var rpe: Int
    /// 选中的快捷体感标签
    var tags: [String]
    /// 自由文字备注
    var note: String
    var updatedAt: Date

    init(
        rpe: Int = 6,
        tags: [String] = [],
        note: String = "",
        updatedAt: Date = Date()
    ) {
        self.rpe = min(10, max(1, rpe))
        self.tags = tags
        self.note = note
        self.updatedAt = updatedAt
    }

    static let quickTags: [String] = [
        "状态极佳",
        "呼吸顺畅",
        "节奏稳定",
        "肩部发紧",
        "腿部发酸",
        "后程掉速",
        "核心疲劳",
        "睡眠不足"
    ]

    static func rpeShortLabel(for value: Int) -> String {
        switch value {
        case 1...3: return "轻松恢复"
        case 4...5: return "舒适有氧"
        case 6...7: return "有效训练"
        case 8...9: return "高强偏累"
        default: return "极限力竭"
        }
    }
}

// MARK: - 4. 单次训练无状态分析请求体（发给云端无状态网关，云端不存储）

struct SingleWorkoutAnalyzeRequest: Codable, Sendable {
    struct SwimLapPayload: Codable, Sendable {
        let lapIndex: Int
        let stroke: String
        let distanceMeters: Double
        let durationSeconds: Double
        let strokeCount: Double
        let pacePer100m: String?
        let strokeRateSPM: Double?
        let swolf: Double?
    }

    struct StrokeBreakdownPayload: Codable, Sendable {
        let stroke: String
        let lapCount: Int
        let distanceMeters: Double
        let avgPacePer100m: String?
        let avgStrokeRateSPM: Double?
        let avgSwolf: Double?
    }

    struct HeartRateZonePayload: Codable, Sendable {
        let zoneNumber: Int
        let title: String
        let bpmRangeLabel: String
        let minutes: Double
    }

    struct SegmentPayload: Codable, Sendable {
        let index: Int
        let durationSeconds: Double
        let averageHeartRateBPM: Double?
    }

    struct WorkoutMetricsPayload: Codable, Sendable {
        let date: String
        let category: String
        let durationSeconds: Double
        let activeEnergyKcal: Double?
        let avgHeartRateBPM: Double?
        let maxHeartRateBPM: Double?
        let totalDistanceMeters: Double?
        let poolLengthMeters: Double?
        let lapCount: Int?
        let totalStrokes: Double?
        let avgPacePer100m: String?
        let avgStrokeRateSPM: Double?
        let firstHalfStrokeRateSPM: Double?
        let secondHalfStrokeRateSPM: Double?
        let avgSwolf: Double?
        let strokeBreakdowns: [StrokeBreakdownPayload]?
        let laps: [SwimLapPayload]?
        let kcalPerMinute: Double?
        let heartRateZones: [HeartRateZonePayload]?
        let segments: [SegmentPayload]?
        let completionRatio: Double?
    }

    struct MatchedPlanContext: Codable, Sendable {
        let name: String
        let category: String
        let focus: String
        let summary: String
        let poolLengthMeters: Int?
        let totalDistanceMeters: Int?
        let totalWorkSets: Int?
        let estimatedMinutes: Int?
        let structureSummary: String
    }

    struct NextUpcomingSessionContext: Codable, Sendable {
        let scheduledDate: String
        let planName: String
        let category: String
        let focus: String
        let poolLengthMeters: Int?
        let totalDistanceMeters: Int?
        let totalWorkSets: Int?
        let estimatedMinutes: Int?
        let structureSummary: String
    }

    struct SubjectiveFeedbackContext: Codable, Sendable {
        let rpe: Int
        let rpeLabel: String
        let tags: [String]
        let note: String
    }

    struct BodyReadinessContext: Codable, Sendable {
        let restingHeartRateBPM: Double?
        let restingHeartRate7DayAvgBPM: Double?
        let hrvSDNNMs: Double?
        let hrv7DayAvgMs: Double?
        let lastNightSleepHours: Double?
        let sleep7DayAvgHours: Double?
        let bodyMassKg: Double?
        let vo2Max: Double?
        let summaryLabel: String
    }

    struct AthleteProfileContext: Codable, Sendable {
        let primaryGoals: String
        let currentStatusSummary: String
        let selectedSports: [String]
        let swimLevel: String
        let fitnessLevel: String
        let weeklyAvailableDays: [String]
        let swimWeekdays: [String]
        let swimPreferredTime: String
        let fitnessWeekdays: [String]
        let fitnessPreferredTime: String
        let sameDayDoubleSessionDays: [String]
        let preferredTime: String
        let preferredPoolLengthMeters: Int
        let availablePoolLengthsMeters: [Int]
        let fitnessEquipment: String
        let injuryOrLimitations: String
    }

    let workout: WorkoutMetricsPayload
    let matchedPlan: MatchedPlanContext?
    let nextUpcomingSession: NextUpcomingSessionContext?
    let subjectiveFeedback: SubjectiveFeedbackContext?
    let bodyReadiness: BodyReadinessContext?
    let athleteProfile: AthleteProfileContext?
    let userQuestion: String?
}

// MARK: - 4.5 初始化专属计划请求与响应（无状态）

struct OnboardingPlanRequest: Codable, Sendable {
    struct HealthSummary: Codable, Sendable {
        let recentWorkoutCount: Int
        let recentSwimCount: Int
        let recentFitnessCount: Int
        let avgSwimDistanceMeters: Double?
        let avgSwimSwolf: Double?
        let avgSwimPacePer100m: String?
        let bodyReadiness: SingleWorkoutAnalyzeRequest.BodyReadinessContext?
    }

    let athleteProfile: SingleWorkoutAnalyzeRequest.AthleteProfileContext
    let healthSummary: HealthSummary?
}

struct OnboardingPlanResponse: Codable, Equatable, Sendable {
    let model: String
    let generatedAt: String
    let welcomeSummary: String
    let readinessNote: String
    let proposal: AICoachProposal
}

// MARK: - 5. 单次训练 AI 教练复盘报告（本地缓存到对应 recordId）

struct WorkoutAnalysisReport: Codable, Equatable, Hashable, Sendable {
    var model: String
    var analyzedAt: String
    var headline: String
    var score: Int
    var scoreLabel: String
    var overallSummary: String
    var highlights: [String]
    var improvements: [String]
    var recoveryAdvice: String
    var nextSessionFocus: String
    var suggestedPlanUpdate: AICoachProposal?
    /// 本地额外记录：发起本次分析时的用户追问与 RPE
    var askedQuestion: String?
    var rpeAtAnalysis: Int?

    enum CodingKeys: String, CodingKey {
        case model, analyzedAt, headline, score, scoreLabel
        case overallSummary, highlights, improvements, recoveryAdvice, nextSessionFocus
        case suggestedPlanUpdate, askedQuestion, rpeAtAnalysis
    }

    init(
        model: String,
        analyzedAt: String,
        headline: String,
        score: Int,
        scoreLabel: String,
        overallSummary: String,
        highlights: [String],
        improvements: [String],
        recoveryAdvice: String,
        nextSessionFocus: String,
        suggestedPlanUpdate: AICoachProposal? = nil,
        askedQuestion: String? = nil,
        rpeAtAnalysis: Int? = nil
    ) {
        self.model = model
        self.analyzedAt = analyzedAt
        self.headline = headline
        self.score = min(100, max(0, score))
        self.scoreLabel = scoreLabel
        self.overallSummary = overallSummary
        self.highlights = highlights
        self.improvements = improvements
        self.recoveryAdvice = recoveryAdvice
        self.nextSessionFocus = nextSessionFocus
        self.suggestedPlanUpdate = suggestedPlanUpdate
        self.askedQuestion = askedQuestion
        self.rpeAtAnalysis = rpeAtAnalysis
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? "gemini-3.5-flash-lite"
        analyzedAt = try c.decodeIfPresent(String.self, forKey: .analyzedAt) ?? ISO8601DateFormatter().string(from: Date())
        headline = try c.decodeIfPresent(String.self, forKey: .headline) ?? "单次训练复盘已完成"
        score = min(100, max(0, try c.decodeIfPresent(Int.self, forKey: .score) ?? 80))
        scoreLabel = try c.decodeIfPresent(String.self, forKey: .scoreLabel) ?? "完成度良好"
        overallSummary = try c.decode(String.self, forKey: .overallSummary)
        highlights = try c.decodeIfPresent([String].self, forKey: .highlights) ?? []
        improvements = try c.decodeIfPresent([String].self, forKey: .improvements) ?? []
        recoveryAdvice = try c.decodeIfPresent(String.self, forKey: .recoveryAdvice) ?? ""
        nextSessionFocus = try c.decodeIfPresent(String.self, forKey: .nextSessionFocus) ?? ""
        suggestedPlanUpdate = try c.decodeIfPresent(AICoachProposal.self, forKey: .suggestedPlanUpdate)
        askedQuestion = try c.decodeIfPresent(String.self, forKey: .askedQuestion)
        rpeAtAnalysis = try c.decodeIfPresent(Int.self, forKey: .rpeAtAnalysis)
    }
}

// MARK: - 6. AI 教练下一次训练微调方案（严格兼容 Apple Watch WorkoutKit）

struct AICoachProposal: Codable, Equatable, Hashable, Sendable {
    let summary: String
    let readinessAdvice: String
    let changeHighlights: [String]
    let recommendedScope: PlanAdaptationScope?
    let plansToUpsert: [AIProposedPlan]
    let weeklySchedule: [AIProposedScheduleRule]?
    let replaceAllWeeklyRules: Bool?

    enum CodingKeys: String, CodingKey {
        case summary, readinessAdvice, changeHighlights, recommendedScope
        case plansToUpsert, weeklySchedule, replaceAllWeeklyRules
    }

    init(
        summary: String,
        readinessAdvice: String = "",
        changeHighlights: [String] = [],
        recommendedScope: PlanAdaptationScope? = .nextSessionOnly,
        plansToUpsert: [AIProposedPlan] = [],
        weeklySchedule: [AIProposedScheduleRule]? = nil,
        replaceAllWeeklyRules: Bool? = false
    ) {
        self.summary = summary
        self.readinessAdvice = readinessAdvice
        self.changeHighlights = changeHighlights
        self.recommendedScope = recommendedScope
        self.plansToUpsert = plansToUpsert
        self.weeklySchedule = weeklySchedule
        self.replaceAllWeeklyRules = replaceAllWeeklyRules
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? "基于本次单次复盘微调的下一次训练方案"
        readinessAdvice = try c.decodeIfPresent(String.self, forKey: .readinessAdvice) ?? ""
        changeHighlights = try c.decodeIfPresent([String].self, forKey: .changeHighlights) ?? []
        recommendedScope = try c.decodeIfPresent(PlanAdaptationScope.self, forKey: .recommendedScope)
        plansToUpsert = try c.decodeIfPresent([AIProposedPlan].self, forKey: .plansToUpsert) ?? []
        weeklySchedule = try c.decodeIfPresent([AIProposedScheduleRule].self, forKey: .weeklySchedule)
        replaceAllWeeklyRules = try c.decodeIfPresent(Bool.self, forKey: .replaceAllWeeklyRules)
    }

    var resolvedRecommendedScope: PlanAdaptationScope {
        recommendedScope ?? .nextSessionOnly
    }

    var isActionable: Bool {
        !plansToUpsert.isEmpty || !(weeklySchedule ?? []).isEmpty
    }
}

struct AIProposedPlan: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String { "\(category)-\(name)" }

    let replaceExistingPlanName: String?
    let name: String
    let category: String
    let focus: String?
    let summary: String?
    let poolLengthMeters: Int?
    let warmup: AIProposedStep?
    let blocks: [AIProposedBlock]
    let cooldown: AIProposedStep?

    func toSwimPlan(preservingId: UUID? = nil) -> SwimPlan {
        let resolvedCategory = Self.parseCategory(category)
        let resolvedFocus = Self.parseFocus(focus, for: resolvedCategory)
        let resolvedPool: PoolLength = (poolLengthMeters == 50) ? .olympic50m : (poolLengthMeters == 20 ? .compact20m : .short25m)

        let convertedWarmup = warmup?.toSwimStep(category: resolvedCategory, defaultPurpose: .work)
        let convertedCooldown = cooldown?.toSwimStep(category: resolvedCategory, defaultPurpose: .work)
        var convertedBlocks = blocks.compactMap { block -> SwimIntervalBlock? in
            let steps = block.steps.map { $0.toSwimStep(category: resolvedCategory, defaultPurpose: .work) }
            guard !steps.isEmpty else { return nil }
            return SwimIntervalBlock(
                title: block.title.isEmpty ? "主项训练" : block.title,
                iterations: max(1, min(30, block.iterations)),
                steps: steps
            )
        }
        if convertedBlocks.isEmpty {
            let fallbackStep = resolvedCategory.isFitness
                ? SwimStepItem(purpose: .work, stroke: .choice, goal: .open, note: "", exerciseName: "主项训练", muscleGroup: .fullBody, targetReps: 12)
                : SwimStepItem(purpose: .work, stroke: .freestyle, goal: .distance(meters: 100), note: "匀速游进")
            convertedBlocks = [SwimIntervalBlock(title: "主项", iterations: 4, steps: [fallbackStep])]
        }

        return SwimPlan(
            id: preservingId ?? UUID(),
            category: resolvedCategory,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "AI 微调计划" : name.trimmingCharacters(in: .whitespacesAndNewlines),
            summary: summary ?? "由 AI 教练基于单次复盘微调",
            focus: resolvedFocus,
            poolLength: resolvedPool,
            warmup: convertedWarmup,
            blocks: convertedBlocks,
            cooldown: convertedCooldown,
            updatedAt: Date(),
            isTemplateCopy: false
        )
    }

    private static func defaultFocus(for category: WorkoutCategory) -> PlanFocus {
        switch category {
        case .poolSwim: return .endurance
        case .traditionalStrength: return .hypertrophy
        case .functionalStrength: return .strength
        case .hiit: return .fatBurn
        case .core: return .coreStability
        }
    }

    private static func parseCategory(_ raw: String) -> WorkoutCategory {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = WorkoutCategory.allCases.first(where: { $0.rawValue.lowercased() == lower }) {
            return exact
        }
        if lower.contains("swim") || lower.contains("泳") { return .poolSwim }
        if lower.contains("hiit") || lower.contains("间歇") || lower.contains("燃脂") { return .hiit }
        if lower.contains("core") || lower.contains("核心") { return .core }
        if lower.contains("func") || lower.contains("功能") { return .functionalStrength }
        return .traditionalStrength
    }

    private static func parseFocus(_ raw: String?, for category: WorkoutCategory) -> PlanFocus {
        guard let raw else { return defaultFocus(for: category) }
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = PlanFocus.allCases.first(where: { $0.rawValue.lowercased() == lower }) {
            return exact
        }
        if lower.contains("inter") || lower.contains("包干") { return .interval }
        if lower.contains("tech") || lower.contains("技术") { return .technique }
        if lower.contains("medley") || lower.contains("混合") { return .medley }
        if lower.contains("fat") || lower.contains("燃脂") { return .fatBurn }
        if lower.contains("hyper") || lower.contains("增肌") { return .hypertrophy }
        if lower.contains("str") || lower.contains("力量") { return .strength }
        if lower.contains("core") || lower.contains("核心") { return .coreStability }
        return defaultFocus(for: category)
    }
}

struct AIProposedBlock: Codable, Equatable, Hashable, Sendable {
    let title: String
    let iterations: Int
    let steps: [AIProposedStep]
}

struct AIProposedStep: Codable, Equatable, Hashable, Sendable {
    let purpose: String?
    let stroke: String?
    let exerciseName: String?
    let muscleGroup: String?
    let targetReps: Int?
    let targetWeightKg: Double?
    let goalType: String?
    let meters: Int?
    let seconds: Int?
    let note: String?

    func toSwimStep(category: WorkoutCategory, defaultPurpose: SwimStepPurpose) -> SwimStepItem {
        let resolvedPurpose: SwimStepPurpose = {
            let lower = (purpose ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if lower.contains("recov") || lower.contains("rest") || lower.contains("休") {
                return .recovery
            }
            if lower.contains("work") || lower.contains("练") {
                return .work
            }
            return defaultPurpose
        }()

        let resolvedStroke = Self.parseStroke(stroke)
        let resolvedMuscle = Self.parseMuscleGroup(muscleGroup)
        let resolvedGoal = Self.parseGoal(
            goalType: goalType,
            meters: meters,
            seconds: seconds,
            category: category,
            purpose: resolvedPurpose
        )

        return SwimStepItem(
            purpose: resolvedPurpose,
            stroke: resolvedStroke,
            goal: resolvedGoal,
            note: note ?? "",
            exerciseName: exerciseName,
            muscleGroup: resolvedMuscle,
            targetReps: targetReps,
            targetWeightKg: targetWeightKg
        )
    }

    private static func parseStroke(_ raw: String?) -> SwimStroke {
        guard let raw else { return .freestyle }
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = SwimStroke.allCases.first(where: { $0.rawValue.lowercased() == lower }) {
            return exact
        }
        if lower.contains("breast") || lower.contains("蛙") { return .breaststroke }
        if lower.contains("back") || lower.contains("仰") { return .backstroke }
        if lower.contains("butter") || lower.contains("蝶") { return .butterfly }
        if lower.contains("medley") || lower.contains("im") || lower.contains("混") { return .individualMedley }
        if lower.contains("kick") || lower.contains("腿") { return .kick }
        if lower.contains("pull") || lower.contains("划") { return .pull }
        if lower.contains("choice") || lower.contains("自选") { return .choice }
        return .freestyle
    }

    private static func parseMuscleGroup(_ raw: String?) -> FitnessMuscleGroup? {
        guard let raw else { return nil }
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = FitnessMuscleGroup.allCases.first(where: { $0.rawValue.lowercased() == lower }) {
            return exact
        }
        if lower.contains("chest") || lower.contains("胸") { return .chest }
        if lower.contains("back") || lower.contains("背") { return .back }
        if lower.contains("leg") || lower.contains("腿") || lower.contains("臀") { return .legs }
        if lower.contains("shoulder") || lower.contains("肩") { return .shoulders }
        if lower.contains("arm") || lower.contains("臂") || lower.contains("二头") || lower.contains("三头") { return .arms }
        if lower.contains("core") || lower.contains("核心") || lower.contains("腹") { return .core }
        if lower.contains("mobil") || lower.contains("热身") || lower.contains("拉伸") { return .mobility }
        return .fullBody
    }

    private static func parseGoal(
        goalType: String?,
        meters: Int?,
        seconds: Int?,
        category: WorkoutCategory,
        purpose: SwimStepPurpose
    ) -> SwimStepGoal {
        let lower = (goalType ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if category.isFitness {
            if lower.contains("time") || (seconds ?? 0) > 0 && lower != "open" {
                return .time(seconds: max(5, seconds ?? (purpose == .recovery ? 90 : 45)))
            }
            if purpose == .recovery {
                return .time(seconds: max(10, seconds ?? 90))
            }
            return .open
        }

        if lower.contains("distancewithtime") || lower.contains("sendoff") || lower.contains("包干") {
            return .distanceWithTime(meters: max(25, meters ?? 100), seconds: max(30, seconds ?? 135))
        }
        if lower.contains("time") || (purpose == .recovery && (meters ?? 0) == 0) {
            return .time(seconds: max(5, seconds ?? 30))
        }
        if lower.contains("open") {
            return .open
        }
        if let meters, meters > 0 {
            if let seconds, seconds > 0, lower.isEmpty {
                return .distanceWithTime(meters: max(25, meters), seconds: max(30, seconds))
            }
            return .distance(meters: max(25, meters))
        }
        if let seconds, seconds > 0 {
            return .time(seconds: max(5, seconds))
        }
        return purpose == .recovery ? .time(seconds: 30) : .open
    }
}

struct AIProposedScheduleRule: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String { "\(planName)-\(weekdays.joined(separator: ","))-\(hour):\(minute)" }
    let planName: String
    let weekdays: [String]
    let hour: Int
    let minute: Int
    let reminderMinutesBefore: Int?

    var parsedWeekdays: [Weekday] {
        var result: [Weekday] = []
        for raw in weekdays {
            let token = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let mapped: Weekday? = {
                if token.hasPrefix("mon") || token.contains("一") { return .monday }
                if token.hasPrefix("tue") || token.contains("二") { return .tuesday }
                if token.hasPrefix("wed") || token.contains("三") { return .wednesday }
                if token.hasPrefix("thu") || token.contains("四") { return .thursday }
                if token.hasPrefix("fri") || token.contains("五") { return .friday }
                if token.hasPrefix("sat") || token.contains("六") { return .saturday }
                if token.hasPrefix("sun") || token.contains("日") || token.contains("天") { return .sunday }
                return nil
            }()
            if let mapped, !result.contains(mapped) {
                result.append(mapped)
            }
        }
        return result.sorted()
    }

    var parsedLeadTime: ReminderLeadTime {
        guard let mins = reminderMinutesBefore else { return .thirtyMinutes }
        switch mins {
        case ..<0: return .none
        case 0: return .atTime
        case 1...20: return .fifteenMinutes
        case 21...45: return .thirtyMinutes
        default: return .sixtyMinutes
        }
    }
}

// MARK: - 7. 本地 AI 教练采纳日志

struct AICoachSessionLog: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var date: Date
    var source: String
    var summary: String
    var readinessAdvice: String
    var changeHighlights: [String]
    var appliedPlanCount: Int
    var updatedScheduleCount: Int

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        source: String,
        summary: String,
        readinessAdvice: String,
        changeHighlights: [String],
        appliedPlanCount: Int,
        updatedScheduleCount: Int
    ) {
        self.id = id
        self.date = date
        self.source = source
        self.summary = summary
        self.readinessAdvice = readinessAdvice
        self.changeHighlights = changeHighlights
        self.appliedPlanCount = appliedPlanCount
        self.updatedScheduleCount = updatedScheduleCount
    }
}

struct AICoachApplyResult: Equatable, Sendable {
    let createdPlans: Int
    let updatedPlans: Int
    let appliedScheduleRules: Int
}
