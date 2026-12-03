import SwiftUI
import WorkoutKit

struct PlanDetailView: View {
    @EnvironmentObject private var planStore: PlanStore
    @EnvironmentObject private var workoutKitService: WorkoutKitService
    @EnvironmentObject private var notificationService: NotificationService

    let plan: SwimPlan

    @State private var showEditor = false
    @State private var showWatchPreview = false
    @State private var cachedPreviewPlan: WorkoutPlan?
    @State private var showQuickScheduleSheet = false
    @State private var quickDate = Date().addingTimeInterval(3600)
    @State private var quickLeadTime: ReminderLeadTime = .thirtyMinutes
    @State private var statusBanner: String?

    private var currentPlan: SwimPlan {
        planStore.plan(for: plan.id) ?? plan
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // 顶部汇总指标卡片
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label(currentPlan.category.displayName, systemImage: currentPlan.category.systemImage)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(.white.opacity(0.22), in: Capsule())
                        Text(currentPlan.isSwimming ? currentPlan.poolLength.label : currentPlan.focus.displayName)
                            .font(.caption.weight(.medium))
                            .opacity(0.92)
                        Spacer()
                    }
                    .foregroundStyle(.white)

                    Text(currentPlan.name)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)

                    if !currentPlan.summary.isEmpty {
                        Text(currentPlan.summary)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.9))
                    }

                    HStack(spacing: 12) {
                        if currentPlan.isSwimming {
                            summaryPill(value: "\(currentPlan.totalDistanceMeters)m", label: "总距离")
                            summaryPill(value: "\(currentPlan.totalLaps) 趟", label: currentPlan.poolLength.shortLabel)
                            summaryPill(value: "≈\(currentPlan.estimatedMinutes)分", label: "预计用时")
                        } else {
                            summaryPill(value: "\(currentPlan.totalWorkSets) 组", label: "有效训练组")
                            summaryPill(value: "\(currentPlan.blocks.count) 块", label: "动作编排")
                            summaryPill(value: "≈\(currentPlan.estimatedMinutes)分", label: "预计用时")
                        }
                    }
                }
                .padding(16)
                .background {
                    if currentPlan.isFitness {
                        RoundedRectangle(cornerRadius: 20, style: .continuous).fill(FitnessHeroBackground())
                    } else {
                        RoundedRectangle(cornerRadius: 20, style: .continuous).fill(OceanHeroBackground())
                    }
                }

                // 快捷操作按钮
                HStack(spacing: 10) {
                    Button {
                        cachedPreviewPlan = WorkoutKitService.makeWorkoutPlan(from: currentPlan)
                        showWatchPreview = true
                    } label: {
                        Label("预览并发送到手表", systemImage: "applewatch.and.arrow.forward")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(currentPlan.category.tintColor)
                    .controlSize(.large)

                    Button {
                        showQuickScheduleSheet = true
                    } label: {
                        Label("预约时间", systemImage: "calendar.badge.plus")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }

                if let statusBanner {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(currentPlan.category.tintColor)
                        Text(statusBanner)
                            .font(.footnote)
                        Spacer()
                    }
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                }

                // 结构化训练明细
                VStack(alignment: .leading, spacing: 14) {
                    Text("训练结构（将原样同步至 Apple Watch）")
                        .font(.headline)

                    if let warmup = currentPlan.warmup {
                        sectionCard(title: "热身 Warmup", accent: .orange) {
                            stepRow(warmup)
                        }
                    }

                    ForEach(Array(currentPlan.blocks.enumerated()), id: \.element.id) { index, block in
                        let blockSubtitle = currentPlan.isSwimming
                            ? "\(block.totalDistanceMeters)m · 约 \(max(1, Int((block.estimatedSeconds(for: currentPlan.category) / 60).rounded()))) 分钟"
                            : "\(block.totalWorkSets) 组 · 约 \(max(1, Int((block.estimatedSeconds(for: currentPlan.category) / 60).rounded()))) 分钟"
                        sectionCard(
                            title: "\(block.title.isEmpty ? "主训练组 \(index + 1)" : block.title)  × \(block.iterations) 组",
                            subtitle: blockSubtitle,
                            accent: currentPlan.category.tintColor
                        ) {
                            VStack(spacing: 8) {
                                ForEach(block.steps) { step in
                                    stepRow(step)
                                }
                            }
                        }
                    }

                    if let cooldown = currentPlan.cooldown {
                        sectionCard(title: "放松 Cooldown", accent: .teal) {
                            stepRow(cooldown)
                        }
                    }
                }

                // Apple Watch 实操小贴士（游泳 / 健身自适应）
                VStack(alignment: .leading, spacing: 6) {
                    Label("Apple Watch 开练指引", systemImage: "applewatch")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(currentPlan.category.tintColor)
                    if currentPlan.isSwimming {
                        Text("推送到手表后，打开原生「体能训练」→「泳池游泳」右上角 `···` 即可选择本计划。下水后手表自动开启防水锁、震动提示切组，并全程记录每趟泳姿与划水次数；游完回到「训练复盘」即可查看划频与 SWOLF 分析。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("推送到手表后，打开原生「体能训练」→「\(currentPlan.category.watchAppEntryName)」右上角 `···` 即可看到本计划。力量组做完后双击手表屏幕（或按侧键/操作键）切入组间休息倒计时，休息结束手表震动提醒开下一组；练完回到「训练复盘」即可查看心率区间与各组耗时。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("计划详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") {
                    showEditor = true
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            PlanEditorView(initialPlan: currentPlan, isNewPlan: false) { updated in
                planStore.savePlan(updated)
                statusBanner = "计划已更新，如有排期请去「周排期」重新同步手表"
            }
        }
        .sheet(isPresented: $showQuickScheduleSheet) {
            quickScheduleSheet
        }
        .background {
            if let preview = cachedPreviewPlan {
                Color.clear
                    .workoutPreview(preview, isPresented: $showWatchPreview)
            }
        }
    }

    private func summaryPill(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(.white)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
    }

    private func sectionCard<Content: View>(
        title: String,
        subtitle: String? = nil,
        accent: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle()
                    .fill(accent)
                    .frame(width: 8, height: 8)
                Text(title)
                    .font(.subheadline.weight(.bold))
                Spacer()
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            content()
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func stepRow(_ step: SwimStepItem) -> some View {
        HStack(alignment: .center, spacing: 10) {
            if step.purpose == .recovery {
                Label("休息", systemImage: "pause.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.mint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.mint.opacity(0.15), in: Capsule())
            } else if currentPlan.isSwimming {
                StrokePill(stroke: step.stroke)
            } else {
                MuscleGroupPill(group: step.muscleGroup ?? .fullBody)
            }

            VStack(alignment: .leading, spacing: 2) {
                if currentPlan.isFitness && step.purpose == .work {
                    HStack(spacing: 6) {
                        Text((step.exerciseName ?? "").isEmpty ? (step.muscleGroup?.displayName ?? "训练动作") : (step.exerciseName ?? ""))
                            .font(.subheadline.weight(.semibold))
                        if let load = step.fitnessLoadSummary {
                            Text(load)
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(currentPlan.category.tintColor)
                        }
                    }
                    Text(step.goal.formattedSummary(poolLength: currentPlan.poolLength.rawValue, category: currentPlan.category))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text(step.goal.formattedSummary(poolLength: currentPlan.poolLength.rawValue, category: currentPlan.category))
                        .font(.subheadline.weight(.semibold))
                }

                if !step.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(step.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding(10)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private var quickScheduleSheet: some View {
        NavigationStack {
            Form {
                Section("训练计划") {
                    HStack {
                        CategoryPill(category: currentPlan.category)
                        Text(currentPlan.name)
                            .font(.headline)
                    }
                    Text("\(currentPlan.headlineMetricText) · 约 \(currentPlan.estimatedMinutes) 分钟")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("预约开练时间") {
                    DatePicker("开始时间", selection: $quickDate, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    Picker("本地提醒", selection: $quickLeadTime) {
                        ForEach(ReminderLeadTime.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                }
            }
            .navigationTitle("预约单次训练")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showQuickScheduleSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确认并同步") {
                        Task {
                            let session = planStore.addOneOffSession(
                                planId: currentPlan.id,
                                date: quickDate,
                                reminderLeadTime: quickLeadTime
                            )
                            let synced = await workoutKitService.scheduleSingleSession(session, plan: currentPlan)
                            if synced {
                                planStore.markSingleSessionSynced(id: session.id)
                            }
                            await notificationService.rescheduleReminders(
                                sessions: planStore.sessions,
                                planLookup: { planStore.plan(for: $0) }
                            )
                            statusBanner = synced
                                ? "已预约并同步至 Apple Watch「\(currentPlan.category.watchAppEntryName)」，同时设置好开练提醒"
                                : "已加入本地排期并设置提醒（真机授权后可同步至手表）"
                            showQuickScheduleSheet = false
                        }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
