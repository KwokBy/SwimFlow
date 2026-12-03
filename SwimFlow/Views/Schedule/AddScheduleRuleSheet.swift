import SwiftUI

/// 新增或编辑「每周固定排期」弹窗：支持多选计划批量添加、早/午/晚快捷时段（支持中午健身 + 晚上游泳同日双练）
struct AddScheduleRuleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var planStore: PlanStore

    @State private var selectedPlanIds: Set<UUID>
    @State private var selectedWeekdays: Set<Weekday>
    @State private var selectedTime: Date
    @State private var reminderLeadTime: ReminderLeadTime
    @State private var syncToWatch: Bool

    private let editingId: UUID?
    private let onSaveRules: ([WeeklyScheduleRule]) -> Void

    private let timePresets: [(label: String, hour: Int, minute: Int)] = [
        ("早 07:30", 7, 30),
        ("午 12:15", 12, 15),
        ("傍晚 18:30", 18, 30),
        ("晚 19:30", 19, 30)
    ]

    init(initialRule: WeeklyScheduleRule?, onSave: @escaping ([WeeklyScheduleRule]) -> Void) {
        self.editingId = initialRule?.id
        self.onSaveRules = onSave

        if let existing = initialRule {
            _selectedPlanIds = State(initialValue: [existing.planId])
        } else {
            _selectedPlanIds = State(initialValue: [])
        }
        _selectedWeekdays = State(initialValue: Set(initialRule?.weekdays ?? [.tuesday, .thursday, .saturday]))

        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = initialRule?.hour ?? 19
        comps.minute = initialRule?.minute ?? 30
        _selectedTime = State(initialValue: Calendar.current.date(from: comps) ?? Date())
        _reminderLeadTime = State(initialValue: initialRule?.reminderLeadTime ?? .thirtyMinutes)
        _syncToWatch = State(initialValue: initialRule?.syncToWatch ?? true)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if planStore.plans.isEmpty {
                        Text("暂无自定义计划，请先在「计划」页添加")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(planStore.plans) { plan in
                            let isSelected = selectedPlanIds.contains(plan.id)
                            Button {
                                if editingId != nil {
                                    // 编辑单条规则时单选替换
                                    selectedPlanIds = [plan.id]
                                } else {
                                    // 新增排期时支持多选计划批量生成规则
                                    if isSelected {
                                        if selectedPlanIds.count > 1 {
                                            selectedPlanIds.remove(plan.id)
                                        }
                                    } else {
                                        selectedPlanIds.insert(plan.id)
                                    }
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isSelected ? plan.category.tintColor : .secondary)
                                    CategoryPill(category: plan.category)
                                    Text(plan.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(plan.headlineMetricText)
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text(editingId == nil ? "选择训练计划（支持多选）" : "选择训练计划")
                } footer: {
                    Text("支持同日双练：例如先给健身选「午 12:15」，再给游泳选「晚 19:30」，两场会按时间先后同步到 Apple Watch。")
                }

                Section("每周重复日期（多选）") {
                    HStack(spacing: 6) {
                        ForEach(Weekday.orderedMondayFirst) { day in
                            let selected = selectedWeekdays.contains(day)
                            Button {
                                if selected {
                                    if selectedWeekdays.count > 1 {
                                        selectedWeekdays.remove(day)
                                    }
                                } else {
                                    selectedWeekdays.insert(day)
                                }
                            } label: {
                                Text(day.singleChar)
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 38)
                                    .foregroundStyle(selected ? .white : .primary)
                                    .background(
                                        selected ? Color.accentColor : Color(.tertiarySystemGroupedBackground),
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)

                    // 快捷星期组合
                    HStack(spacing: 8) {
                        quickDayButton("工作日") { selectedWeekdays = [.monday, .tuesday, .wednesday, .thursday, .friday] }
                        quickDayButton("一三五") { selectedWeekdays = [.monday, .wednesday, .friday] }
                        quickDayButton("二四六") { selectedWeekdays = [.tuesday, .thursday, .saturday] }
                        quickDayButton("周末") { selectedWeekdays = [.saturday, .sunday] }
                    }
                }

                Section("开练时段与提醒（支持早/午/晚快捷选）") {
                    HStack(spacing: 6) {
                        ForEach(timePresets, id: \.label) { preset in
                            let comps = Calendar.current.dateComponents([.hour, .minute], from: selectedTime)
                            let isActive = comps.hour == preset.hour && comps.minute == preset.minute
                            Button {
                                var next = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                                next.hour = preset.hour
                                next.minute = preset.minute
                                selectedTime = Calendar.current.date(from: next) ?? selectedTime
                            } label: {
                                Text(preset.label)
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(isActive ? Color.accentColor : Color(.tertiarySystemGroupedBackground), in: Capsule())
                                    .foregroundStyle(isActive ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)

                    DatePicker("精确时间", selection: $selectedTime, displayedComponents: .hourAndMinute)

                    Picker("提醒时机", selection: $reminderLeadTime) {
                        ForEach(ReminderLeadTime.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }

                    Toggle("保存后自动同步至 Apple Watch", isOn: $syncToWatch)
                }
            }
            .navigationTitle(editingId == nil ? "新增周排期" : "编辑周排期")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if selectedPlanIds.isEmpty, let first = planStore.plans.first {
                    selectedPlanIds = [first.id]
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selectedPlanIds.count > 1 ? "保存(\(selectedPlanIds.count)条)" : "保存") {
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: selectedTime)
                        let hour = comps.hour ?? 19
                        let minute = comps.minute ?? 30
                        let orderedPlans = planStore.plans.filter { selectedPlanIds.contains($0.id) }
                        let rules: [WeeklyScheduleRule] = orderedPlans.enumerated().map { idx, plan in
                            WeeklyScheduleRule(
                                id: (idx == 0 ? editingId : nil) ?? UUID(),
                                planId: plan.id,
                                weekdays: Array(selectedWeekdays).sorted(),
                                hour: hour,
                                minute: minute,
                                reminderLeadTime: reminderLeadTime,
                                isEnabled: true,
                                syncToWatch: syncToWatch
                            )
                        }
                        onSaveRules(rules)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(selectedWeekdays.isEmpty || selectedPlanIds.isEmpty)
                }
            }
        }
    }

    private func quickDayButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }
}
