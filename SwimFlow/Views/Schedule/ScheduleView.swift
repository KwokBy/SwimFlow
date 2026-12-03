import SwiftUI
import WorkoutKit

struct ScheduleView: View {
    @EnvironmentObject private var planStore: PlanStore
    @EnvironmentObject private var workoutKitService: WorkoutKitService
    @EnvironmentObject private var notificationService: NotificationService

    @State private var showAddRuleSheet = false
    @State private var editingRule: WeeklyScheduleRule?
    @State private var isSyncingWatch = false
    @State private var showAllUpcoming = false
    @State private var previewWorkoutPlan: WorkoutPlan?
    @State private var showWatchPreview = false

    private var activeWeekdays: Set<Weekday> {
        Set(planStore.weeklyRules.filter(\.isEnabled).flatMap(\.weekdays))
    }

    private var todayWeekdayRaw: Int {
        Calendar.current.component(.weekday, from: Date())
    }

    private var visibleUpcomingSessions: [ScheduledSession] {
        let all = planStore.upcomingSessions
        return showAllUpcoming ? all : Array(all.prefix(4))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    weeklyRhythmAndSyncCard

                    if let syncMsg = workoutKitService.lastStatusMessage {
                        Label(syncMsg, systemImage: "applewatch")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                    }

                    // 每周固定排期规则（按开始时间排序：早 -> 午 -> 晚）
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("每周固定规则（\(planStore.weeklyRules.count)）")
                                .font(.headline)
                            Spacer()
                            Button {
                                showAddRuleSheet = true
                            } label: {
                                Label("添加", systemImage: "plus")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        if planStore.weeklyRules.isEmpty {
                            emptyRuleCard
                        } else {
                            let sortedRules = planStore.weeklyRules.sorted {
                                ($0.hour * 60 + $0.minute) < ($1.hour * 60 + $1.minute)
                            }
                            ForEach(sortedRules) { rule in
                                weeklyRuleCard(rule)
                            }
                        }
                    }

                    // 近期日程（支持清晰展示同一天中午健身 + 晚上游泳双练）
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("近期日程")
                                .font(.headline)
                            Spacer()
                            if planStore.upcomingSessions.count > 4 {
                                Button(showAllUpcoming ? "收起" : "展开全部 \(planStore.upcomingSessions.count) 场") {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        showAllUpcoming.toggle()
                                    }
                                }
                                .font(.caption.weight(.semibold))
                            } else {
                                Text("\(planStore.upcomingSessions.count) 场")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if planStore.upcomingSessions.isEmpty {
                            Text("开启上方周排期规则，或在任意计划详情页预约单次时间。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(18)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                        } else {
                            ForEach(visibleUpcomingSessions) { session in
                                upcomingSessionCard(session)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("周排期")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddRuleSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.headline)
                    }
                }
            }
            .sheet(isPresented: $showAddRuleSheet) {
                AddScheduleRuleSheet(initialRule: nil) { rules in
                    planStore.saveWeeklyRules(rules)
                    let wantsWatch = rules.contains(where: \.syncToWatch)
                    Task { await syncRemindersAndWatch(autoSyncWatch: wantsWatch) }
                }
            }
            .sheet(item: $editingRule) { rule in
                AddScheduleRuleSheet(initialRule: rule) { rules in
                    planStore.saveWeeklyRules(rules)
                    let wantsWatch = rules.contains(where: \.syncToWatch)
                    Task { await syncRemindersAndWatch(autoSyncWatch: wantsWatch) }
                }
            }
            .background {
                if let previewWorkoutPlan {
                    Color.clear
                        .workoutPreview(previewWorkoutPlan, isPresented: $showWatchPreview)
                }
            }
            .task {
                if planStore.sessions.isEmpty && !planStore.weeklyRules.isEmpty {
                    planStore.regenerateRuleSessions()
                }
                await workoutKitService.refreshStatus()
            }
        }
    }

    private var weeklyRhythmAndSyncCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("本周训练节奏")
                    .font(.subheadline.weight(.bold))
                Spacer()
                if workoutKitService.watchScheduledCount > 0 {
                    Label("手表已同步 \(workoutKitService.watchScheduledCount) 场", systemImage: "applewatch")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.green)
                } else {
                    Text("每周 \(activeWeekdays.count) 天")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }

            HStack(spacing: 6) {
                ForEach(Weekday.orderedMondayFirst) { day in
                    let cats = planStore.categories(for: day)
                    let hasSwim = cats.contains(where: \.isSwimming)
                    let hasFitness = cats.contains(where: \.isFitness)
                    let isToday = day.rawValue == todayWeekdayRaw
                    let badgeTint: Color = {
                        if hasSwim && hasFitness { return .purple }
                        if hasFitness { return cats.first(where: \.isFitness)?.tintColor ?? .orange }
                        if hasSwim { return WorkoutCategory.poolSwim.tintColor }
                        return Color(.tertiarySystemGroupedBackground)
                    }()

                    VStack(spacing: 6) {
                        Text(day.singleChar)
                            .font(.caption.weight(isToday ? .bold : .medium))
                            .foregroundStyle(isToday ? Color.accentColor : .secondary)

                        ZStack {
                            Circle()
                                .fill(badgeTint)
                                .frame(width: 34, height: 34)
                            if hasSwim && hasFitness {
                                Image(systemName: "bolt.horizontal.circle.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                            } else if hasFitness {
                                Image(systemName: cats.first(where: \.isFitness)?.systemImage ?? "dumbbell.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                            } else if hasSwim {
                                Image(systemName: "figure.pool.swim")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                            } else {
                                Text("休")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .overlay {
                            if isToday {
                                Circle()
                                    .stroke(Color.accentColor, lineWidth: 2)
                                    .frame(width: 40, height: 40)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 14) {
                legendDot(color: WorkoutCategory.poolSwim.tintColor, label: "游泳")
                legendDot(color: WorkoutCategory.traditionalStrength.tintColor, label: "健身")
                legendDot(color: .purple, label: "同日双练")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            Button {
                Task { await handlePrimaryWatchSync() }
            } label: {
                HStack(spacing: 8) {
                    if isSyncingWatch {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                        Text("正在同步到 Apple Watch…")
                    } else {
                        Image(systemName: "applewatch.radiowaves.left.and.right")
                        Text(workoutKitService.isAuthorized ? "同步本周计划到 Apple Watch" : "授权并同步到 Apple Watch")
                    }
                }
                .font(.footnote.weight(.bold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .disabled(isSyncingWatch || planStore.upcomingSessions.isEmpty)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
        }
    }

    private var emptyRuleCard: some View {
        VStack(spacing: 8) {
            Text("还没有每周固定排期")
                .font(.subheadline.weight(.semibold))
            Text("支持同日双练：例如中午 12:15 健身、晚上 19:30 游泳，自动同步到手表。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("创建第一条排期") {
                showAddRuleSheet = true
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func weeklyRuleCard(_ rule: WeeklyScheduleRule) -> some View {
        let plan = planStore.plan(for: rule.planId)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if let plan {
                            CategoryPill(category: plan.category)
                        }
                        Text(timePeriodLabel(hour: rule.hour))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                            .foregroundStyle(.secondary)
                        Text(plan?.name ?? "已删除计划")
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                    }
                    Text("\(rule.weekdays.map(\.shortTitle).joined(separator: " · ")) · \(rule.formattedTime)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { rule.isEnabled },
                    set: { _ in
                        planStore.toggleRuleEnabled(id: rule.id)
                        Task { await syncRemindersAndWatch(autoSyncWatch: rule.syncToWatch) }
                    }
                ))
                .labelsHidden()
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            editingRule = rule
        }
        .contextMenu {
            Button {
                editingRule = rule
            } label: {
                Label("编辑排期", systemImage: "pencil")
            }
            Button(role: .destructive) {
                planStore.deleteWeeklyRule(id: rule.id)
                Task { await syncRemindersAndWatch(autoSyncWatch: true) }
            } label: {
                Label("删除排期", systemImage: "trash")
            }
        }
    }

    private func upcomingSessionCard(_ session: ScheduledSession) -> some View {
        let plan = planStore.plan(for: session.planId)
        let hour = Calendar.current.component(.hour, from: session.scheduledDate)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(Self.sessionFormatter.string(from: session.scheduledDate))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                    Text(timePeriodLabel(hour: hour))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    if session.isDynamicallyAdapted {
                        Label("AI 动态微调", systemImage: "sparkles")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.purple.opacity(0.14), in: Capsule())
                            .foregroundStyle(.purple)
                    }
                }
                HStack(spacing: 6) {
                    if let plan {
                        Image(systemName: plan.category.systemImage)
                            .font(.caption2)
                            .foregroundStyle(plan.category.tintColor)
                    }
                    Text(plan?.name ?? "训练计划")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }
            }

            Spacer()

            if session.isSyncedToWatch {
                Text("已推手表")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.14), in: Capsule())
                    .foregroundStyle(.green)
            } else {
                Text("待同步")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.orange.opacity(0.14), in: Capsule())
                    .foregroundStyle(.orange)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            if let plan {
                Button {
                    previewWorkoutPlan = WorkoutKitService.makeWorkoutPlan(from: plan)
                    showWatchPreview = true
                } label: {
                    Label("手表预览", systemImage: "applewatch")
                }
            }
            Button {
                planStore.toggleSessionCompleted(id: session.id)
            } label: {
                Label("标记为已完成", systemImage: "checkmark.circle")
            }
            Button(role: .destructive) {
                planStore.deleteSession(id: session.id)
                Task { await syncRemindersAndWatch(autoSyncWatch: true) }
            } label: {
                Label("取消本场日程", systemImage: "trash")
            }
        }
    }

    private func timePeriodLabel(hour: Int) -> String {
        switch hour {
        case 5..<11: return "早间"
        case 11..<14: return "午间"
        case 14..<18: return "下午"
        default: return "晚间"
        }
    }

    private func handlePrimaryWatchSync() async {
        isSyncingWatch = true
        defer { isSyncingWatch = false }

        if workoutKitService.isSupported && !workoutKitService.isAuthorized {
            await workoutKitService.requestAuthorization()
        }
        if notificationService.authorizationStatus == .notDetermined {
            await notificationService.requestAuthorization()
        }
        await syncRemindersAndWatch(autoSyncWatch: true)
    }

    private func syncRemindersAndWatch(autoSyncWatch: Bool) async {
        await notificationService.rescheduleReminders(
            sessions: planStore.sessions,
            planLookup: { planStore.plan(for: $0) }
        )
        if autoSyncWatch && workoutKitService.isAuthorized {
            let synced = await workoutKitService.syncSessions(
                planStore.sessions,
                planLookup: { planStore.plan(for: $0) }
            )
            planStore.markSessionsSynced(synced)
        }
    }

    private static let sessionFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "M月d日 E HH:mm"
        return df
    }()
}
