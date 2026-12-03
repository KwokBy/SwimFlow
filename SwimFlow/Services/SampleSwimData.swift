import Foundation

/// 逼真的游泳与健身复盘演示数据，便于在模拟器或首次真实训练前预览完整复盘界面
enum SampleSwimData {
    static var bodyReadiness: BodyReadinessSnapshot {
        BodyReadinessSnapshot(
            capturedAt: Date(),
            restingHeartRateBPM: 56,
            restingHeartRate7DayAvgBPM: 55,
            hrvSDNNMs: 62,
            hrv7DayAvgMs: 58,
            lastNightSleepHours: 7.4,
            sleep7DayAvgHours: 7.1,
            bodyMassKg: 71.5,
            vo2Max: 46.8,
            isSampleData: true
        )
    }

    static var records: [SwimRecord] {
        [
            makePushDayStrengthSample(),
            makeMixedIntervalSample(),
            makeHiitBurnSample(),
            makeEnduranceFreestyleSample(),
            makeBreaststrokeEfficiencySample()
        ]
        .sorted { $0.startDate > $1.startDate }
    }

    /// 1. 昨天傍晚：推日 · 胸肩三头力量训练（52 分钟，含 15 个切组分段与 5 档心率区间）
    private static func makePushDayStrengthSample() -> SwimRecord {
        let baseStart = Calendar.current.date(byAdding: .hour, value: -18, to: Date()) ?? Date().addingTimeInterval(-64800)
        var segments: [WorkoutSegmentMetric] = []
        var cursor = baseStart

        // 15 组力量分段 + 组间休息
        let hrSeries: [Double] = [108, 126, 134, 139, 144, 132, 138, 145, 148, 130, 137, 142, 124, 129, 135]
        for idx in 0..<15 {
            let setDuration = TimeInterval(42 + (idx % 4) * 6)
            let end = cursor.addingTimeInterval(setDuration)
            segments.append(
                WorkoutSegmentMetric(
                    index: idx + 1,
                    startDate: cursor,
                    endDate: end,
                    averageHeartRateBPM: hrSeries[idx]
                )
            )
            cursor = end.addingTimeInterval(idx < 14 ? 85 : 180)
        }

        let zones: [HeartRateZoneBreakdown] = [
            HeartRateZoneBreakdown(zoneNumber: 1, title: "热身恢复", bpmRangeLabel: "< 115 bpm", minutes: 12.5),
            HeartRateZoneBreakdown(zoneNumber: 2, title: "脂肪燃烧", bpmRangeLabel: "115–134 bpm", minutes: 24.0),
            HeartRateZoneBreakdown(zoneNumber: 3, title: "有氧耐力", bpmRangeLabel: "135–154 bpm", minutes: 13.5),
            HeartRateZoneBreakdown(zoneNumber: 4, title: "无氧强化", bpmRangeLabel: "155–174 bpm", minutes: 2.0),
            HeartRateZoneBreakdown(zoneNumber: 5, title: "极限冲刺", bpmRangeLabel: "≥ 175 bpm", minutes: 0.0)
        ]

        return SwimRecord(
            id: UUID(uuidString: "99999999-2222-2222-2222-222222220001")!,
            category: .traditionalStrength,
            startDate: baseStart,
            endDate: baseStart.addingTimeInterval(52 * 60),
            durationSeconds: 52 * 60,
            activeEnergyKcal: 342,
            averageHeartRateBPM: 128,
            maxHeartRateBPM: 161,
            segments: segments,
            heartRateZones: zones,
            isSampleData: true,
            matchedPlanId: SwimTemplates.pushDayChestShoulders.id
        )
    }

