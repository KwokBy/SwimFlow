import SwiftUI
import WorkoutKit

struct PlansView: View {
    @EnvironmentObject private var planStore: PlanStore
    @EnvironmentObject private var workoutKitService: WorkoutKitService

    @Binding var selectedTab: AppTab

    /// 多选类别筛选（空集合表示「全部」）
    @State private var selectedCategories: Set<WorkoutCategory> = []
    @State private var showTemplateLibrary = false
    @State private var editingPlan: SwimPlan?
    @State private var creatingTemplateDraft: SwimPlan?
    @State private var previewWorkoutPlan: WorkoutPlan?
    @State private var showWatchPreview = false
    @State private var toastMessage: String?

    private var filteredPlans: [SwimPlan] {
        guard !selectedCategories.isEmpty else { return planStore.plans }
        return planStore.plans.filter { selectedCategories.contains($0.category) }
    }

    private var todayRemainingCount: Int {
        let cal = Calendar.current
        return planStore.upcomingSessions.filter { cal.isDateInToday($0.scheduledDate) }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    compactNextSessionBar

                    if let toastMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text(toastMessage)
                                .font(.footnote)
                            Spacer()
                            Button {
                                self.toastMessage = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(12)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    }

                    // 多选类别筛选条（可同时勾选「游泳 + 力量」等组合）
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            categoryChip(title: "全部 (\(planStore.plans.count))", isOn: selectedCategories.isEmpty) {
                                selectedCategories.removeAll()
                            }
                            ForEach(WorkoutCategory.allCases) { cat in
                                let isOn = selectedCategories.contains(cat)
                                categoryChip(title: cat.shortName, isOn: isOn, tint: cat.tintColor) {
                                    if isOn {
                                        selectedCategories.remove(cat)
                                    } else {
                                        selectedCategories.insert(cat)
                                    }
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("我的计划（\(filteredPlans.count)）")
                                .font(.headline)
                            Spacer()
                            Button("多选添加模板 →") {
                                showTemplateLibrary = true
                            }
                            .font(.caption.weight(.semibold))
                        }

                        if filteredPlans.isEmpty {
                            emptyPlansPlaceholder
                        } else {
                            ForEach(filteredPlans) { plan in
                                NavigationLink {
                                    PlanDetailView(plan: plan)
                                } label: {
                                    CompactPlanRowCard(
                                        plan: plan,
                                        scheduleHint: scheduleSummary(for: plan)
                                    )
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        editingPlan = plan
                                    } label: {
                                        Label("编辑计划", systemImage: "pencil")
                                    }
                                    Button {
                                        let copy = planStore.duplicatePlan(plan)
                                        toastMessage = "已复制计划「\(copy.name)」"
                                    } label: {
                                        Label("复制一份", systemImage: "doc.on.doc")
                                    }
                                    Button {
                                        presentWatchPreview(for: plan)
                                    } label: {
                                        Label("手表样式预览", systemImage: "applewatch")
                                    }
                                    Divider()
                                    Button(role: .destructive) {
                                        planStore.deletePlan(id: plan.id)
                                    } label: {
                                        Label("删除计划", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("训练计划")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showTemplateLibrary = true
                    } label: {
                        Label("模板与新建", systemImage: "plus.circle.fill")
                            .font(.headline)
                    }
                }
            }
            .sheet(isPresented: $showTemplateLibrary) {
                TemplateLibrarySheet(
                    onCreateBlank: { category in
                        if category.isSwimming {
                            creatingTemplateDraft = SwimPlan(
                                category: .poolSwim,
                                name: "我的定制游泳课",
                                focus: .endurance,
                                poolLength: planStore.athleteProfile.preferredPoolLength
                            )
                        } else {
                            creatingTemplateDraft = SwimPlan.makeDefaultFitnessPlan(category: category)
                        }
                    },
                    onAddTemplates: { templates in
                        let copies = planStore.duplicateTemplates(templates)
                        if copies.count == 1, let first = copies.first {
                            toastMessage = "已添加「\(first.name)」"
                        } else if !copies.isEmpty {
                            toastMessage = "已批量添加 \(copies.count) 套训练计划"
                        }
                    },
                    onPreviewWatch: { template in
                        presentWatchPreview(for: template)
                    }
                )
            }
            .sheet(item: $creatingTemplateDraft) { newDraft in
                PlanEditorView(initialPlan: newDraft, isNewPlan: true) { saved in
                    planStore.savePlan(saved)
                    toastMessage = "已创建计划「\(saved.name)」"
                }
            }
            .sheet(item: $editingPlan) { plan in
                PlanEditorView(initialPlan: plan, isNewPlan: false) { saved in
                    planStore.savePlan(saved)
                    toastMessage = "已更新计划「\(saved.name)」"
                }
            }
            .background {
                if let previewWorkoutPlan {
                    Color.clear
                        .workoutPreview(previewWorkoutPlan, isPresented: $showWatchPreview)
                }
            }
        }
    }

    @ViewBuilder
    private var compactNextSessionBar: some View {
        let nextPlan = planStore.nextSession.flatMap { planStore.plan(for: $0.planId) }
        let isNextFitness = nextPlan?.isFitness ?? false

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if let next = planStore.nextSession, let plan = nextPlan {
                    HStack(spacing: 6) {
                        Text("下一场 · \(Self.sessionDateFormatter.string(from: next.scheduledDate))")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.9))
                        if next.isDynamicallyAdapted {
                            Label("AI 动态微调", systemImage: "sparkles")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.white.opacity(0.24), in: Capsule())
                                .foregroundStyle(.white)
                        } else if todayRemainingCount >= 2 {
                            Text("今日双练 (\(todayRemainingCount)场)")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.white.opacity(0.24), in: Capsule())
                                .foregroundStyle(.white)
                        }
                    }
                    Text(plan.name)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(plan.headlineMetricText)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                } else {
                    Text("暂无待开始训练")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Text("在排期页设定每周固定训练日并推送到 Apple Watch")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.85))
                }
            }

            Spacer()

            Button {
                selectedTab = .schedule
            } label: {
                Label("看排期", systemImage: "applewatch")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.white.opacity(0.22), in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background {
            if isNextFitness {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FitnessHeroBackground())
            } else {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(OceanHeroBackground())
            }
        }
    }

    private func categoryChip(title: String, isOn: Bool, tint: Color = .accentColor, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(isOn ? .bold : .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isOn ? tint : Color(.secondarySystemGroupedBackground), in: Capsule())
                .foregroundStyle(isOn ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private var emptyPlansPlaceholder: some View {
        VStack(spacing: 10) {
            Image(systemName: "figure.pool.swim")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("当前筛选下暂无计划")
                .font(.subheadline.weight(.semibold))
            Button("从模板库多选添加或自由新建") {
                showTemplateLibrary = true
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(22)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func scheduleSummary(for plan: SwimPlan) -> String? {
        let rules = planStore.weeklyRules.filter { $0.isEnabled && $0.planId == plan.id }
        guard !rules.isEmpty else { return nil }
        let days = Array(Set(rules.flatMap(\.weekdays))).sorted()
        let timeStr = rules.first?.formattedTime ?? ""
        return "\(days.map(\.shortTitle).joined(separator: "/")) \(timeStr)"
    }

    private func presentWatchPreview(for plan: SwimPlan) {
        previewWorkoutPlan = WorkoutKitService.makeWorkoutPlan(from: plan)
        showWatchPreview = true
    }

    private static let sessionDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "E HH:mm"
        return df
    }()
}

private struct CompactPlanRowCard: View {
    let plan: SwimPlan
    let scheduleHint: String?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    CategoryPill(category: plan.category)
                    Text(plan.name)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                HStack(spacing: 10) {
                    Text(plan.headlineMetricText)
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(plan.category.tintColor)
                    Text("约 \(plan.estimatedMinutes) 分钟")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let scheduleHint {
                        Text("· \(scheduleHint)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
