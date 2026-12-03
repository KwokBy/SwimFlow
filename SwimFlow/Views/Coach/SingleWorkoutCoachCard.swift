import SwiftUI

/// 单次训练详情页 C 位核心组件：紧凑体感录入 + 一键单次复盘 + 自动动态调整下一次训练计划并推手表
struct SingleWorkoutCoachCard: View {
    @EnvironmentObject private var planStore: PlanStore
    @EnvironmentObject private var healthKitService: HealthKitService
    @EnvironmentObject private var aiCoachService: AICoachService

    let record: SwimRecord
    let matchedPlan: SwimPlan?

    @State private var rpeValue: Double = 6
    @State private var selectedTags: Set<String> = []
    @State private var userQuestion: String = ""
    @State private var showProposalSheet: Bool = false
    @State private var appliedToast: String?
    @State private var showFeelingInputs: Bool = true

    private var cachedReport: WorkoutAnalysisReport? {
        planStore.analysis(for: record.id)
    }

    private var isAnalyzing: Bool {
        aiCoachService.isAnalyzing(record.id)
    }

    /// 自动定位下一次待开始的同类（或最近一场）排期，供 AI 动态修改下一次计划
    private var nextTargetSession: ScheduledSession? {
        planStore.nextUpcomingSession(matchingCategory: record.category)
    }

    private var nextTargetPlan: SwimPlan? {
        nextTargetSession.flatMap { planStore.plan(for: $0.planId) }
    }

