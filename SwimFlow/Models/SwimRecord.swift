import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif

/// 单趟（Lap）游泳数据明细
struct SwimLapMetric: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var lapIndex: Int
    var startDate: Date
    var endDate: Date
    var distanceMeters: Double
    var strokeStyle: SwimStroke
    var strokeCount: Double

    init(
        id: UUID = UUID(),
        lapIndex: Int,
        startDate: Date,
        endDate: Date,
        distanceMeters: Double,
        strokeStyle: SwimStroke,
        strokeCount: Double
    ) {
        self.id = id
        self.lapIndex = lapIndex
        self.startDate = startDate
        self.endDate = endDate
        self.distanceMeters = distanceMeters
        self.strokeStyle = strokeStyle
        self.strokeCount = strokeCount
    }

    var durationSeconds: TimeInterval {
        max(0, endDate.timeIntervalSince(startDate))
    }

    /// 单趟配速（秒/100m）
    var paceSecondsPer100m: Double? {
        guard distanceMeters > 0, durationSeconds > 0 else { return nil }
        return durationSeconds / (distanceMeters / 100.0)
    }

    /// 单趟划手频率（SPM，次/分钟）
    var strokeRateSPM: Double? {
        guard durationSeconds > 0, strokeCount > 0 else { return nil }
        return strokeCount / (durationSeconds / 60.0)
    }

    /// 单趟 SWOLF（单趟时间秒数 + 单趟划水次数；值越低代表划水效率越高）
    var swolf: Double? {
        guard durationSeconds > 0, strokeCount > 0 else { return nil }
        return durationSeconds + strokeCount
    }
}

/// 健身/力量训练的分段记录（来自 Apple Watch 原生切组 / .segment 事件）
struct WorkoutSegmentMetric: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var index: Int
    var startDate: Date
    var endDate: Date
    var averageHeartRateBPM: Double?

    init(
        id: UUID = UUID(),
        index: Int,
        startDate: Date,
        endDate: Date,
        averageHeartRateBPM: Double? = nil
    ) {
        self.id = id
        self.index = index
        self.startDate = startDate
        self.endDate = endDate
        self.averageHeartRateBPM = averageHeartRateBPM
    }

    var durationSeconds: TimeInterval {
        max(0, endDate.timeIntervalSince(startDate))
    }
}

/// 健身心率区间分布项（用于 Swift Charts 心率区间分析）
struct HeartRateZoneBreakdown: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: Int { zoneNumber }
    let zoneNumber: Int
    let title: String
    let bpmRangeLabel: String
    let minutes: Double

    #if canImport(SwiftUI)
    var tintColor: Color {
        switch zoneNumber {
        case 1: return .gray
        case 2: return .blue
        case 3: return .green
        case 4: return .orange
        default: return .red
        }
    }
    #endif
}

/// 按泳姿汇总的统计结果
struct StrokeBreakdown: Identifiable, Equatable, Hashable, Sendable {
    var id: String { stroke.id }
    let stroke: SwimStroke
    let lapCount: Int
    let distanceMeters: Double
    let totalDurationSeconds: TimeInterval
    let totalStrokes: Double
    let averageSwolf: Double?

    var averagePaceSecondsPer100m: Double? {
        guard distanceMeters > 0, totalDurationSeconds > 0 else { return nil }
        return totalDurationSeconds / (distanceMeters / 100.0)
    }

    var averageStrokeRateSPM: Double? {
        guard totalDurationSeconds > 0, totalStrokes > 0 else { return nil }
        return totalStrokes / (totalDurationSeconds / 60.0)
    }

    var averageStrokesPerLap: Double? {
        guard lapCount > 0, totalStrokes > 0 else { return nil }
        return totalStrokes / Double(lapCount)
    }
}

