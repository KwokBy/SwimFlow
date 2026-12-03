import SwiftUI

/// 第 3 个主 Tab：「复盘」—— 纯本地健康记录 + 多选类别筛选 + 单次 AI 教练复盘主入口
struct HistoryView: View {
    @EnvironmentObject private var healthKitService: HealthKitService
    @EnvironmentObject private var planStore: PlanStore

    /// 多选类别筛选（空集合表示「全部」）
    @State private var selectedCategories: Set<WorkoutCategory> = []
    @State private var showProfileSheet = false
    @State private var showPrivacyAlert = false

    private var filteredRecords: [SwimRecord] {
        guard !selectedCategories.isEmpty else { return healthKitService.records }
        return healthKitService.records.filter { selectedCategories.contains($0.category) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    localReadinessStrip

                    if let errorMessage = healthKitService.errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }

                    // 多选运动类别筛选条
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            filterChip(title: "全部 (\(healthKitService.records.count))", isOn: selectedCategories.isEmpty) {
                                selectedCategories.removeAll()
                            }
                            ForEach(WorkoutCategory.allCases) { cat in
                                let isOn = selectedCategories.contains(cat)
                                filterChip(title: cat.shortName, isOn: isOn, tint: cat.tintColor) {
                                    if isOn {
                                        selectedCategories.remove(cat)
                                    } else {
                                        selectedCategories.insert(cat)
                                    }
                                }
                            }
                        }
                    }

                    if filteredRecords.isEmpty {
                        emptyHistoryView
                    } else {
                        HStack {
                            Text("点按任意一次训练进行 AI 复盘并动态调整下一次")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            if healthKitService.isLoading {
                                ProgressView()
                                    .controlSize(.small)
                            }
                        }

                        ForEach(filteredRecords) { record in
                            NavigationLink {
                                SwimRecordDetailView(record: record)
                            } label: {
                                WorkoutRecordRowCard(
                                    record: record,
                                    matchedPlan: planStore.matchedPlan(for: record),
                                    analysisReport: planStore.analysis(for: record.id)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("训练复盘")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showProfileSheet = true
                    } label: {
                        Label("目标", systemImage: "target")
                            .font(.subheadline.weight(.medium))
                    }

                    Menu {
                        Button {
                            Task {
                                if !healthKitService.hasRequestedAuthorization {
                                    await healthKitService.requestAuthorization(autoRefresh: true)
                                } else {
                                    await healthKitService.refreshAllHealthData(force: true)
                                }
                            }
                        } label: {
                            Label("刷新 Apple 健康数据", systemImage: "arrow.clockwise")
                        }

                        Toggle(isOn: Binding(
                            get: { healthKitService.showSampleData },
                            set: { healthKitService.toggleSampleData($0) }
                        )) {
                            Label("显示示例训练预览", systemImage: "sparkles.rectangle.stack")
                        }

                        Divider()

                        Button {
                            showPrivacyAlert = true
                        } label: {
                            Label("数据隐私说明", systemImage: "lock.shield")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .refreshable {
                await healthKitService.refreshAllHealthData(force: true)
            }
            .sheet(isPresented: $showProfileSheet) {
                AthleteProfileSheet()
            }
            .alert("100% 本地数据与无状态复盘", isPresented: $showPrivacyAlert) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("你的所有 Apple Watch 训练记录、身体指标、个人目标与 AI 复盘报告均仅保存在本机。点击「一键复盘」时，云端仅做无状态单次推理，不落盘保存任何个人数据。")
            }
            .task {
                if healthKitService.hasRequestedAuthorization && healthKitService.bodyReadiness == nil {
                    await healthKitService.loadBodyReadiness()
                }
            }
        }
    }

    @ViewBuilder
    private var localReadinessStrip: some View {
        if healthKitService.isAvailable && !healthKitService.hasRequestedAuthorization && !healthKitService.showSampleData {
            Button {
                Task { await healthKitService.requestAuthorization(autoRefresh: true) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "heart.text.square.fill")
                        .font(.title3)
                        .foregroundStyle(.pink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("连接 Apple 健康读取本地训练")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("后台并发导入手表游泳划频/SWOLF 与健身心率区间")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("连接")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.pink, in: Capsule())
                        .foregroundStyle(.white)
                }
                .padding(12)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        } else {
            let readiness = healthKitService.bodyReadiness
            Button {
                showProfileSheet = true
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("今日状态 · \(readiness?.readinessSummaryLabel ?? "本地健康")")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.primary)
                        Text(readiness?.compactMetricsLine ?? "点按查看身体指标与长期训练目标")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text("本地健康")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.14), in: Capsule())
                        .foregroundStyle(.green)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func filterChip(title: String, isOn: Bool, tint: Color = .accentColor, action: @escaping () -> Void) -> some View {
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

    private var emptyHistoryView: some View {
        VStack(spacing: 12) {
            Image(systemName: "drop.halffull")
                .font(.system(size: 34))
                .foregroundStyle(Color.accentColor)
            Text("当前筛选下暂无训练记录")
                .font(.headline)
            Text("戴 Apple Watch 完成游泳或健身训练后，下拉刷新即可单次 AI 复盘并动态优化下一次计划。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("查看示例复盘数据") {
                healthKitService.toggleSampleData(true)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct WorkoutRecordRowCard: View {
    let record: SwimRecord
    let matchedPlan: SwimPlan?
    let analysisReport: WorkoutAnalysisReport?

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 6) {
                CategoryPill(category: record.category)
                if record.isSampleData {
                    Text("示例")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.14), in: Capsule())
                        .foregroundStyle(.orange)
                }
                Spacer()
                if let report = analysisReport {
                    Label("AI \(report.score)分", systemImage: "sparkles")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.14), in: Capsule())
                        .foregroundStyle(.green)
                } else {
                    Label("待复盘", systemImage: "sparkles")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.purple.opacity(0.14), in: Capsule())
                        .foregroundStyle(.purple)
                }
            }

            if record.isSwimming {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(Int(record.totalDistanceMeters.rounded()))m")
                        .font(.title3.weight(.bold).monospacedDigit())
                    Text("· \(record.lapCount) 趟")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Self.dateFormatter.string(from: record.startDate))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 12) {
                    Label(SwimFormatting.formatPacePer100m(secondsPer100m: record.averagePaceSecondsPer100m), systemImage: "stopwatch")
                    Label(SwimFormatting.formatStrokeRate(record.averageStrokeRateSPM), systemImage: "hand.raised")
                    Label("SWOLF \(SwimFormatting.formatSwolf(record.averageSwolf))", systemImage: "gauge.medium")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(SwimFormatting.formatDurationTotal(seconds: record.durationSeconds))
                        .font(.title3.weight(.bold).monospacedDigit())
                    if let kcal = record.activeEnergyKcal {
                        Text("· \(Int(kcal.rounded())) 千卡")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                    Spacer()
                    Text(Self.dateFormatter.string(from: record.startDate))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 12) {
                    if let avgHR = record.averageHeartRateBPM {
                        Label("均心率 \(Int(avgHR.rounded()))", systemImage: "heart.fill")
                    }
                    if let maxHR = record.maxHeartRateBPM {
                        Label("峰值 \(Int(maxHR.rounded()))", systemImage: "waveform.path.ecg")
                    }
                    if !record.segments.isEmpty {
                        Label("\(record.segments.count) 组", systemImage: "list.number")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            if let report = analysisReport {
                Text(report.headline)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else if let matchedPlan {
                Text("计划：\(matchedPlan.name)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "M月d日 HH:mm"
        return df
    }()
}