    private var currentFeedback: WorkoutSubjectiveFeedback {
        WorkoutSubjectiveFeedback(
            rpe: Int(rpeValue.rounded()),
            tags: Array(selectedTags).sorted(),
            note: userQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("AI 教练单次复盘", systemImage: "sparkles")
                    .font(.headline)
                    .foregroundStyle(.purple)
                Spacer()
                if cachedReport != nil {
                    Button(showFeelingInputs ? "收起体感" : "调整体感 / 追问") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showFeelingInputs.toggle()
                        }
                    }
                    .font(.caption.weight(.medium))
                } else {
                    Text("自动动态优化下一次")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if showFeelingInputs || cachedReport == nil {
                feelingAndQuestionControls
            }

            if let err = aiCoachService.errorMessage(for: record.id) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                    Spacer()
                }
                .padding(10)
                .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            }

            if let appliedToast {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(appliedToast)
                        .font(.caption.weight(.medium))
                    Spacer()
                }
                .padding(10)
                .background(Color.green.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }

            if isAnalyzing {
                HStack(spacing: 10) {
                    ProgressView()
                    VStack(alignment: .leading, spacing: 2) {
                        Text("AI 教练正在拆解本次\(record.isSwimming ? "逐趟游泳" : "健身心率")数据…")
                            .font(.subheadline.weight(.semibold))
                        Text("同步生成针对下一次训练的动态微调方案")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            } else if let report = cachedReport {
                reportContentView(report)
            } else {
                Button {
                    Task { await triggerAnalysis() }
                } label: {
                    Label(
                        "一键复盘并动态调整下一次计划",
                        systemImage: "sparkles"
                    )
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .controlSize(.large)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.purple.opacity(cachedReport == nil ? 0.28 : 0.16), lineWidth: 1)
        }
        .onAppear {
            loadSavedState()
        }
        .sheet(isPresented: $showProposalSheet) {
            if let proposal = cachedReport?.suggestedPlanUpdate {
                CoachProposalReviewSheet(
                    proposal: proposal,
                    sourceLabel: "单次复盘 (\(cachedReport?.model ?? "gemini-3.5-flash-lite"))",
                    targetSession: nextTargetSession
                ) { message in
                    appliedToast = message
                }
            }
        }
    }

    // MARK: - 紧凑型 RPE + 标签 + 追问区

    private var feelingAndQuestionControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("本次体感强度 (RPE)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(rpeValue.rounded())) / 10 · \(WorkoutSubjectiveFeedback.rpeShortLabel(for: Int(rpeValue.rounded())))")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(rpeTint)
            }

            Slider(value: $rpeValue, in: 1...10, step: 1)
                .tint(rpeTint)
                .onChange(of: rpeValue) { _, _ in
                    persistFeedbackQuietly()
                }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(WorkoutSubjectiveFeedback.quickTags, id: \.self) { tag in
                        let isSelected = selectedTags.contains(tag)
                        Button {
                            if isSelected {
                                selectedTags.remove(tag)
                            } else {
                                selectedTags.insert(tag)
                            }
                            persistFeedbackQuietly()
                        } label: {
                            Text(tag)
                                .font(.caption2.weight(isSelected ? .semibold : .regular))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    isSelected ? Color.purple : Color(.tertiarySystemGroupedBackground),
                                    in: Capsule()
                                )
                                .foregroundStyle(isSelected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            TextField(
                record.isSwimming
                    ? "想重点问教练什么？（选填，如：后 300m 换气有点急）"
                    : "想重点问教练什么？（选填，如：卧推时左肩略紧）",
                text: $userQuestion
            )
            .font(.caption)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
            .onSubmit {
                persistFeedbackQuietly()
            }

            if cachedReport != nil {
                Button {
                    Task { await triggerAnalysis() }
                } label: {
                    Label("按当前体感与追问重新复盘", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.purple)
                .controlSize(.small)
                .disabled(isAnalyzing)
            }
        }
    }

    // MARK: - 结构化单次复盘报告 + 动态次日计划预览

    private func reportContentView(_ report: WorkoutAnalysisReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(report.headline)
                        .font(.subheadline.weight(.bold))
                    Text(report.scoreLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(spacing: 1) {
                    Text("\(report.score)")
                        .font(.title3.weight(.bold).monospacedDigit())
                    Text("分")
                        .font(.caption2)
                }
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(scoreTint(report.score), in: Circle())
            }

            Text(report.overallSummary)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if !report.highlights.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Label("本次亮点", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.green)
                    ForEach(Array(report.highlights.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .top, spacing: 6) {
                            Text("•").foregroundStyle(.green)
                            Text(item).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if !report.improvements.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Label("关键改进建议", systemImage: "arrow.up.right.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.orange)
                    ForEach(Array(report.improvements.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .top, spacing: 6) {
                            Text("•").foregroundStyle(.orange)
                            Text(item).font(.caption).foregroundStyle(.primary)
                        }
                    }
                }
            }

            if !report.recoveryAdvice.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Label("恢复与节奏建议", systemImage: "heart.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.pink)
                    Text(report.recoveryAdvice)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !report.nextSessionFocus.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("下次开练口令")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                        Text(report.nextSessionFocus)
                            .font(.caption.weight(.semibold))
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
            }

            // 动态调整下一次计划预览块（明确展示即将动态替换的下一次场次与改动点）
            if let proposal = report.suggestedPlanUpdate, proposal.isActionable {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("下一次训练动态调整建议", systemImage: "wand.and.stars")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.purple)
                        Spacer()
                        Text(proposal.resolvedRecommendedScope == .nextSessionOnly ? "推荐仅调下一次" : "推荐进阶常规模板")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.purple.opacity(0.14), in: Capsule())
                            .foregroundStyle(.purple)
                    }

                    if let nextSess = nextTargetSession {
                        let nextName = proposal.plansToUpsert.first?.name ?? "动态微调计划"
                        Text("目标场次：\(Self.shortDateFormatter.string(from: nextSess.scheduledDate)) → \(nextName)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                    }

                    if !proposal.changeHighlights.isEmpty {
                        ForEach(Array(proposal.changeHighlights.prefix(3).enumerated()), id: \.offset) { _, change in
                            HStack(alignment: .top, spacing: 5) {
                                Text("→").foregroundStyle(.purple)
                                Text(change).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }

                    Button {
                        showProposalSheet = true
                    } label: {
                        Label("动态更新下一次计划并同步手表", systemImage: "applewatch.radiowaves.left.and.right")
                            .font(.footnote.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)
                    .controlSize(.regular)
                }
                .padding(12)
                .background(Color.purple.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(12)
        .background(Color(.systemBackground).opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
    }

    private var rpeTint: Color {
        switch Int(rpeValue.rounded()) {
        case 1...4: return .green
        case 5...7: return .blue
        case 8...9: return .orange
        default: return .red
        }
    }

    private func scoreTint(_ score: Int) -> Color {
        switch score {
        case 85...100: return .green
        case 72..<85: return .blue
        default: return .orange
        }
    }

    private func loadSavedState() {
        if let fb = planStore.feedback(for: record.id) {
            rpeValue = Double(fb.rpe)
            selectedTags = Set(fb.tags)
            userQuestion = fb.note
        } else {
            rpeValue = 6
            selectedTags = []
            userQuestion = ""
        }
        if planStore.analysis(for: record.id) != nil {
            showFeelingInputs = false
        }
    }

    private func persistFeedbackQuietly() {
        planStore.saveFeedback(currentFeedback, for: record.id, debounced: true)
    }

    private func triggerAnalysis() async {
        persistFeedbackQuietly()
        let nextPair: (ScheduledSession, SwimPlan)? = {
            guard let sess = nextTargetSession, let plan = planStore.plan(for: sess.planId) else { return nil }
            return (sess, plan)
        }()

        do {
            let report = try await aiCoachService.analyzeWorkout(
                record: record,
                matchedPlan: matchedPlan,
                nextUpcomingSession: nextPair,
                feedback: currentFeedback,
                bodyReadiness: healthKitService.bodyReadiness,
                profile: planStore.athleteProfile,
                userQuestion: userQuestion
            )
            planStore.saveAnalysis(report, for: record.id)
            withAnimation(.easeInOut(duration: 0.25)) {
                showFeelingInputs = false
            }
        } catch {
            // 错误信息已由 aiCoachService.lastErrorByRecord 展示
        }
    }

    private static let shortDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "M月d日 E HH:mm"
        return df
    }()
}
