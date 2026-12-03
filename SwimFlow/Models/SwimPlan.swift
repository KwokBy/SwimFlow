import Foundation

/// 训练难度/定位分类（兼容游泳与健身）
enum PlanFocus: String, Codable, CaseIterable, Identifiable, Sendable {
    case endurance
    case interval
    case technique
    case medley
    case fatBurn
    case hypertrophy
    case strength
    case coreStability

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .endurance: return "有氧耐力"
        case .interval: return "速度间歇"
        case .technique: return "技术分解"
        case .medley: return "混合节奏"
        case .fatBurn: return "高效燃脂"
        case .hypertrophy: return "增肌塑形"
        case .strength: return "力量突破"
        case .coreStability: return "核心稳定"
        }
    }

    var systemImage: String {
        switch self {
        case .endurance: return "heart.circle.fill"
        case .interval: return "flame.circle.fill"
        case .technique: return "scope"
        case .medley: return "waveform.path.ecg"
        case .fatBurn: return "bolt.heart.fill"
        case .hypertrophy: return "dumbbell.fill"
        case .strength: return "bolt.shield.fill"
        case .coreStability: return "figure.core.training"
        }
    }

    static func cases(for category: WorkoutCategory) -> [PlanFocus] {
        if category.isSwimming {
            return [.endurance, .interval, .technique, .medley, .fatBurn]
        } else {
            return [.hypertrophy, .strength, .fatBurn, .coreStability, .endurance]
        }
    }
}

/// 单个步骤的完成目标类型（与 Apple Watch WorkoutKit 游泳/健身目标一一对应）
enum SwimStepGoal: Codable, Equatable, Hashable, Sendable {
    /// 按距离完成（游泳专用，例如 200 米）
    case distance(meters: Int)
    /// 按时长完成（游泳/健身通用，例如 休息 90 秒、平板支撑 60 秒、HIIT 40 秒）
    case time(seconds: Int)
    /// 游泳「包干时间」：同时指定距离和发令间隔（如 100m / 2'10"）
    case distanceWithTime(meters: Int, seconds: Int)
    /// 开放目标（健身按次数完成一整组后手动切休息，或自由控制）
    case open

    var goalKind: GoalKind {
        switch self {
        case .distance: return .distance
        case .time: return .time
        case .distanceWithTime: return .distanceWithTime
        case .open: return .open
        }
    }

    enum GoalKind: String, CaseIterable, Identifiable, Sendable {
        case distance
        case time
        case distanceWithTime
        case open

        var id: String { rawValue }

        var title: String {
            switch self {
            case .distance: return "按距离"
            case .time: return "按时间"
            case .distanceWithTime: return "包干时间"
            case .open: return "开放目标"
            }
        }

        func displayTitle(for category: WorkoutCategory) -> String {
            if category.isFitness && self == .open {
                return "按次数完成（手动切组）"
            }
            return title
        }

        static func availableKinds(for category: WorkoutCategory) -> [GoalKind] {
            if category.isSwimming {
                return [.distance, .time, .distanceWithTime, .open]
            } else {
                // Apple Watch WorkoutKit 健身自定义训练原生支持 open（按组手动切）与 time（定时/休间倒计时）
                return [.open, .time]
            }
        }
    }

    var distanceMeters: Int {
        switch self {
        case .distance(let meters): return max(0, meters)
        case .distanceWithTime(let meters, _): return max(0, meters)
        case .time, .open: return 0
        }
    }

    func estimatedSeconds(for stroke: SwimStroke, isRecovery: Bool) -> Double {
        switch self {
        case .distance(let meters):
            return Double(meters) / 100.0 * stroke.estimatedSecondsPer100m
        case .time(let seconds):
            return Double(max(0, seconds))
        case .distanceWithTime(_, let seconds):
            return Double(max(0, seconds))
        case .open:
            return isRecovery ? 30 : 180
        }
    }

    func estimatedFitnessSeconds(targetReps: Int?, isRecovery: Bool) -> Double {
        switch self {
        case .time(let seconds):
            return Double(max(0, seconds))
        case .open, .distance, .distanceWithTime:
            if isRecovery { return 60 }
            let reps = max(6, targetReps ?? 10)
            // 常规力量动作平均每下约 4 秒（含离心控制）
            return Double(reps) * 4.0
        }
    }