    /// 2. 前天：自由泳间歇 + 蛙泳放松（1200m / 48趟，含多泳姿与稳定划频）
    private static func makeMixedIntervalSample() -> SwimRecord {
        let baseStart = Calendar.current.date(byAdding: .hour, value: -42, to: Date()) ?? Date().addingTimeInterval(-151200)

        var laps: [SwimLapMetric] = []
        var cursor = baseStart
        var lapIdx = 1

        for i in 0..<8 {
            let duration = 27.5 + Double(i % 3) * 0.6
            let strokes = 18.0 + Double(i % 2)
            let end = cursor.addingTimeInterval(duration)
            laps.append(SwimLapMetric(lapIndex: lapIdx, startDate: cursor, endDate: end, distanceMeters: 25, strokeStyle: .freestyle, strokeCount: strokes))
            cursor = end.addingTimeInterval(i == 7 ? 35 : 0)
            lapIdx += 1
        }

        for setIndex in 0..<6 {
            for lapInSet in 0..<4 {
                let fatigue = Double(setIndex) * 0.25
                let duration = 24.2 + fatigue + Double(lapInSet) * 0.35
                let strokes = 16.0 + Double((setIndex + lapInSet) % 2)
                let end = cursor.addingTimeInterval(duration)
                laps.append(SwimLapMetric(lapIndex: lapIdx, startDate: cursor, endDate: end, distanceMeters: 25, strokeStyle: .freestyle, strokeCount: strokes))
                cursor = end
                lapIdx += 1
            }
            cursor = cursor.addingTimeInterval(25)
        }

        for i in 0..<8 {
            let duration = 30.5 + Double(i % 3) * 0.7
            let strokes = 17.0 + Double(i % 2)
            let end = cursor.addingTimeInterval(duration)
            laps.append(SwimLapMetric(lapIndex: lapIdx, startDate: cursor, endDate: end, distanceMeters: 25, strokeStyle: .backstroke, strokeCount: strokes))
            cursor = end.addingTimeInterval(i == 7 ? 30 : 0)
            lapIdx += 1
        }

        for i in 0..<8 {
            let duration = 33.8 + Double(i % 2) * 0.9
            let strokes = 11.0 + Double(i % 2)
            let end = cursor.addingTimeInterval(duration)
            laps.append(SwimLapMetric(lapIndex: lapIdx, startDate: cursor, endDate: end, distanceMeters: 25, strokeStyle: .breaststroke, strokeCount: strokes))
            cursor = end
            lapIdx += 1
        }

        let totalStrokes = laps.reduce(0.0) { $0 + $1.strokeCount }
        return SwimRecord(
            id: UUID(uuidString: "99999999-1111-1111-1111-111111110001")!,
            category: .poolSwim,
            startDate: baseStart,
            endDate: cursor,
            durationSeconds: cursor.timeIntervalSince(baseStart),
            totalDistanceMeters: Double(laps.count) * 25,
            poolLengthMeters: 25,
            totalStrokes: totalStrokes,
            activeEnergyKcal: 368,
            averageHeartRateBPM: 146,
            maxHeartRateBPM: 169,
            laps: laps,
            isSampleData: true,
            matchedPlanId: SwimTemplates.freestyleInterval1500.id
        )
    }

    /// 3. 3 天前：20分钟全身 HIIT 燃脂
    private static func makeHiitBurnSample() -> SwimRecord {
        let baseStart = Calendar.current.date(byAdding: .day, value: -3, to: Date()) ?? Date().addingTimeInterval(-259200)
        var segments: [WorkoutSegmentMetric] = []
        var cursor = baseStart.addingTimeInterval(180)
        for idx in 1...16 {
            let end = cursor.addingTimeInterval(40)
            segments.append(
                WorkoutSegmentMetric(
                    index: idx,
                    startDate: cursor,
                    endDate: end,
                    averageHeartRateBPM: 148 + Double((idx % 4) * 6)
                )
            )
            cursor = end.addingTimeInterval(20)
        }

        let zones: [HeartRateZoneBreakdown] = [
            HeartRateZoneBreakdown(zoneNumber: 1, title: "热身恢复", bpmRangeLabel: "< 115 bpm", minutes: 2.5),
            HeartRateZoneBreakdown(zoneNumber: 2, title: "脂肪燃烧", bpmRangeLabel: "115–134 bpm", minutes: 3.5),
            HeartRateZoneBreakdown(zoneNumber: 3, title: "有氧耐力", bpmRangeLabel: "135–154 bpm", minutes: 7.0),
            HeartRateZoneBreakdown(zoneNumber: 4, title: "无氧强化", bpmRangeLabel: "155–174 bpm", minutes: 6.8),
            HeartRateZoneBreakdown(zoneNumber: 5, title: "极限冲刺", bpmRangeLabel: "≥ 175 bpm", minutes: 1.2)
        ]

        return SwimRecord(
            id: UUID(uuidString: "99999999-2222-2222-2222-222222220002")!,
            category: .hiit,
            startDate: baseStart,
            endDate: baseStart.addingTimeInterval(21 * 60),
            durationSeconds: 21 * 60,
            activeEnergyKcal: 264,
            averageHeartRateBPM: 153,
            maxHeartRateBPM: 179,
            segments: segments,
            heartRateZones: zones,
            isSampleData: true,
            matchedPlanId: SwimTemplates.hiitFullBody20Min.id
        )
    }

