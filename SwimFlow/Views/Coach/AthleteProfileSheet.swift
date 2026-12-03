import SwiftUI

/// 个人长期目标、伤病禁忌与本地 Apple Watch 身体恢复状态弹窗（替代原先臃肿的独立 AI Tab）
struct AthleteProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var planStore: PlanStore
    @EnvironmentObject private var healthKitService: HealthKitService

    @State private var draft: AthleteProfile = AthleteProfile()
    @State private var showOnboardingRerun = false

    var body: some View {
        NavigationStack {
            Form {
                // 1. 今日本地 Apple Watch 身体恢复快照
                Section {
                    if let readiness = healthKitService.bodyReadiness, readiness.hasAnyMetric {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label(readiness.readinessSummaryLabel, systemImage: "heart.text.square.fill")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.teal)
                                Spacer()
                                if readiness.isSampleData {
                                    Text("示例")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.15), in: Capsule())
                                        .foregroundStyle(.orange)
                                }
                            }

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                                readinessCell(
                                    title: "HRV (SDNN)",
                                    value: readiness.hrvSDNNMs.map { "\(Int($0.rounded())) ms" } ?? "--",
                                    sub: readiness.hrv7DayAvgMs.map { "7日均 \(Int($0.rounded()))" }
                                )
                                readinessCell(
                                    title: "静息心率",
                                    value: readiness.restingHeartRateBPM.map { "\(Int($0.rounded())) bpm" } ?? "--",
                                    sub: readiness.restingHeartRate7DayAvgBPM.map { "7日均 \(Int($0.rounded()))" }
                                )
                                readinessCell(
                                    title: "昨晚睡眠",
                                    value: readiness.lastNightSleepHours.map { String(format: "%.1f 小时", $0) } ?? "--",
                                    sub: readiness.sleep7DayAvgHours.map { String(format: "7日均 %.1fh", $0) }
                                )
                                readinessCell(
                                    title: "VO2Max / 体重",
                                    value: readiness.vo2Max.map { String(format: "%.1f", $0) } ?? (readiness.bodyMassKg.map { String(format: "%.1f kg", $0) } ?? "--"),
                                    sub: readiness.bodyMassKg.map { String(format: "体重 %.1f kg", $0) }
                                )
                            }
                        }
                        .padding(.vertical, 4)
                    } else {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("尚未读取到 Apple Watch 身体指标")
                                    .font(.subheadline.weight(.semibold))
                                Text("连接 Apple 健康后自动读取本地 HRV、静息心率与睡眠，用于每次 AI 复盘参考。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("连接") {
                                Task { await healthKitService.requestAuthorization() }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                } header: {
                    Text("今日身体恢复状态（纯本地 HealthKit）")
                }

                // 2. 长期训练目标（单次复盘时自动带给 AI 教练）
                Section {
                    TextEditor(text: $draft.primaryGoals)
                        .frame(minHeight: 72)
                        .font(.subheadline)
                } header: {
                    Text("长期训练目标")
                } footer: {
                    Text("每次点击「AI 教练单次复盘」时会自动附带你的目标与伤病约束，让点评和微调计划更贴合你。")
                }

                // 3. 伤病与身体禁忌
                Section {
                    TextEditor(text: $draft.injuryOrLimitations)
                        .frame(minHeight: 60)
                        .font(.subheadline)
                } header: {
                    Text("伤病与身体限制")
                }

                // 4. 场地与器械条件
                Section("场地与器械") {
                    Picker("常用泳池长度", selection: $draft.preferredPoolLength) {
                        ForEach(PoolLength.allCases) { len in
                            Text(len.label).tag(len)
                        }
                    }
                    TextField("常用健身器械", text: $draft.fitnessEquipment)
                }

                Section {
                    Button {
                        showOnboardingRerun = true
                    } label: {
                        Label("重新填写现状与目标 / 一键同步健康", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                }

                Section {
                    Label("你的训练记录、身体指标与 AI 复盘报告均 100% 保存在本机，云端仅做无状态单次推理、不落盘保存任何用户数据。", systemImage: "lock.shield.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("目标与身体状态")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        planStore.saveAthleteProfile(draft)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                draft = planStore.athleteProfile
            }
            .fullScreenCover(isPresented: $showOnboardingRerun) {
                OnboardingView(isRerun: true)
            }
        }
    }

    private func readinessCell(title: String, value: String, sub: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
            if let sub {
                Text(sub)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
    }
}