    func formattedSummary(poolLength: Int, category: WorkoutCategory = .poolSwim) -> String {
        switch self {
        case .distance(let meters):
            if poolLength > 0, meters % poolLength == 0 {
                let laps = meters / poolLength
                return "\(meters)m（\(laps)趟）"
            }
            return "\(meters)m"
        case .time(let seconds):
            return SwimFormatting.formatDurationShort(seconds: seconds)
        case .distanceWithTime(let meters, let seconds):
            return "\(meters)m · 包干 \(SwimFormatting.formatClock(seconds: seconds))"
        case .open:
            return category.isFitness ? "做完手动切下组" : "开放目标"
        }
    }
}

/// 间歇步骤用途
enum SwimStepPurpose: String, Codable, CaseIterable, Identifiable, Sendable {
    case work
    case recovery

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .work: return "训练"
        case .recovery: return "休息"
        }
    }
}

/// 单个训练步骤（游泳：泳姿+目标；健身：动作名+肌群+次数/负重+目标）
struct SwimStepItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var purpose: SwimStepPurpose
    var stroke: SwimStroke
    var goal: SwimStepGoal
    /// 技术要点或强度提示（会拼接到 Apple Watch 步骤标题里）
    var note: String

    // MARK: 健身专属字段（向后兼容旧版游泳 JSON）
    var exerciseName: String?
    var muscleGroup: FitnessMuscleGroup?
    var targetReps: Int?
    var targetWeightKg: Double?

    init(
        id: UUID = UUID(),
        purpose: SwimStepPurpose = .work,
        stroke: SwimStroke = .freestyle,
        goal: SwimStepGoal = .distance(meters: 100),
        note: String = "",
        exerciseName: String? = nil,
        muscleGroup: FitnessMuscleGroup? = nil,
        targetReps: Int? = nil,
        targetWeightKg: Double? = nil
    ) {
        self.id = id
        self.purpose = purpose
        self.stroke = stroke
        self.goal = goal
        self.note = note
        self.exerciseName = exerciseName
        self.muscleGroup = muscleGroup
        self.targetReps = targetReps
        self.targetWeightKg = targetWeightKg
    }

    enum CodingKeys: String, CodingKey {
        case id, purpose, stroke, goal, note
        case exerciseName, muscleGroup, targetReps, targetWeightKg
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        purpose = try container.decode(SwimStepPurpose.self, forKey: .purpose)
        stroke = try container.decodeIfPresent(SwimStroke.self, forKey: .stroke) ?? .freestyle
        goal = try container.decode(SwimStepGoal.self, forKey: .goal)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        exerciseName = try container.decodeIfPresent(String.self, forKey: .exerciseName)
        muscleGroup = try container.decodeIfPresent(FitnessMuscleGroup.self, forKey: .muscleGroup)
        targetReps = try container.decodeIfPresent(Int.self, forKey: .targetReps)
        targetWeightKg = try container.decodeIfPresent(Double.self, forKey: .targetWeightKg)
    }

    /// 游泳用：同步到 Apple Watch 原生体能训练时展示的步骤标题
    var watchDisplayName: String {
        watchDisplayName(for: .poolSwim)
    }

    /// 通用：根据运动类型生成同步到 Apple Watch 屏幕的清晰步骤标题
    func watchDisplayName(for category: WorkoutCategory) -> String {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        if category.isSwimming {
            if purpose == .recovery {
                return trimmedNote.isEmpty ? "池边休息" : "休息 · \(trimmedNote)"
            }
            return trimmedNote.isEmpty ? stroke.displayName : "\(stroke.displayName) · \(trimmedNote)"
        }

        // 健身模式
        if purpose == .recovery {
            return trimmedNote.isEmpty ? "组间休息" : "组间休息 · \(trimmedNote)"
        }

        let name = (exerciseName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = name.isEmpty ? (muscleGroup?.displayName ?? "力量动作") : name

        var parts: [String] = [baseName]
        if let reps = targetReps, reps > 0 {
            parts.append("\(reps)次")
        }
        if let weight = targetWeightKg, weight > 0 {
            parts.append(SwimFormatting.formatWeight(kg: weight))
        }
        if !trimmedNote.isEmpty && parts.count <= 2 {
            parts.append(trimmedNote)
        }
        return parts.joined(separator: " · ")
    }

    /// 健身步骤的次数与负重摘要（用于 App 内展示）
    var fitnessLoadSummary: String? {
        guard purpose == .work else { return nil }
        var pieces: [String] = []
        if let reps = targetReps, reps > 0 {
            pieces.append("\(reps) 次")
        }
        if let weight = targetWeightKg, weight > 0 {
            pieces.append(SwimFormatting.formatWeight(kg: weight))
        }
        return pieces.isEmpty ? nil : pieces.joined(separator: " × ")
    }

    var estimatedSeconds: Double {
        estimatedSeconds(for: .poolSwim)
    }

    func estimatedSeconds(for category: WorkoutCategory) -> Double {
        if category.isSwimming {
            return goal.estimatedSeconds(for: stroke, isRecovery: purpose == .recovery)
        }
        return goal.estimatedFitnessSeconds(targetReps: targetReps, isRecovery: purpose == .recovery)
    }
}

