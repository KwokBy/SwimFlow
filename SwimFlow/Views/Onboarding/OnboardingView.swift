import SwiftUI

/// 首次启动初始化引导页（丝滑无卡顿 + 全方位多选 + 原生支持同日双练如中午健身+晚上游泳）
struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var planStore: PlanStore
    @EnvironmentObject private var healthKitService: HealthKitService
    @EnvironmentObject private var workoutKitService: WorkoutKitService
    @EnvironmentObject private var notificationService: NotificationService
    @EnvironmentObject private var aiCoachService: AICoachService

    var isRerun: Bool = false

    @State private var step: Int = 0
    @State private var profile: AthleteProfile = AthleteProfile()
    @State private var swimTimeDate: Date = Date()
    @State private var fitnessTimeDate: Date = Date()

    // 第 3 步单项与一键同步状态
    @State private var isSyncingAndGenerating = false
    @State private var isSyncingHealth = false
    @State private var isSyncingWatch = false
    @State private var isGeneratingPlan = false
    @State private var healthSyncStatus: String = "点击右侧按钮授权并同步"
    @State private var healthSyncedDone = false
    @State private var watchSyncStatus: String = "点击右侧按钮授权手表与提醒"
    @State private var watchSyncedDone = false
    @State private var planGenStatus: String = "点击生成，或直接点下方一键全部完成"
    @State private var planGenDone = false
    @State private var resultBanner: String?
    @State private var finishedReadyToEnter = false

    private let sportOptions: [(category: WorkoutCategory, title: String, subtitle: String)] = [
        (.poolSwim, "泳池游泳", "自由泳/蛙泳/混合泳 · 划频与 SWOLF"),
        (.traditionalStrength, "传统力量", "健身房推拉腿 · 增肌护肩"),
        (.functionalStrength, "功能体能", "壶铃/自重复合 · 爆发与协同"),
        (.hiit, "HIIT 燃脂", "高强度间歇 · 心率区间提升"),
        (.core, "核心稳定", "泳姿流线型 · 护腰护肩")
    ]

    private let equipmentOptions = ["商业健身房", "自由重量(哑铃/杠铃)", "固定器械", "居家哑铃/弹力带", "徒手核心"]
    private let injuryQuickTags = ["无明显伤病", "肩部易紧", "膝盖敏感", "下背易酸", "手腕不适", "换气易喘"]
    private let goalQuickTags = [
        "提升自由泳配速与划效",
        "减脂塑形",
        "增肌强背",
        "强背护肩防伤",
        "1500m+ 耐力突破",
        "改善心肺与精力"
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                stepIndicatorBar
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 10)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        switch step {
                        case 0:
                            step1CurrentStatusView
                        case 1:
                            step2GoalsAndDualScheduleView
                        default:
                            step3OneTapSyncAndStartView
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                }
                .scrollDismissesKeyboard(.interactively)

                bottomActionBar
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(stepTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !isSyncingAndGenerating && !finishedReadyToEnter {
                        Button(isRerun ? "关闭" : "跳过") {
                            if !isRerun {
                                planStore.markOnboardingSkipped()
                            }
                            dismiss()
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                }
            }
            .onAppear {
                profile = planStore.athleteProfile
                swimTimeDate = makeTimeDate(hour: profile.swimPreferredHour, minute: profile.swimPreferredMinute)
                fitnessTimeDate = makeTimeDate(hour: profile.fitnessPreferredHour, minute: profile.fitnessPreferredMinute)
            }
        }
    }

    private var stepTitle: String {
        switch step {
        case 0: return "1/3 · 你的运动现状"
        case 1: return "2/3 · 目标与双练时段"
        default: return "3/3 · 一键同步并开练"
        }
    }

    private var stepIndicatorBar: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { idx in
                Capsule()
                    .fill(idx <= step ? Color.accentColor : Color(.tertiarySystemFill))
                    .frame(height: 5)
            }
        }
    }

    // MARK: - Step 1: 现状（全方位多选）

    private var step1CurrentStatusView: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text("先勾一下你的运动现状")
                    .font(.title3.weight(.bold))
                Text("支持全部多选，信息仅存手机本地，用来生成起步课表与单次复盘微调。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // 1. 运动方向多选（5 类全开放多选）
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("想练哪些项目？（可多选）")
                        .font(.subheadline.weight(.bold))
                    Spacer()
                    Text("已选 \(profile.selectedSports.count) 项")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(sportOptions, id: \.category) { item in
                        let selected = profile.selectedSports.contains(item.category)
                        Button {
                            toggleSport(item.category)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Image(systemName: item.category.systemImage)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(selected ? .white : item.category.tintColor)
                                    Spacer()
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .font(.caption)
                                        .foregroundStyle(selected ? .white : .secondary)
                                }
                                Text(item.title)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(selected ? .white : .primary)
                                Text(item.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(selected ? .white.opacity(0.88) : .secondary)
                                    .lineLimit(2)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                selected ? item.category.tintColor : Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 2. 游泳当前水平 + 泳池长度（多选）
            if profile.includesSwimming {
                VStack(alignment: .leading, spacing: 10) {
                    Text("目前游泳水平与常用泳池（泳池可多选）")
                        .font(.subheadline.weight(.bold))

                    ForEach(SwimExperienceLevel.allCases) { level in
                        let isSelected = profile.swimLevel == level
                        Button {
                            profile.swimLevel = level
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(level.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(level.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                            }
                            .padding(11)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        ForEach(PoolLength.allCases) { pool in
                            let selected = profile.selectedPoolLengths.contains(pool)
                            Button {
                                togglePoolLength(pool)
                            } label: {
                                HStack(spacing: 4) {
                                    if selected {
                                        Image(systemName: "checkmark")
                                            .font(.caption2.weight(.bold))
                                    }
                                    Text(pool.shortLabel)
                                        .font(.caption.weight(.semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(
                                    selected ? WorkoutCategory.poolSwim.tintColor : Color(.secondarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 10)
                                )
                                .foregroundStyle(selected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // 3. 健身水平与器械环境（多选）
            if profile.includesFitness {
                VStack(alignment: .leading, spacing: 10) {
                    Text("健身基础与可用器械（器械可多选）")
                        .font(.subheadline.weight(.bold))

                    Picker("健身基础", selection: $profile.fitnessLevel) {
                        ForEach(FitnessExperienceLevel.allCases) { level in
                            Text(level.title).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)

                    multiSelectWrapChips(
                        options: equipmentOptions,
                        selected: Set(profile.selectedEquipmentTags),
                        tint: .orange
                    ) { tag in
                        toggleEquipmentTag(tag)
                    }
                }
            }

            // 4. 身体注意事项 / 伤病限制（真正多选切换）
            VStack(alignment: .leading, spacing: 8) {
                Text("身体注意事项 / 伤病（可多选）")
                    .font(.subheadline.weight(.bold))

                multiSelectWrapChips(
                    options: injuryQuickTags,
                    selected: Set(profile.selectedInjuryTags),
                    tint: .pink
                ) { tag in
                    toggleInjuryTag(tag)
                }

                TextField("补充说明（选填，例如：最近游完右肩略酸）", text: $profile.injuryOrLimitations, axis: .vertical)
                    .lineLimit(1...3)
                    .font(.footnote)
                    .padding(10)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    // MARK: - Step 2: 多选目标 + 游泳/健身独立时段（支持同日双练！）

    private var step2GoalsAndDualScheduleView: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text("目标与每周训练时段")
                    .font(.title3.weight(.bold))
                Text("目标支持多选；游泳和健身可分别设定日期与早/午/晚时段，支持同一天双练（如中午健身 + 晚上游泳）。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // 1. 多选核心目标
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("你想达成的目标（可多选）")
                        .font(.subheadline.weight(.bold))
                    Spacer()
                    Text("已选 \(profile.selectedGoalTags.count) 项")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }

                multiSelectWrapChips(
                    options: goalQuickTags,
                    selected: Set(profile.selectedGoalTags),
                    tint: .purple
                ) { tag in
                    toggleGoalTag(tag)
                }

                TextField("补充具体目标（如：自由泳破 2'00、体脂降到 15%）", text: $profile.primaryGoals, axis: .vertical)
                    .lineLimit(2...4)
                    .font(.footnote)
                    .padding(10)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
            }

            // 2. 健身独立时段（先展示健身，方便按中午健身 -> 晚上游泳直觉设定）
            if profile.includesFitness {
                sportScheduleSlotCard(
                    title: "🏋️ 健身训练日与时段",
                    tint: .orange,
                    weekdays: $profile.fitnessWeekdays,
                    timeDate: $fitnessTimeDate,
                    presets: [("早 07:30", 7, 30), ("午 12:15", 12, 15), ("晚 19:00", 19, 0)],
                    onTimeChange: { h, m in
                        profile.fitnessPreferredHour = h
                        profile.fitnessPreferredMinute = m
                    }
                )
            }

            // 3. 游泳独立时段
            if profile.includesSwimming {
                sportScheduleSlotCard(
                    title: "🏊 游泳训练日与时段",
                    tint: WorkoutCategory.poolSwim.tintColor,
                    weekdays: $profile.swimWeekdays,
                    timeDate: $swimTimeDate,
                    presets: [("早 07:00", 7, 0), ("午 12:30", 12, 30), ("晚 19:30", 19, 30)],
                    onTimeChange: { h, m in
                        profile.swimPreferredHour = h
                        profile.swimPreferredMinute = m
                        profile.preferredHour = h
                        profile.preferredMinute = m
                    }
                )
            }

            // 4. 自动识别同日双练提示卡片
            let doubleDays = profile.sameDayDoubleSessionDays
            if !doubleDays.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "bolt.horizontal.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.purple)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("已识别双练日：\(doubleDays.map(\.shortTitle).joined(separator: "、"))")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.purple)
                        Text("同日安排 \(profile.formattedFitnessTime) 健身 + \(profile.formattedSwimTime) 游泳，教练会自动帮你错开肌群疲劳并同步两场到 Apple Watch。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.purple.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private func sportScheduleSlotCard(
        title: String,
        tint: Color,
        weekdays: Binding<[Weekday]>,
        timeDate: Binding<Date>,
        presets: [(label: String, hour: Int, minute: Int)],
        onTimeChange: @escaping (Int, Int) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("每周 \(weekdays.wrappedValue.count) 天")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
            }

            HStack(spacing: 6) {
                ForEach(Weekday.orderedMondayFirst) { day in
                    let selected = weekdays.wrappedValue.contains(day)
                    Button {
                        if selected {
                            if weekdays.wrappedValue.count > 1 {
                                weekdays.wrappedValue.removeAll { $0 == day }
                            }
                        } else {
                            weekdays.wrappedValue.append(day)
                            weekdays.wrappedValue.sort()
                        }
                        profile.weeklyAvailableDays = profile.combinedAvailableDays
                    } label: {
                        Text(day.singleChar)
                            .font(.footnote.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(
                                selected ? tint : Color(.tertiarySystemGroupedBackground),
                                in: Circle()
                            )
                            .foregroundStyle(selected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 6) {
                ForEach(presets, id: \.label) { preset in
                    let comps = Calendar.current.dateComponents([.hour, .minute], from: timeDate.wrappedValue)
                    let isActive = comps.hour == preset.hour && comps.minute == preset.minute
                    Button {
                        timeDate.wrappedValue = makeTimeDate(hour: preset.hour, minute: preset.minute)
                        onTimeChange(preset.hour, preset.minute)
                    } label: {
                        Text(preset.label)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(isActive ? tint : Color(.tertiarySystemGroupedBackground), in: Capsule())
                            .foregroundStyle(isActive ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                DatePicker("", selection: timeDate, displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .onChange(of: timeDate.wrappedValue) { _, newValue in
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                        onTimeChange(comps.hour ?? 19, comps.minute ?? 30)
                    }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Step 3: 一键同步健康与手表

    private var step3OneTapSyncAndStartView: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text("一键同步训练与健康数据")
                    .font(.title3.weight(.bold))
                Text("后台并发拉取 Apple Watch 本地历史与恢复指标，不卡界面，随后生成专属课表并同步至手表。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 14) {
                syncChecklistRow(
                    icon: "heart.text.square.fill",
                    tint: .pink,
                    title: "Apple 健康记录与身体恢复",
                    detail: healthSyncStatus,
                    actionLabel: "去同步",
                    isBusy: isSyncingHealth,
                    isDone: healthSyncedDone
                ) {
                    Task { await syncHealthStepOnly() }
                }
                Divider()
                syncChecklistRow(
                    icon: "applewatch.radiowaves.left.and.right",
                    tint: .blue,
                    title: "Apple Watch 计划同步与开练提醒",
                    detail: watchSyncStatus,
                    actionLabel: "去授权",
                    isBusy: isSyncingWatch,
                    isDone: watchSyncedDone
                ) {
                    Task { await syncWatchStepOnly() }
                }
                Divider()
                syncChecklistRow(
                    icon: "sparkles",
                    tint: .purple,
                    title: "生成专属初始计划与双练排期",
                    detail: planGenStatus,
                    actionLabel: "去生成",
                    isBusy: isGeneratingPlan,
                    isDone: planGenDone
                ) {
                    Task { await generateAndPushPlanStepOnly() }
                }
            }
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text("本次初始化摘要")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Text("• 项目：\(profile.selectedSports.map(\.shortName).joined(separator: " + "))")
                    .font(.caption)
                if profile.includesFitness {
                    Text("• 健身：\(profile.fitnessWeekdays.map(\.shortTitle).joined(separator: "、")) \(profile.formattedFitnessTime)")
                        .font(.caption)
                }
                if profile.includesSwimming {
                    Text("• 游泳：\(profile.swimWeekdays.map(\.shortTitle).joined(separator: "、")) \(profile.formattedSwimTime)")
                        .font(.caption)
                }
                if !profile.sameDayDoubleSessionDays.isEmpty {
                    Text("• 同日双练：\(profile.sameDayDoubleSessionDays.map(\.shortTitle).joined(separator: "、"))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.purple)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))

            if let resultBanner {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Text(resultBanner)
                        .font(.footnote)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func syncChecklistRow(
        icon: String,
        tint: Color,
        title: String,
        detail: String,
        actionLabel: String,
        isBusy: Bool,
        isDone: Bool,
        onTap: @escaping () -> Void
    ) -> some View {
        Button {
            if !isBusy && !isSyncingAndGenerating {
                onTap()
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(tint)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(isDone ? .green : .secondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                } else if isDone {
                    Label("已完成", systemImage: "checkmark.circle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.green)
                } else {
                    Text(actionLabel)
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(tint.opacity(0.14), in: Capsule())
                        .foregroundStyle(tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy || isSyncingAndGenerating)
    }

    private var bottomActionBar: some View {
        HStack(spacing: 12) {
            if step > 0 && !isSyncingAndGenerating && !finishedReadyToEnter {
                Button("上一步") {
                    step -= 1
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }

            if step < 2 {
                Button {
                    step += 1
                } label: {
                    Text("下一步")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else if finishedReadyToEnter {
                Button {
                    planStore.markOnboardingCompleted()
                    dismiss()
                } label: {
                    Label("进入 SwimFlow 开始训练", systemImage: "arrow.right.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .controlSize(.large)
            } else {
                Button {
                    Task { await runOneTapSyncAndInitialize() }
                } label: {
                    HStack(spacing: 8) {
                        if isSyncingAndGenerating {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                            Text("正在同步健康并生成课表…")
                        } else {
                            Image(systemName: "bolt.heart.fill")
                            Text("一键同步健康与手表并生成计划")
                        }
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .controlSize(.large)
                .disabled(isSyncingAndGenerating)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    // MARK: - 单项点击 & 一键全部同步流水线

    private func syncHealthStepOnly() async {
        guard !isSyncingHealth else { return }
        isSyncingHealth = true
        defer { isSyncingHealth = false }

        healthSyncStatus = "正在请求 Apple 健康权限并读取本地数据…"
        if healthKitService.isAvailable {
            await healthKitService.requestAuthorization(autoRefresh: true)
            let realCount = healthKitService.records.filter { !$0.isSampleData }.count
            let readinessText = healthKitService.bodyReadiness?.compactMetricsLine ?? ""
            healthSyncStatus = realCount > 0
                ? "已同步 \(realCount) 场历史记录\(readinessText.isEmpty ? "" : " · \(readinessText)")"
                : "已连接 Apple 健康（暂无历史记录，开练后自动导入）"
        } else {
            healthSyncStatus = "当前设备不支持 HealthKit，已继续本地模式"
        }
        healthSyncedDone = true
    }

    private func syncWatchStepOnly() async {
        guard !isSyncingWatch else { return }
        isSyncingWatch = true
        defer { isSyncingWatch = false }

        watchSyncStatus = "正在请求 Apple Watch 计划与开练提醒权限…"
        if workoutKitService.isSupported && !workoutKitService.isAuthorized {
            await workoutKitService.requestAuthorization()
        }
        if notificationService.authorizationStatus == .notDetermined {
            await notificationService.requestAuthorization()
        }
        if planGenDone {
            await pushScheduleToWatchAndNotifications()
        } else {
            watchSyncStatus = workoutKitService.isAuthorized
                ? "Apple Watch 已授权，生成课表后自动推送"
                : "已准备就绪（后续可在排期页一键同步手表）"
        }
        watchSyncedDone = true
    }

    private func generateAndPushPlanStepOnly() async {
        guard !isGeneratingPlan else { return }
        isGeneratingPlan = true
        defer { isGeneratingPlan = false }

        profile.weeklyAvailableDays = profile.combinedAvailableDays
        planGenStatus = "正在结合你的现状、目标与双练时段生成专属课表…"

        var aiProposal: AICoachProposal?
        var summaryNote = ""
        var sourceLabel = "初始化本地智能定制"

        do {
            let response = try await aiCoachService.generateOnboardingPlan(
                profile: profile,
                records: healthKitService.records,
                bodyReadiness: healthKitService.bodyReadiness
            )
            aiProposal = response.proposal
            summaryNote = response.welcomeSummary
            sourceLabel = "AI 初始化定制 (\(response.model))"
        } catch {
            summaryNote = "已根据你的现状、目标与双练时段生成专属本地起步计划。"
        }

        planStore.completeOnboarding(
            profile: profile,
            proposal: aiProposal,
            sourceLabel: sourceLabel,
            markCompleted: false
        )
        planGenStatus = "已生成 \(planStore.plans.count) 套专属计划与 \(planStore.weeklyRules.count) 条排期"
        planGenDone = true

        await pushScheduleToWatchAndNotifications()
        resultBanner = summaryNote
        finishedReadyToEnter = true
    }

    private func pushScheduleToWatchAndNotifications() async {
        await notificationService.rescheduleReminders(
            sessions: planStore.sessions,
            planLookup: { planStore.plan(for: $0) }
        )
        if workoutKitService.isAuthorized {
            let syncedIds = await workoutKitService.syncSessions(
                planStore.sessions,
                planLookup: { planStore.plan(for: $0) }
            )
            planStore.markSessionsSynced(syncedIds)
            watchSyncStatus = syncedIds.isEmpty
                ? "提醒已安排，手表同步就绪"
                : "已将未来 \(syncedIds.count) 场（含双练）推送至 Apple Watch"
            watchSyncedDone = true
        }
    }

    private func runOneTapSyncAndInitialize() async {
        isSyncingAndGenerating = true
        defer { isSyncingAndGenerating = false }

        if !healthSyncedDone {
            await syncHealthStepOnly()
        }
        if !watchSyncedDone {
            await syncWatchStepOnly()
        }
        await generateAndPushPlanStepOnly()
    }

    // MARK: - 通用多选胶囊网格与切换辅助

    private func multiSelectWrapChips(
        options: [String],
        selected: Set<String>,
        tint: Color,
        onTap: @escaping (String) -> Void
    ) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(options, id: \.self) { option in
                let isOn = selected.contains(option)
                Button {
                    onTap(option)
                } label: {
                    HStack(spacing: 4) {
                        if isOn {
                            Image(systemName: "checkmark")
                                .font(.caption2.weight(.bold))
                        }
                        Text(option)
                            .font(.caption.weight(isOn ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(isOn ? tint : Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(isOn ? .white : .primary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func toggleSport(_ category: WorkoutCategory) {
        if profile.selectedSports.contains(category) {
            if profile.selectedSports.count > 1 {
                profile.selectedSports.removeAll { $0 == category }
            }
        } else {
            profile.selectedSports.append(category)
        }
    }

    private func togglePoolLength(_ pool: PoolLength) {
        if profile.selectedPoolLengths.contains(pool) {
            if profile.selectedPoolLengths.count > 1 {
                profile.selectedPoolLengths.removeAll { $0 == pool }
            }
        } else {
            profile.selectedPoolLengths.append(pool)
        }
        profile.preferredPoolLength = profile.selectedPoolLengths.first ?? .short25m
    }

    private func toggleEquipmentTag(_ tag: String) {
        if profile.selectedEquipmentTags.contains(tag) {
            if profile.selectedEquipmentTags.count > 1 {
                profile.selectedEquipmentTags.removeAll { $0 == tag }
            }
        } else {
            profile.selectedEquipmentTags.append(tag)
        }
        profile.fitnessEquipment = profile.selectedEquipmentTags.joined(separator: " · ")
    }

    private func toggleInjuryTag(_ tag: String) {
        if tag == "无明显伤病" {
            profile.selectedInjuryTags = ["无明显伤病"]
            profile.injuryOrLimitations = "无明显伤病；游泳前注意充分热身肩袖"
            return
        }
        profile.selectedInjuryTags.removeAll { $0 == "无明显伤病" }
        if profile.selectedInjuryTags.contains(tag) {
            profile.selectedInjuryTags.removeAll { $0 == tag }
        } else {
            profile.selectedInjuryTags.append(tag)
        }
        if profile.selectedInjuryTags.isEmpty {
            profile.selectedInjuryTags = ["无明显伤病"]
        }
        profile.injuryOrLimitations = profile.selectedInjuryTags.joined(separator: "、")
    }

    private func toggleGoalTag(_ tag: String) {
        if profile.selectedGoalTags.contains(tag) {
            if profile.selectedGoalTags.count > 1 {
                profile.selectedGoalTags.removeAll { $0 == tag }
            }
        } else {
            profile.selectedGoalTags.append(tag)
        }
        profile.primaryGoals = profile.selectedGoalTags.joined(separator: "；")
    }

    private func makeTimeDate(hour: Int, minute: Int) -> Date {
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = hour
        comps.minute = minute
        return Calendar.current.date(from: comps) ?? Date()
    }
}
