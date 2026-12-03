import Charts
import SwiftUI

private enum LapChartMetric: String, CaseIterable, Identifiable {
    case strokeRate
    case swolf
    case lapDuration

    var id: String { rawValue }

    var title: String {
        switch self {
        case .strokeRate: return "划频 (SPM)"
        case .swolf: return "SWOLF"
        case .lapDuration: return "单趟用时(秒)"
        }
    }
}

/// 单次训练深度复盘（极简重构版：紧凑核心数据 Hero → C 位单次 AI 教练复盘 → 计划对比条 → 干净图表与可折叠明细）
struct SwimRecordDetailView: View {
    @EnvironmentObject private var planStore: PlanStore

    let record: SwimRecord

    @State private var selectedChartMetric: LapChartMetric = .strokeRate
    @State private var showDetailTable = false
    @State private var showProfileSheet = false

    private var matchedPlan: SwimPlan? {
        planStore.matchedPlan(for: record)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                compactHeroHeader

                // C 位：单次训练 AI 教练复盘卡（体感 + 可选追问 + 一键无状态分析 + 本地缓存 + 一键采纳微调）
                SingleWorkoutCoachCard(record: record, matchedPlan: matchedPlan)

                // 精简 1 行关联计划对比条
                compactPlanLinkRow

                // 数据图表区
                if record.isSwimming {
                    if !record.laps.isEmpty {
                        lapTrendChartSection
                    }
                    if !record.strokeBreakdowns.isEmpty {
                        strokeBreakdownSection
                    }
                    if !record.laps.isEmpty {
                        collapsibleLapTableSection
                    }
                } else {
                    if !record.heartRateZones.isEmpty {
                        heartRateZonesSection
                    }
                    if !record.segments.isEmpty {
                        collapsibleSegmentsSection
                    }
                }

                if record.isSwimming && !record.heartRateZones.isEmpty {
                    heartRateZonesSection
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(record.isSwimming ? "游泳单次复盘" : "健身单次复盘")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("目标") {
                    showProfileSheet = true
                }
                .font(.subheadline.weight(.medium))
            }
        }
        .sheet(isPresented: $showProfileSheet) {
            AthleteProfileSheet()
        }
    }

    // MARK: - 1. 紧凑核心指标 Hero 卡（集成 3 项关键指标，告别 6 格大卡片堆叠）

    private var compactHeroHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(Self.headerDateFormatter.string(from: record.startDate))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text(record.isSwimming ? "\(Int(record.poolLengthMeters))m 泳池 · \(record.dominantStroke.displayName)" : record.category.displayName)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.white.opacity(0.22), in: Capsule())
                    .foregroundStyle(.white)
            }

            if record.isSwimming {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(Int(record.totalDistanceMeters.rounded()))m")
                        .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                    Text("· \(record.lapCount) 趟 · \(SwimFormatting.formatDurationTotal(seconds: record.durationSeconds))")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.9))
                }

                HStack(spacing: 0) {
                    heroSubMetric(
                        title: "百米配速",
                        value: SwimFormatting.formatPacePer100m(secondsPer100m: record.averagePaceSecondsPer100m)
                    )
                    heroSubMetric(
                        title: "平均划频",
                        value: SwimFormatting.formatStrokeRate(record.averageStrokeRateSPM)
                    )
                    heroSubMetric(
                        title: "平均 SWOLF",
                        value: SwimFormatting.formatSwolf(record.averageSwolf)
                    )
                }
                .padding(.vertical, 8)
                .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(SwimFormatting.formatDurationTotal(seconds: record.durationSeconds))
                        .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                    if let kcal = record.activeEnergyKcal {
                        Text("· \(Int(kcal.rounded())) 千卡")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                }

                HStack(spacing: 0) {
                    heroSubMetric(
                        title: "平均心率",
                        value: record.averageHeartRateBPM.map { "\(Int($0.rounded())) bpm" } ?? "--"
                    )
                    heroSubMetric(
                        title: "峰值心率",
                        value: record.maxHeartRateBPM.map { "\(Int($0.rounded())) bpm" } ?? "--"
                    )
                    heroSubMetric(
                        title: "热量密度",
                        value: record.kcalPerMinute.map { String(format: "%.1f/分", $0) } ?? (record.segments.isEmpty ? "--" : "\(record.segments.count) 组")
                    )
                }
                .padding(.vertical, 8)
                .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(15)
        .background {
            if record.isFitness {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(FitnessHeroBackground())
            } else {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(OceanHeroBackground())
            }
        }
    }

    private func heroSubMetric(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.8))
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 2. 紧凑关联计划行

    private var compactPlanLinkRow: some View {
        let candidatePlans = planStore.plans.filter { $0.isSwimming == record.isSwimming }
        return HStack(spacing: 10) {
            Image(systemName: "checklist")
                .font(.subheadline)
                .foregroundStyle(record.category.tintColor)

            if let plan = matchedPlan {
                let ratio = record.completionRatio(against: plan)
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.name)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                    if let ratio {
                        Text("计划完成度 \(Int((ratio * 100).rounded()))%")
                            .font(.caption2)
                            .foregroundStyle(ratio >= 0.9 ? .green : .orange)
                    }
                }
            } else {
                Text("未关联训练计划（可选绑定便于教练对照）")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Menu {
                Button("不关联计划") {
                    planStore.linkRecord(record.id, toPlan: nil)
                }
                Divider()
                ForEach(candidatePlans) { plan in
                    Button("\(plan.name) (\(plan.headlineMetricText))") {
                        planStore.linkRecord(record.id, toPlan: plan.id)
                    }
                }
            } label: {
                Text(matchedPlan == nil ? "关联" : "切换")
                    .font(.caption.weight(.semibold))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - 3. 游泳：逐趟划频 / SWOLF 曲线图

    private var lapTrendChartSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("逐趟效率与划频变化")
                .font(.headline)

            Picker("图表指标", selection: $selectedChartMetric) {
                ForEach(LapChartMetric.allCases) { metric in
                    Text(metric.title).tag(metric)
                }
            }
            .pickerStyle(.segmented)

            Chart(record.laps) { lap in
                if let value = chartValue(for: lap) {
                    LineMark(
                        x: .value("趟次", lap.lapIndex),
                        y: .value(selectedChartMetric.title, value)
                    )
                    .foregroundStyle(Color.accentColor.opacity(0.65))
                    .interpolationMethod(.catmullRom)

                    PointMark(
                        x: .value("趟次", lap.lapIndex),
                        y: .value(selectedChartMetric.title, value)
                    )
                    .foregroundStyle(lap.strokeStyle.tintColor)
                    .symbolSize(34)
                }
            }
            .chartXAxisLabel("泳池趟次")
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 190)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func chartValue(for lap: SwimLapMetric) -> Double? {
        switch selectedChartMetric {
        case .strokeRate: return lap.strokeRateSPM
        case .swolf: return lap.swolf
        case .lapDuration: return lap.durationSeconds > 0 ? lap.durationSeconds : nil
        }
    }

    // MARK: - 4. 游泳：自动泳姿识别拆解

    private var strokeBreakdownSection: some View {
        let breakdowns = record.strokeBreakdowns
        return VStack(alignment: .leading, spacing: 10) {
            Text("泳姿分布")
                .font(.headline)

            ForEach(breakdowns) { item in
                strokeBreakdownRow(item)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func strokeBreakdownRow(_ item: StrokeBreakdown) -> some View {
        let paceText = SwimFormatting.formatPacePer100m(secondsPer100m: item.averagePaceSecondsPer100m)
        let rateText = SwimFormatting.formatStrokeRate(item.averageStrokeRateSPM)
        return HStack(spacing: 10) {
            StrokePill(stroke: item.stroke)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Int(item.distanceMeters.rounded()))m · \(item.lapCount) 趟")
                    .font(.subheadline.weight(.semibold))
                Text("配速 \(paceText) · 划频 \(rateText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("SWOLF")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(SwimFormatting.formatSwolf(item.averageSwolf))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(item.stroke.tintColor)
            }
        }
        .padding(10)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - 5. 游泳：可折叠逐趟明细表

    private var collapsibleLapTableSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showDetailTable.toggle()
                }
            } label: {
                HStack {
                    Text("逐趟明细（共 \(record.laps.count) 趟）")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: showDetailTable ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            if showDetailTable {
                HStack {
                    Text("#").frame(width: 26, alignment: .leading)
                    Text("泳姿").frame(width: 64, alignment: .leading)
                    Text("用时").frame(maxWidth: .infinity, alignment: .trailing)
                    Text("划数").frame(width: 44, alignment: .trailing)
                    Text("划频").frame(width: 52, alignment: .trailing)
                    Text("SWOLF").frame(width: 48, alignment: .trailing)
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

                Divider()

                ForEach(record.laps) { lap in
                    HStack {
                        Text("\(lap.lapIndex)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 26, alignment: .leading)
                        StrokePill(stroke: lap.strokeStyle, compact: false)
                            .frame(width: 70, alignment: .leading)
                        Text(String(format: "%.1fs", lap.durationSeconds))
                            .font(.caption.monospacedDigit())
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        Text(lap.strokeCount > 0 ? "\(Int(lap.strokeCount.rounded()))" : "--")
                            .font(.caption.monospacedDigit())
                            .frame(width: 44, alignment: .trailing)
                        Text(lap.strokeRateSPM.map { String(format: "%.0f", $0) } ?? "--")
                            .font(.caption.monospacedDigit())
                            .frame(width: 52, alignment: .trailing)
                        Text(SwimFormatting.formatSwolf(lap.swolf))
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(lap.strokeStyle.tintColor)
                            .frame(width: 48, alignment: .trailing)
                    }
                    .padding(.vertical, 3)
                    .padding(.horizontal, 4)
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - 6. 健身 / 游泳：心率区间分析

    private var heartRateZonesSection: some View {
        let zones = record.heartRateZones
        let totalMinutes = max(0.1, zones.reduce(0) { $0 + $1.minutes })

        return VStack(alignment: .leading, spacing: 12) {
            Text("心率区间分布")
                .font(.headline)

            Chart(zones) { zone in
                BarMark(
                    x: .value("区间", "Z\(zone.zoneNumber)"),
                    y: .value("分钟", zone.minutes)
                )
                .foregroundStyle(zone.tintColor)
                .cornerRadius(6)
            }
            .chartYAxisLabel("分钟")
            .frame(height: 145)

            ForEach(zones) { zone in
                let pct = Int(((zone.minutes / totalMinutes) * 100).rounded())
                HStack(spacing: 10) {
                    Text("Z\(zone.zoneNumber)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 22)
                        .background(zone.tintColor, in: RoundedRectangle(cornerRadius: 6))

                    VStack(alignment: .leading, spacing: 1) {
                        Text(zone.title)
                            .font(.footnote.weight(.semibold))
                        Text(zone.bpmRangeLabel)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(String(format: "%.1f 分 (%d%%)", zone.minutes, pct))
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - 7. 健身：可折叠分段明细

    private var collapsibleSegmentsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showDetailTable.toggle()
                }
            } label: {
                HStack {
                    Text("手表切组分段明细（共 \(record.segments.count) 段）")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: showDetailTable ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            if showDetailTable {
                Divider()
                ForEach(record.segments) { seg in
                    HStack {
                        Text("第 \(seg.index) 组")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .frame(width: 52, alignment: .leading)
                        Text(SwimFormatting.formatDurationShort(seconds: Int(seg.durationSeconds.rounded())))
                            .font(.caption.monospacedDigit())
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(seg.averageHeartRateBPM.map { "\(Int($0.rounded())) bpm" } ?? "--")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.pink)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private static let headerDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "M月d日 E HH:mm"
        return df
    }()
}
