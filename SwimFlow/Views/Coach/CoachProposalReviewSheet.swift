import SwiftUI

/// 单次复盘后的下一次计划动态调整确认弹窗（支持「仅动态调整下一次」或「更新常规固定计划」并同步 Apple Watch）
struct CoachProposalReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var planStore: PlanStore
    @EnvironmentObject private var workoutKitService: WorkoutKitService
    @EnvironmentObject private var notificationService: NotificationService

    let proposal: AICoachProposal
    let sourceLabel: String
    /// 即将动态调整的目标下一次排期（若存在）
    var targetSession: ScheduledSession? = nil
    let onApplied: (String) -> Void

    @State private var selectedScope: PlanAdaptationScope = .nextSessionOnly
    @State private var syncWatchImmediately: Bool = true
    @State private var isApplying: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 1. 动态调整方式选择器（核心功能：仅调下一次 vs 进阶更新常规模板）
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("调整生效范围")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            if let targetSession {
                                Text("下一次：\(Self.sessionFormatter.string(from: targetSession.scheduledDate))")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.purple)
                            }
                        }

                        ForEach(PlanAdaptationScope.allCases) { scope in
                            let isSelected = selectedScope == scope
                            let isRecommended = proposal.resolvedRecommendedScope == scope
                            Button {
                                selectedScope = scope
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isSelected ? .purple : .secondary)
                                        .padding(.top, 2)
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(scope.title)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                            if isRecommended {
                                                Text("AI 推荐")
                                                    .font(.caption2.weight(.bold))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.purple.opacity(0.14), in: Capsule())
                                                    .foregroundStyle(.purple)
                                            }
                                        }
                                        Text(scope.subtitle)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .multilineTextAlignment(.leading)
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(isSelected ? Color.purple : Color.clear, lineWidth: 1.5)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))

                    // 2. AI 调整理由与改动亮点
                    VStack(alignment: .leading, spacing: 10) {
                        Label("本次动态调整说明", systemImage: "sparkles")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.purple)

                        Text(proposal.summary)
                            .font(.subheadline)

                        if !proposal.readinessAdvice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Divider()
                            Label("下一次开练强度提醒", systemImage: "heart.circle.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.pink)
                            Text(proposal.readinessAdvice)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if !proposal.changeHighlights.isEmpty {
                            Divider()
                            ForEach(Array(proposal.changeHighlights.enumerated()), id: \.offset) { _, point in
                                HStack(alignment: .top, spacing: 6) {
                                    Text("•").foregroundStyle(.purple)
                                    Text(point).font(.caption)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))

                    // 3. 调整后的下一次计划结构预览
                    if !proposal.plansToUpsert.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("调整后的下一次训练内容")
                                .font(.headline)

                            ForEach(proposal.plansToUpsert) { item in
                                let previewPlan = item.toSwimPlan()
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 6) {
                                        CategoryPill(category: previewPlan.category)
                                        Text(selectedScope == .nextSessionOnly ? "下一次单次定制" : (isUpdatingExisting(item) ? "进阶原计划" : "新增计划"))
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(Color.purple.opacity(0.14), in: Capsule())
                                            .foregroundStyle(.purple)
                                        Spacer()
                                        Text(previewPlan.headlineMetricText)
                                            .font(.caption.weight(.bold).monospacedDigit())
                                            .foregroundStyle(previewPlan.category.tintColor)
                                    }

                                    Text(previewPlan.name)
                                        .font(.subheadline.weight(.bold))

                                    if !previewPlan.summary.isEmpty {
                                        Text(previewPlan.summary)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    VStack(alignment: .leading, spacing: 4) {
                                        if let w = previewPlan.warmup {
                                            Text("热身：\(w.watchDisplayName(for: previewPlan.category)) · \(w.goal.formattedSummary(poolLength: previewPlan.poolLength.rawValue, category: previewPlan.category))")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        ForEach(previewPlan.blocks) { block in
                                            let stepsLine = block.steps
                                                .map { "\($0.watchDisplayName(for: previewPlan.category))(\($0.goal.formattedSummary(poolLength: previewPlan.poolLength.rawValue, category: previewPlan.category)))" }
                                                .joined(separator: " → ")
                                            Text("主项 \(block.iterations)组：\(stepsLine)")
                                                .font(.caption2)
                                                .foregroundStyle(.primary)
                                        }
                                        if let c = previewPlan.cooldown {
                                            Text("放松：\(c.watchDisplayName(for: previewPlan.category)) · \(c.goal.formattedSummary(poolLength: previewPlan.poolLength.rawValue, category: previewPlan.category))")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                                }
                                .padding(14)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                            }
                        }
                    }

                    Toggle(isOn: $syncWatchImmediately) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("立即覆盖同步到 Apple Watch")
                                .font(.footnote.weight(.semibold))
                            Text("立刻把动态调整后的下一次计划推送到手表「体能训练」并更新提醒")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))

                    Button {
                        Task { await confirmAndApply() }
                    } label: {
                        HStack(spacing: 8) {
                            if isApplying {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(.white)
                                Text("正在动态更新并同步手表…")
                            } else {
                                Image(systemName: "applewatch.radiowaves.left.and.right")
                                Text(selectedScope == .nextSessionOnly ? "确认动态修改下一次并推手表" : "确认更新常规计划并推手表")
                            }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)
                    .controlSize(.large)
                    .disabled(isApplying)
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("动态调整下一次计划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .onAppear {
                selectedScope = proposal.resolvedRecommendedScope
            }
        }
    }

    private func isUpdatingExisting(_ item: AIProposedPlan) -> Bool {
        if let replaceName = item.replaceExistingPlanName, planStore.plan(named: replaceName) != nil {
            return true
        }
        return planStore.plan(named: item.name) != nil
    }

    private func confirmAndApply() async {
        isApplying = true
        defer { isApplying = false }

        _ = planStore.applyDynamicNextSessionAdaptation(
            proposal,
            targetSessionId: targetSession?.id,
            scope: selectedScope,
            sourceLabel: sourceLabel
        )

        var syncSuffix = ""
        if syncWatchImmediately {
            if workoutKitService.isSupported && !workoutKitService.isAuthorized {
                await workoutKitService.requestAuthorization()
            }
            let syncedIDs = await workoutKitService.syncSessions(
                planStore.sessions,
                planLookup: { planStore.plan(for: $0) }
            )
            if !syncedIDs.isEmpty || workoutKitService.isAuthorized {
                planStore.markSessionsSynced(syncedIDs)
            }
            await notificationService.rescheduleReminders(
                sessions: planStore.sessions,
                planLookup: { planStore.plan(for: $0) }
            )
            syncSuffix = syncedIDs.isEmpty
                ? "，提醒已更新"
                : "，已同步至 Apple Watch"
        }

        let prefix = selectedScope == .nextSessionOnly ? "已动态调整下一次训练" : "已进阶更新常规计划"
        onApplied("\(prefix)\(syncSuffix)")
        dismiss()
    }

    private static let sessionFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "M月d日 E HH:mm"
        return df
    }()
}