/// 主训练块（游泳：一组可循环 N 次的间歇；健身：一个动作的 N 组或一个循环超级组）
struct SwimIntervalBlock: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var title: String
    var iterations: Int
    var steps: [SwimStepItem]

    init(
        id: UUID = UUID(),
        title: String = "主训练组",
        iterations: Int = 4,
        steps: [SwimStepItem] = [
            SwimStepItem(purpose: .work, stroke: .freestyle, goal: .distance(meters: 100), note: "稳定节奏"),
            SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 25), note: "调整呼吸")
        ]
    ) {
        self.id = id
        self.title = title
        self.iterations = max(1, iterations)
        self.steps = steps
    }

    var totalDistanceMeters: Int {
        let perRound = steps.reduce(0) { $0 + $1.goal.distanceMeters }
        return perRound * max(1, iterations)
    }

    /// 本块包含的有效训练组数（工作步骤数 × 循环组数）
    var totalWorkSets: Int {
        let workSteps = steps.filter { $0.purpose == .work }.count
        return workSteps * max(1, iterations)
    }

    var estimatedSeconds: Double {
        estimatedSeconds(for: .poolSwim)
    }

    func estimatedSeconds(for category: WorkoutCategory) -> Double {
        let perRound = steps.reduce(0.0) { $0 + $1.estimatedSeconds(for: category) }
        return perRound * Double(max(1, iterations))
    }
}