/// 一次完整的运动复盘记录（支持泳池游泳与力量/HIIT/核心健身，由 HealthKit HKWorkout 组装）
struct SwimRecord: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var category: WorkoutCategory
    var startDate: Date
    var endDate: Date
    var durationSeconds: TimeInterval
    var totalDistanceMeters: Double
    var poolLengthMeters: Double
    var totalStrokes: Double
    var activeEnergyKcal: Double?
    var averageHeartRateBPM: Double?
    var maxHeartRateBPM: Double?
    var laps: [SwimLapMetric]
    /// 健身分段（用户在手表切组时记录）
    var segments: [WorkoutSegmentMetric]
    /// 心率区间分钟数分布（由 HealthKit 心率样本聚合）
    var heartRateZones: [HeartRateZoneBreakdown]
    /// 是否是内置演示数据
    var isSampleData: Bool
    /// 可选关联的本地训练计划 ID
    var matchedPlanId: UUID?

    init(
        id: UUID = UUID(),
        category: WorkoutCategory = .poolSwim,
        startDate: Date,
        endDate: Date,
        durationSeconds: TimeInterval,
        totalDistanceMeters: Double = 0,
        poolLengthMeters: Double = 25,
        totalStrokes: Double = 0,
        activeEnergyKcal: Double? = nil,
        averageHeartRateBPM: Double? = nil,
        maxHeartRateBPM: Double? = nil,
        laps: [SwimLapMetric] = [],
        segments: [WorkoutSegmentMetric] = [],
        heartRateZones: [HeartRateZoneBreakdown] = [],
        isSampleData: Bool = false,
        matchedPlanId: UUID? = nil
    ) {
        self.id = id
        self.category = category
        self.startDate = startDate
        self.endDate = endDate
        self.durationSeconds = durationSeconds
        self.totalDistanceMeters = totalDistanceMeters
        self.poolLengthMeters = poolLengthMeters
        self.totalStrokes = totalStrokes
        self.activeEnergyKcal = activeEnergyKcal
        self.averageHeartRateBPM = averageHeartRateBPM
        self.maxHeartRateBPM = maxHeartRateBPM
        self.laps = laps
        self.segments = segments
        self.heartRateZones = heartRateZones
        self.isSampleData = isSampleData
        self.matchedPlanId = matchedPlanId
    }

    var isSwimming: Bool { category.isSwimming }
    var isFitness: Bool { category.isFitness }

    /// 实际游泳移动耗时（优先用有效单趟累加，避免把池边休息时间算进划频）
    var activeSwimSeconds: TimeInterval {
        let lapSum = laps.reduce(0.0) { $0 + $1.durationSeconds }
        return lapSum > 0 ? lapSum : durationSeconds
    }

    /// 总体平均配速（秒/100m）
    var averagePaceSecondsPer100m: Double? {
        guard isSwimming, totalDistanceMeters > 0, activeSwimSeconds > 0 else { return nil }
        return activeSwimSeconds / (totalDistanceMeters / 100.0)
    }

    /// 平均划手频率（SPM，次/分钟）
    var averageStrokeRateSPM: Double? {
        guard isSwimming, activeSwimSeconds > 0, totalStrokes > 0 else { return nil }
        return totalStrokes / (activeSwimSeconds / 60.0)
    }

    /// 趟数
    var lapCount: Int {
        guard isSwimming else { return 0 }
        if !laps.isEmpty { return laps.count }
        guard poolLengthMeters > 0 else { return 0 }
        return Int((totalDistanceMeters / poolLengthMeters).rounded())
    }

    /// 平均每趟划水次数
    var averageStrokesPerLap: Double? {
        guard isSwimming, lapCount > 0, totalStrokes > 0 else { return nil }
        return totalStrokes / Double(lapCount)
    }

    /// 平均 SWOLF
    var averageSwolf: Double? {
        guard isSwimming else { return nil }
        let validSwolfs = laps.compactMap(\.swolf)
        if !validSwolfs.isEmpty {
            return validSwolfs.reduce(0, +) / Double(validSwolfs.count)
        }
        guard lapCount > 0, activeSwimSeconds > 0, totalStrokes > 0 else { return nil }
        return (activeSwimSeconds + totalStrokes) / Double(lapCount)
    }

    /// 每分钟平均热量消耗（千卡/分，常用于衡量健身训练密度）
    var kcalPerMinute: Double? {
        guard let kcal = activeEnergyKcal, durationSeconds > 60 else { return nil }
        return kcal / (durationSeconds / 60.0)
    }

    /// 主泳姿（距离最长的泳姿）
    var dominantStroke: SwimStroke {
        strokeBreakdowns.first?.stroke ?? .freestyle
    }

    /// 按泳姿分组拆解（按距离降序排列）
    var strokeBreakdowns: [StrokeBreakdown] {
        guard isSwimming, !laps.isEmpty else { return [] }
        let grouped = Dictionary(grouping: laps, by: \.strokeStyle)
        return grouped.map { stroke, strokeLaps in
            let dist = strokeLaps.reduce(0.0) { $0 + $1.distanceMeters }
            let dur = strokeLaps.reduce(0.0) { $0 + $1.durationSeconds }
            let strokes = strokeLaps.reduce(0.0) { $0 + $1.strokeCount }
            let swolfs = strokeLaps.compactMap(\.swolf)
            let avgSwolf = swolfs.isEmpty ? nil : swolfs.reduce(0, +) / Double(swolfs.count)
            return StrokeBreakdown(
                stroke: stroke,
                lapCount: strokeLaps.count,
                distanceMeters: dist,
                totalDurationSeconds: dur,
                totalStrokes: strokes,
                averageSwolf: avgSwolf
            )
        }
        .sorted { $0.distanceMeters > $1.distanceMeters }
    }

    /// 与目标计划的达成率（游泳按距离对比，健身按计划预估时长对比）
    func completionRatio(against plan: SwimPlan) -> Double? {
        if plan.isSwimming && isSwimming {
            guard plan.totalDistanceMeters > 0 else { return nil }
            return totalDistanceMeters / Double(plan.totalDistanceMeters)
        } else {
            guard plan.estimatedDurationSeconds > 0 else { return nil }
            return durationSeconds / plan.estimatedDurationSeconds
        }
    }

    /// 将心率样本序列聚合成 5 档通用心率区间（以常规心率分段估算）
    static func computeHeartRateZones(
        samples: [(start: Date, end: Date, bpm: Double)],
        fallbackDuration: TimeInterval
    ) -> [HeartRateZoneBreakdown] {
        guard !samples.isEmpty else { return [] }
        let defs: [(Int, String, String, Range<Double>)] = [
            (1, "热身恢复", "< 115 bpm", 0..<115),
            (2, "脂肪燃烧", "115–134 bpm", 115..<135),
            (3, "有氧耐力", "135–154 bpm", 135..<155),
            (4, "无氧强化", "155–174 bpm", 155..<175),
            (5, "极限冲刺", "≥ 175 bpm", 175..<300)
        ]

        var buckets: [Int: Double] = [1: 0, 2: 0, 3: 0, 4: 0, 5: 0]
        let sorted = samples.sorted { $0.start < $1.start }

        for idx in sorted.indices {
            let current = sorted[idx]
            let dt: Double
            if idx + 1 < sorted.count {
                dt = min(60.0, max(1.0, sorted[idx + 1].start.timeIntervalSince(current.start)))
            } else {
                let sampleDur = current.end.timeIntervalSince(current.start)
                dt = sampleDur > 0 ? min(60.0, sampleDur) : min(15.0, fallbackDuration / Double(max(1, sorted.count)))
            }
            if let matched = defs.first(where: { $0.3.contains(current.bpm) }) {
                buckets[matched.0, default: 0] += dt / 60.0
            }
        }

        return defs.map { zone, title, rangeLabel, _ in
            HeartRateZoneBreakdown(
                zoneNumber: zone,
                title: title,
                bpmRangeLabel: rangeLabel,
                minutes: buckets[zone] ?? 0
            )
        }
    }
}
