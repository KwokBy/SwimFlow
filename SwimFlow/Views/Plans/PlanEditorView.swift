import SwiftUI

/// 双模自由编排编辑器：支持「泳池游泳」与「力量 / 功能性力量 / HIIT / 核心健身」
struct PlanEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var draft: SwimPlan
    @State private var hasWarmup: Bool
    @State private var warmupStep: SwimStepItem
    @State private var hasCooldown: Bool
    @State private var cooldownStep: SwimStepItem

    private let isNewPlan: Bool
    private let onSave: (SwimPlan) -> Void

    init(initialPlan: SwimPlan?, isNewPlan: Bool = false, onSave: @escaping (SwimPlan) -> Void) {
        self.isNewPlan = isNewPlan || (initialPlan == nil)
        self.onSave = onSave

        let base = initialPlan ?? SwimPlan(
            category: .poolSwim,
            name: "我的定制游泳课",
            summary: "",
            focus: .endurance,
            poolLength: .short25m
        )
        _draft = State(initialValue: base)
        _hasWarmup = State(initialValue: base.warmup != nil)
        _warmupStep = State(
            initialValue: base.warmup ?? (
                base.isSwimming
                    ? SwimStepItem(purpose: .work, stroke: .freestyle, goal: .distance(meters: 200), note: "轻松热身")
                    : SwimStepItem(purpose: .work, stroke: .choice, goal: .time(seconds: 300), note: "关节激活", exerciseName: "动态热身", muscleGroup: .mobility)
            )
        )
        _hasCooldown = State(initialValue: base.cooldown != nil)
        _cooldownStep = State(
            initialValue: base.cooldown ?? (
                base.isSwimming
                    ? SwimStepItem(purpose: .work, stroke: .choice, goal: .distance(meters: 100), note: "慢游放松")
                    : SwimStepItem(purpose: .work, stroke: .choice, goal: .time(seconds: 300), note: "静态拉伸", exerciseName: "拉伸冷身", muscleGroup: .mobility)
            )
        )
    }

    private var assembledPlan: SwimPlan {
        var result = draft
        result.warmup = hasWarmup ? warmupStep : nil
        result.cooldown = hasCooldown ? cooldownStep : nil
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                summaryMetricsSection
                basicInfoSection
                warmupSection
                blocksSection
                addBlockSection
                cooldownSection
            }
            .navigationTitle(isNewPlan ? "新建\(draft.category.displayName)计划" : "编辑训练计划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var finalPlan = assembledPlan
                        if finalPlan.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            finalPlan.name = "自定义\(finalPlan.category.displayName)"
                        }
                        onSave(finalPlan)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - 实时汇总条

    private var summaryMetricsSection: some View {
        Section {
            HStack {
                if assembledPlan.isSwimming {
                    metricCol(title: "总距离", value: "\(assembledPlan.totalDistanceMeters) m", alignment: .leading)
                    Spacer()
                    metricCol(title: "泳池趟数", value: "\(assembledPlan.totalLaps) 趟", alignment: .center)
                    Spacer()
                    metricCol(title: "预估耗时", value: "约 \(assembledPlan.estimatedMinutes) 分钟", alignment: .trailing)
                } else {
                    metricCol(title: "有效组数", value: "\(assembledPlan.totalWorkSets) 组", alignment: .leading)
                    Spacer()
                    metricCol(title: "动作块数", value: "\(assembledPlan.blocks.count) 块", alignment: .center)
                    Spacer()
                    metricCol(title: "预估耗时", value: "约 \(assembledPlan.estimatedMinutes) 分钟", alignment: .trailing)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func metricCol(title: String, value: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
        }
    }

    // MARK: - 基本信息

    private var basicInfoSection: some View {
        Section("基本信息") {
            Picker("运动类型", selection: $draft.category) {
                ForEach(WorkoutCategory.allCases) { cat in
                    Label(cat.displayName, systemImage: cat.systemImage).tag(cat)
                }
            }
            .onChange(of: draft.category) { oldValue, newValue in
                adaptGoalsWhenCategoryChanges(from: oldValue, to: newValue)
            }

            TextField("计划名称（同步到手表显示）", text: $draft.name)

            Picker("训练方向", selection: $draft.focus) {
                ForEach(PlanFocus.cases(for: draft.category)) { focus in
                    Text(focus.displayName).tag(focus)
                }
            }

            if draft.isSwimming {
                Picker("泳池长度", selection: $draft.poolLength) {
                    ForEach(PoolLength.allCases) { length in
                        Text(length.label).tag(length)
                    }
                }
            }

            TextField("计划说明 / 目标备注（选填）", text: $draft.summary, axis: .vertical)
                .lineLimit(2...4)
        }
    }

    // MARK: - 热身 / 主块 / 放松

    private var warmupSection: some View {
        Section("热身段") {
            Toggle("包含热身", isOn: $hasWarmup)
            if hasWarmup {
                StepEditorControls(
                    step: $warmupStep,
                    category: draft.category,
                    poolLength: draft.poolLength.rawValue,
                    allowPurposeToggle: false
                )
            }
        }
    }

    private var blocksSection: some View {
        ForEach($draft.blocks) { $block in
            Section {
                TextField(draft.isSwimming ? "训练块名称" : "动作/超级组名称（如：杠铃卧推）", text: $block.title)
                    .font(.subheadline.weight(.semibold))

                Stepper("循环组数：\(block.iterations) 组", value: $block.iterations, in: 1...30)

                ForEach($block.steps) { $step in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(step.purpose == .work ? (draft.isSwimming ? "游泳步骤" : "训练动作") : "组间休息")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(step.purpose == .work ? draft.category.tintColor : .mint)
                            Spacer()
                            if block.steps.count > 1 {
                                Button(role: .destructive) {
                                    block.steps.removeAll { $0.id == step.id }
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                }
                                .buttonStyle(.borderless)
                            }
                        }

                        StepEditorControls(
                            step: $step,
                            category: draft.category,
                            poolLength: draft.poolLength.rawValue,
                            allowPurposeToggle: true
                        )
                    }
                    .padding(.vertical, 4)
                }

                HStack {
                    Button {
                        if draft.isSwimming {
                            block.steps.append(
                                SwimStepItem(
                                    purpose: .work,
                                    stroke: .freestyle,
                                    goal: .distance(meters: draft.poolLength.rawValue * 4),
                                    note: ""
                                )
                            )
                        } else {
                            let isTimed = draft.category == .hiit || draft.category == .core
                            block.steps.append(
                                SwimStepItem(
                                    purpose: .work,
                                    stroke: .choice,
                                    goal: isTimed ? .time(seconds: 45) : .open,
                                    note: "",
                                    exerciseName: "新动作",
                                    muscleGroup: draft.category == .core ? .core : .fullBody,
                                    targetReps: isTimed ? nil : 12,
                                    targetWeightKg: nil
                                )
                            )
                        }
                    } label: {
                        Label(draft.isSwimming ? "加训练段" : "加动作", systemImage: "plus.circle")
                            .font(.footnote.weight(.medium))
                    }
                    .buttonStyle(.borderless)

                    Spacer()

                    Button {
                        block.steps.append(
                            SwimStepItem(
                                purpose: .recovery,
                                stroke: .choice,
                                goal: .time(seconds: draft.isSwimming ? 25 : (draft.category == .hiit ? 20 : 90)),
                                note: draft.isSwimming ? "池边呼吸" : "组间恢复"
                            )
                        )
                    } label: {
                        Label("加休息段", systemImage: "pause.circle")
                            .font(.footnote.weight(.medium))
                    }
                    .buttonStyle(.borderless)
                    .tint(.mint)
                }
            } header: {
                HStack {
                    Text(draft.isSwimming ? "主训练块 · \(block.totalDistanceMeters)m" : "动作块 · \(block.totalWorkSets) 组")
                    Spacer()
                    if draft.blocks.count > 1 {
                        Button("删除此块", role: .destructive) {
                            draft.blocks.removeAll { $0.id == block.id }
                        }
                        .font(.caption)
                    }
                }
            }
        }
    }

    private var addBlockSection: some View {
        Section {
            Button {
                if draft.isSwimming {
                    draft.blocks.append(
                        SwimIntervalBlock(
                            title: "主训练组 \(draft.blocks.count + 1)",
                            iterations: 4,
                            steps: [
                                SwimStepItem(purpose: .work, stroke: .freestyle, goal: .distance(meters: 100), note: ""),
                                SwimStepItem(purpose: .recovery, stroke: .choice, goal: .time(seconds: 25), note: "")
                            ]
                        )
                    )
                } else {
                    let isTimed = draft.category == .hiit || draft.category == .core
                    draft.blocks.append(
                        SwimIntervalBlock(
                            title: "训练动作 \(draft.blocks.count + 1)",
                            iterations: 4,
                            steps: [
                                SwimStepItem(
                                    purpose: .work,
                                    stroke: .choice,
                                    goal: isTimed ? .time(seconds: 45) : .open,
                                    note: "",
                                    exerciseName: "新动作",
                                    muscleGroup: draft.category == .core ? .core : .chest,
                                    targetReps: isTimed ? nil : 10,
                                    targetWeightKg: draft.category == .traditionalStrength ? 20 : nil
                                ),
                                SwimStepItem(
                                    purpose: .recovery,
                                    stroke: .choice,
                                    goal: .time(seconds: isTimed ? 20 : 90),
                                    note: "组间休息"
                                )
                            ]
                        )
                    )
                }
            } label: {
                Label(draft.isSwimming ? "新增一个主训练块" : "新增一个动作 / 组块", systemImage: "plus.rectangle.on.rectangle")
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var cooldownSection: some View {
        Section("放松段") {
            Toggle("包含冷身放松", isOn: $hasCooldown)
            if hasCooldown {
                StepEditorControls(
                    step: $cooldownStep,
                    category: draft.category,
                    poolLength: draft.poolLength.rawValue,
                    allowPurposeToggle: false
                )
            }
        }
    }

    /// 当用户切换大类（如游泳 <-> 健身）时，自动把不兼容的距离目标转为开放/时间目标
    private func adaptGoalsWhenCategoryChanges(from oldCategory: WorkoutCategory, to newCategory: WorkoutCategory) {
        let validFocuses = PlanFocus.cases(for: newCategory)
        if !validFocuses.contains(draft.focus), let first = validFocuses.first {
            draft.focus = first
        }
        guard oldCategory.isSwimming != newCategory.isSwimming else { return }

        if newCategory.isFitness {
            if warmupStep.goal.goalKind == .distance || warmupStep.goal.goalKind == .distanceWithTime {
                warmupStep.goal = .time(seconds: 300)
                warmupStep.exerciseName = "动态热身"
                warmupStep.muscleGroup = .mobility
            }
            if cooldownStep.goal.goalKind == .distance || cooldownStep.goal.goalKind == .distanceWithTime {
                cooldownStep.goal = .time(seconds: 300)
                cooldownStep.exerciseName = "静态拉伸"
                cooldownStep.muscleGroup = .mobility
            }
            for bIdx in draft.blocks.indices {
                for sIdx in draft.blocks[bIdx].steps.indices {
                    let kind = draft.blocks[bIdx].steps[sIdx].goal.goalKind
                    if kind == .distance || kind == .distanceWithTime {
                        draft.blocks[bIdx].steps[sIdx].goal = .open
                        if draft.blocks[bIdx].steps[sIdx].exerciseName == nil {
                            draft.blocks[bIdx].steps[sIdx].exerciseName = "力量动作"
                        }
                        if draft.blocks[bIdx].steps[sIdx].targetReps == nil {
                            draft.blocks[bIdx].steps[sIdx].targetReps = 10
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 单个步骤编辑控件（自适应游泳与健身）

private struct StepEditorControls: View {
    @Binding var step: SwimStepItem
    let category: WorkoutCategory
    let poolLength: Int
    let allowPurposeToggle: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if allowPurposeToggle {
                Picker("步骤性质", selection: $step.purpose) {
                    ForEach(SwimStepPurpose.allCases) { purpose in
                        Text(purpose.displayName).tag(purpose)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: step.purpose) { _, newValue in
                    if newValue == .recovery {
                        step.goal = .time(seconds: category.isSwimming ? 30 : (category == .hiit ? 20 : 90))
                    } else if category.isSwimming {
                        if case .time = step.goal {
                            step.goal = .distance(meters: poolLength * 4)
                        }
                    } else {
                        step.goal = (category == .hiit || category == .core) ? .time(seconds: 45) : .open
                    }
                }
            }

            if step.purpose == .work {
                if category.isSwimming {
                    Picker("泳姿 / 动作", selection: $step.stroke) {
                        ForEach(SwimStroke.allCases) { stroke in
                            Text(stroke.displayName).tag(stroke)
                        }
                    }
                } else {
                    TextField(
                        "动作名称（如：杠铃卧推、引体向上、平板支撑）",
                        text: Binding(
                            get: { step.exerciseName ?? "" },
                            set: { step.exerciseName = $0 }
                        )
                    )
                    .font(.subheadline)

                    Picker(
                        "目标肌群",
                        selection: Binding(
                            get: { step.muscleGroup ?? .fullBody },
                            set: { step.muscleGroup = $0 }
                        )
                    ) {
                        ForEach(FitnessMuscleGroup.allCases) { group in
                            Text(group.displayName).tag(group)
                        }
                    }
                }
            }

            let kinds = SwimStepGoal.GoalKind.availableKinds(for: category)
            Picker("目标模式", selection: goalKindBinding) {
                ForEach(kinds) { kind in
                    Text(kind.displayTitle(for: category)).tag(kind)
                }
            }

            goalDetailEditor

            // 健身工作步骤：目标次数 + 参考负重（会直接显示在 Apple Watch 上）
            if category.isFitness && step.purpose == .work {
                Stepper(
                    step.targetReps.map { $0 > 0 ? "目标次数：\($0) 次 / 组" : "目标次数：不限（按时长）" } ?? "目标次数：不限（按时长）",
                    value: Binding(
                        get: { step.targetReps ?? 0 },
                        set: { step.targetReps = $0 > 0 ? $0 : nil }
                    ),
                    in: 0...100,
                    step: 1
                )
                .font(.footnote)

                Stepper(
                    step.targetWeightKg.map { $0 > 0 ? "参考负重：\(SwimFormatting.formatWeight(kg: $0))" : "参考负重：自重 / 不限" } ?? "参考负重：自重 / 不限",
                    value: Binding(
                        get: { step.targetWeightKg ?? 0 },
                        set: { step.targetWeightKg = $0 > 0 ? $0 : nil }
                    ),
                    in: 0...300,
                    step: 2.5
                )
                .font(.footnote)
            }

            TextField(
                step.purpose == .recovery
                    ? "休息提示（如：调整呼吸 / 补充水分）"
                    : (category.isSwimming ? "技术要点（手表直接显示，如：高肘抓水）" : "动作要点（手表直接显示，如：沉肩夹背）"),
                text: $step.note
            )
            .font(.footnote)
        }
    }

    private var goalKindBinding: Binding<SwimStepGoal.GoalKind> {
        Binding(
            get: {
                let valid = SwimStepGoal.GoalKind.availableKinds(for: category)
                let current = step.goal.goalKind
                return valid.contains(current) ? current : (valid.first ?? .open)
            },
            set: { newKind in
                switch newKind {
                case .distance:
                    step.goal = .distance(meters: max(poolLength, 100))
                case .time:
                    step.goal = .time(seconds: step.purpose == .recovery ? (category.isSwimming ? 30 : 90) : (category.isSwimming ? 180 : 45))
                case .distanceWithTime:
                    step.goal = .distanceWithTime(meters: 100, seconds: 135)
                case .open:
                    step.goal = .open
                }
            }
        )
    }

    @ViewBuilder
    private var goalDetailEditor: some View {
        switch step.goal {
        case .distance(let meters) where category.isSwimming:
            Stepper(
                "目标距离：\(meters)m（\(poolLength > 0 ? meters / poolLength : 0) 趟）",
                value: Binding(
                    get: { meters },
                    set: { step.goal = .distance(meters: max(poolLength, $0)) }
                ),
                in: poolLength...3000,
                step: poolLength
            )
            .font(.footnote)

        case .time(let seconds):
            Stepper(
                "目标时长：\(SwimFormatting.formatDurationShort(seconds: seconds))",
                value: Binding(
                    get: { seconds },
                    set: { step.goal = .time(seconds: max(5, $0)) }
                ),
                in: 5...3600,
                step: seconds >= 120 ? 30 : 5
            )
            .font(.footnote)

        case .distanceWithTime(let meters, let seconds) where category.isSwimming:
            VStack(alignment: .leading, spacing: 6) {
                Stepper(
                    "每组距离：\(meters)m",
                    value: Binding(
                        get: { meters },
                        set: { step.goal = .distanceWithTime(meters: max(poolLength, $0), seconds: seconds) }
                    ),
                    in: poolLength...1000,
                    step: poolLength
                )
                .font(.footnote)

                Stepper(
                    "包干时间：\(SwimFormatting.formatClock(seconds: seconds))",
                    value: Binding(
                        get: { seconds },
                        set: { step.goal = .distanceWithTime(meters: meters, seconds: max(30, $0)) }
                    ),
                    in: 30...1200,
                    step: 5
                )
                .font(.footnote)

                Text("游完 \(meters)m 后剩余时间在池边休息，满 \(SwimFormatting.formatClock(seconds: seconds)) 手表震动提示下一组出发。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

        default:
            Text(category.isFitness ? "力量组做完设定次数后，在 Apple Watch 轻点/双击即可切入组间休息倒计时。" : "开放目标：在手表端按侧边/操作键手动切到下一步。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}