/// 一套完整的定制训练计划（支持泳池游泳与力量/HIIT/核心健身）
struct SwimPlan: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var category: WorkoutCategory
    var name: String
    var summary: String
    var focus: PlanFocus
    var poolLength: PoolLength
    var warmup: SwimStepItem?
    var blocks: [SwimIntervalBlock]
    var cooldown: SwimStepItem?
    var createdAt: Date
    var updatedAt: Date
    var isTemplateCopy: Bool

    init(
        id: UUID = UUID(),
        category: WorkoutCategory = .poolSwim,
        name: String,
        summary: String = "",
        focus: PlanFocus = .endurance,
        poolLength: PoolLength = .short25m,
        warmup: SwimStepItem? = SwimStepItem(purpose: .work, stroke: .freestyle, goal: .distance(meters: 200), note: "轻松热身"),
        blocks: [SwimIntervalBlock] = [SwimIntervalBlock()],
        cooldown: SwimStepItem? = SwimStepItem(purpose: .work, stroke: .choice, goal: .distance(meters: 100), note: "放松冷身"),
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isTemplateCopy: Bool = false
    ) {
        self.id = id
        self.category = category
        self.name = name
        self.summary = summary
        self.focus = focus
        self.poolLength = poolLength
        self.warmup = warmup
        self.blocks = blocks
        self.cooldown = cooldown
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isTemplateCopy = isTemplateCopy
    }

    enum CodingKeys: String, CodingKey {
        case id, category, name, summary, focus, poolLength
        case warmup, blocks, cooldown, createdAt, updatedAt, isTemplateCopy
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        // 老版本持久化的 JSON 没有 category 字段，默认恢复为泳池游泳
        category = try container.decodeIfPresent(WorkoutCategory.self, forKey: .category) ?? .poolSwim
        name = try container.decode(String.self, forKey: .name)
        summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
        focus = try container.decodeIfPresent(PlanFocus.self, forKey: .focus) ?? .endurance
        poolLength = try container.decodeIfPresent(PoolLength.self, forKey: .poolLength) ?? .short25m
        warmup = try container.decodeIfPresent(SwimStepItem.self, forKey: .warmup)
        blocks = try container.decodeIfPresent([SwimIntervalBlock].self, forKey: .blocks) ?? []
        cooldown = try container.decodeIfPresent(SwimStepItem.self, forKey: .cooldown)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        isTemplateCopy = try container.decodeIfPresent(Bool.self, forKey: .isTemplateCopy) ?? false
    }

    var isSwimming: Bool { category.isSwimming }
    var isFitness: Bool { category.isFitness }

    /// 游泳计划总距离（米）
    var totalDistanceMeters: Int {
        guard isSwimming else { return 0 }
        let warmupMeters = warmup?.goal.distanceMeters ?? 0
        let blocksMeters = blocks.reduce(0) { $0 + $1.totalDistanceMeters }
        let cooldownMeters = cooldown?.goal.distanceMeters ?? 0
        return warmupMeters + blocksMeters + cooldownMeters
    }

    /// 游泳总趟数
    var totalLaps: Int {
        guard isSwimming, poolLength.rawValue > 0 else { return 0 }
        return totalDistanceMeters / poolLength.rawValue
    }

    /// 健身计划总动作数（去重）与总有效训练组数
    var totalWorkSets: Int {
        blocks.reduce(0) { $0 + $1.totalWorkSets }
    }

    var totalExerciseCount: Int {
        let workSteps = blocks.flatMap(\.steps).filter { $0.purpose == .work }
        return max(blocks.count, workSteps.count)
    }

    /// 预估训练总时长（秒）
    var estimatedDurationSeconds: Double {
        let warmupSec = warmup?.estimatedSeconds(for: category) ?? 0
        let blocksSec = blocks.reduce(0.0) { $0 + $1.estimatedSeconds(for: category) }
        let cooldownSec = cooldown?.estimatedSeconds(for: category) ?? 0
        return warmupSec + blocksSec + cooldownSec
    }

    var estimatedMinutes: Int {
        max(1, Int((estimatedDurationSeconds / 60.0).rounded()))
    }

    /// 紧凑一行摘要（游泳显示距离+趟数，健身显示总组数+预估时长）
    var headlineMetricText: String {
        if isSwimming {
            return "\(totalDistanceMeters)m · \(totalLaps) 趟"
        } else {
            return "\(totalWorkSets) 组 · 约 \(estimatedMinutes) 分钟"
        }
    }

    /// 游泳计划涉及的主要泳姿
    var primaryStrokes: [SwimStroke] {
        var result: [SwimStroke] = []
        let appendStroke: (SwimStroke) -> Void = { stroke in
            if stroke != .choice, !result.contains(stroke) {
                result.append(stroke)
            }
        }
        if let warmup, warmup.purpose == .work {
            appendStroke(warmup.stroke)
        }
        for block in blocks {
            for step in block.steps where step.purpose == .work {
                appendStroke(step.stroke)
            }
        }
        if let cooldown, cooldown.purpose == .work {
            appendStroke(cooldown.stroke)
        }
        return result.isEmpty ? [.freestyle] : result
    }

    /// 健身计划涉及的主要目标肌群
    var primaryMuscleGroups: [FitnessMuscleGroup] {
        var result: [FitnessMuscleGroup] = []
        let appendGroup: (FitnessMuscleGroup?) -> Void = { group in
            guard let group, group != .mobility, !result.contains(group) else { return }
            result.append(group)
        }
        for block in blocks {
            for step in block.steps where step.purpose == .work {
                appendGroup(step.muscleGroup)
            }
        }
        if result.isEmpty {
            return category == .core ? [.core] : [.fullBody]
        }
        return result
    }

    /// 复制一份新的可编辑计划（重置所有 UUID）
    func duplicated(newName: String? = nil) -> SwimPlan {
        let now = Date()
        return SwimPlan(
            id: UUID(),
            category: category,
            name: newName ?? "\(name) 副本",
            summary: summary,
            focus: focus,
            poolLength: poolLength,
            warmup: warmup.map {
                SwimStepItem(
                    id: UUID(),
                    purpose: $0.purpose,
                    stroke: $0.stroke,
                    goal: $0.goal,
                    note: $0.note,
                    exerciseName: $0.exerciseName,
                    muscleGroup: $0.muscleGroup,
                    targetReps: $0.targetReps,
                    targetWeightKg: $0.targetWeightKg
                )
            },
            blocks: blocks.map { block in
                SwimIntervalBlock(
                    id: UUID(),
                    title: block.title,
                    iterations: block.iterations,
                    steps: block.steps.map {
                        SwimStepItem(
                            id: UUID(),
                            purpose: $0.purpose,
                            stroke: $0.stroke,
                            goal: $0.goal,
                            note: $0.note,
                            exerciseName: $0.exerciseName,
                            muscleGroup: $0.muscleGroup,
                            targetReps: $0.targetReps,
                            targetWeightKg: $0.targetWeightKg
                        )
                    }
                )
            },
            cooldown: cooldown.map {
                SwimStepItem(
                    id: UUID(),
                    purpose: $0.purpose,
                    stroke: $0.stroke,
                    goal: $0.goal,
                    note: $0.note,
                    exerciseName: $0.exerciseName,
                    muscleGroup: $0.muscleGroup,
                    targetReps: $0.targetReps,
                    targetWeightKg: $0.targetWeightKg
                )
            },
            createdAt: now,
            updatedAt: now,
            isTemplateCopy: true
        )
    }

    /// 新建一份默认空白健身计划骨架
    static func makeDefaultFitnessPlan(category: WorkoutCategory = .traditionalStrength) -> SwimPlan {
        let defaultExercise = category == .hiit ? "波比跳" : (category == .core ? "平板支撑" : "杠铃卧推")
        let defaultMuscle: FitnessMuscleGroup = category == .hiit ? .fullBody : (category == .core ? .core : .chest)
        let workGoal: SwimStepGoal = (category == .hiit || category == .core) ? .time(seconds: 45) : .open
        let restSeconds = category == .hiit ? 20 : (category == .core ? 30 : 90)

        return SwimPlan(
            category: category,
            name: "我的\(category.displayName)课",
            summary: "",
            focus: category == .hiit ? .fatBurn : (category == .core ? .coreStability : .hypertrophy),
            poolLength: .short25m,
            warmup: SwimStepItem(
                purpose: .work,
                stroke: .choice,
                goal: .time(seconds: 300),
                note: "动态关节激活与轻重量热身",
                exerciseName: "动态热身",
                muscleGroup: .mobility
            ),
            blocks: [
                SwimIntervalBlock(
                    title: defaultExercise,
                    iterations: 4,
                    steps: [
                        SwimStepItem(
                            purpose: .work,
                            stroke: .choice,
                            goal: workGoal,
                            note: "控制离心节奏",
                            exerciseName: defaultExercise,
                            muscleGroup: defaultMuscle,
                            targetReps: workGoal == .open ? 10 : nil,
                            targetWeightKg: category == .traditionalStrength ? 40 : nil
                        ),
                        SwimStepItem(
                            purpose: .recovery,
                            stroke: .choice,
                            goal: .time(seconds: restSeconds),
                            note: "补充水分 · 准备下组"
                        )
                    ]
                )
            ],
            cooldown: SwimStepItem(
                purpose: .work,
                stroke: .choice,
                goal: .time(seconds: 300),
                note: "目标肌群静态拉伸",
                exerciseName: "静态拉伸冷身",
                muscleGroup: .mobility
            )
        )
    }
}