    /// 4. 4 天前：有氧自由泳耐力 1000m（40 趟）
    private static func makeEnduranceFreestyleSample() -> SwimRecord {
        let baseStart = Calendar.current.date(byAdding: .day, value: -4, to: Date()) ?? Date().addingTimeInterval(-345600)
        var laps: [SwimLapMetric] = []
        var cursor = baseStart

        for i in 1...40 {
            let isCooldown = i > 32
            let stroke: SwimStroke = isCooldown ? .breaststroke : .freestyle
            let duration = isCooldown ? 34.0 + Double(i % 3) * 0.5 : 26.8 + Double(i % 4) * 0.4
            let strokes = isCooldown ? 12.0 : 17.0 + Double(i % 2)
            let end = cursor.addingTimeInterval(duration)
            laps.append(SwimLapMetric(lapIndex: i, startDate: cursor, endDate: end, distanceMeters: 25, strokeStyle: stroke, strokeCount: strokes))
            let rest: TimeInterval = (i % 8 == 0 && i < 40) ? 25 : 0
            cursor = end.addingTimeInterval(rest)
        }

        return SwimRecord(
            id: UUID(uuidString: "99999999-1111-1111-1111-111111110002")!,
            category: .poolSwim,
            startDate: baseStart,
            endDate: cursor,
            durationSeconds: cursor.timeIntervalSince(baseStart),
            totalDistanceMeters: 1000,
            poolLengthMeters: 25,
            totalStrokes: laps.reduce(0.0) { $0 + $1.strokeCount },
            activeEnergyKcal: 295,
            averageHeartRateBPM: 138,
            maxHeartRateBPM: 155,
            laps: laps,
            isSampleData: true,
            matchedPlanId: SwimTemplates.aerobicEndurance1000.id
        )
    }

    /// 5. 6 天前：蛙泳长划距技术课 800m（32 趟）
    private static func makeBreaststrokeEfficiencySample() -> SwimRecord {
        let baseStart = Calendar.current.date(byAdding: .day, value: -6, to: Date()) ?? Date().addingTimeInterval(-518400)
        var laps: [SwimLapMetric] = []
        var cursor = baseStart

        for i in 1...32 {
            let duration = 31.5 + Double(i % 3) * 0.8
            let strokes = 10.0 + Double(i % 2)
            let end = cursor.addingTimeInterval(duration)
            laps.append(SwimLapMetric(lapIndex: i, startDate: cursor, endDate: end, distanceMeters: 25, strokeStyle: .breaststroke, strokeCount: strokes))
            let rest: TimeInterval = (i % 4 == 0 && i < 32) ? 20 : 0
            cursor = end.addingTimeInterval(rest)
        }

        return SwimRecord(
            id: UUID(uuidString: "99999999-1111-1111-1111-111111110003")!,
            category: .poolSwim,
            startDate: baseStart,
            endDate: cursor,
            durationSeconds: cursor.timeIntervalSince(baseStart),
            totalDistanceMeters: 800,
            poolLengthMeters: 25,
            totalStrokes: laps.reduce(0.0) { $0 + $1.strokeCount },
            activeEnergyKcal: 240,
            averageHeartRateBPM: 129,
            maxHeartRateBPM: 144,
            laps: laps,
            isSampleData: true,
            matchedPlanId: SwimTemplates.breaststrokeTechnique1200.id
        )
    }
}