/// 统一的运动数值格式化工具
enum SwimFormatting {
    static func formatClock(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%d:%02d", mins, secs)
    }

    static func formatDurationShort(seconds: Int) -> String {
        let clamped = max(0, seconds)
        if clamped < 60 {
            return "\(clamped)秒"
        }
        let mins = clamped / 60
        let secs = clamped % 60
        if secs == 0 {
            return "\(mins)分钟"
        }
        return "\(mins)分\(secs)秒"
    }

    static func formatDurationTotal(seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let mins = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, mins, secs)
        }
        return String(format: "%d:%02d", mins, secs)
    }

    /// 配速格式化（秒/100米 -> "2'05\"/100m"）
    static func formatPacePer100m(secondsPer100m: Double?) -> String {
        guard let pace = secondsPer100m, pace.isFinite, pace > 0 else {
            return "--"
        }
        let total = Int(pace.rounded())
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d'%02d\"/100m", mins, secs)
    }

    /// 划手频率格式化（次/分钟）
    static func formatStrokeRate(_ spm: Double?) -> String {
        guard let spm, spm.isFinite, spm > 0 else { return "--" }
        return String(format: "%.1f 次/分", spm)
    }

    /// SWOLF 格式化
    static func formatSwolf(_ swolf: Double?) -> String {
        guard let swolf, swolf.isFinite, swolf > 0 else { return "--" }
        return String(format: "%.0f", swolf)
    }

    /// 负重格式化（如 60kg / 12.5kg）
    static func formatWeight(kg: Double) -> String {
        if abs(kg.rounded() - kg) < 0.05 {
            return "\(Int(kg.rounded()))kg"
        }
        return String(format: "%.1fkg", kg)
    }
}
