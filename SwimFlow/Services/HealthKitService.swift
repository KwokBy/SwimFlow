import Combine
import Foundation
@preconcurrency import HealthKit

/// 负责从 Apple HealthKit 读取游泳与健身训练数据 + 身体恢复状态
/// 性能优化：所有 HealthKit 样本查询、心率区间聚合与逐趟拆解全部在后台并发执行，仅在最后一次性发布到主线程，彻底消除掉帧卡顿。
@MainActor
final class HealthKitService: ObservableObject {
    @Published private(set) var isAvailable: Bool = HKHealthStore.isHealthDataAvailable()
    @Published private(set) var hasRequestedAuthorization: Bool = false
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var records: [SwimRecord] = []
    @Published private(set) var bodyReadiness: BodyReadinessSnapshot?
    @Published private(set) var errorMessage: String?
    @Published var showSampleData: Bool = false

    private let healthStore = HKHealthStore()
    private var lastRefreshDate: Date?

    private var readTypes: Set<HKObjectType> {
        Set([
            HKObjectType.workoutType(),
            HKQuantityType(.distanceSwimming),
            HKQuantityType(.swimmingStrokeCount),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.heartRate),
            HKQuantityType(.restingHeartRate),
            HKQuantityType(.heartRateVariabilitySDNN),
            HKQuantityType(.bodyMass),
            HKQuantityType(.vo2Max),
            HKCategoryType(.sleepAnalysis)
        ])
    }

    /// 请求 HealthKit 只读权限（可选立即刷新，避免调用方重复拉取两次）
    func requestAuthorization(autoRefresh: Bool = true) async {
        guard HKHealthStore.isHealthDataAvailable() else {
            isAvailable = false
            errorMessage = "当前设备不支持 Apple 健康（HealthKit）"
            return
        }
        errorMessage = nil
        do {
            try await healthStore.requestAuthorization(toShare: [], read: readTypes)
            hasRequestedAuthorization = true
            if autoRefresh {
                await refreshAllHealthData(force: true)
            }
        } catch {
            errorMessage = "健康数据授权失败：\(error.localizedDescription)"
        }
    }

    /// 并发刷新训练记录与身体恢复状态（带防抖，避免短时间内重复触发卡顿）
    func refreshAllHealthData(limit: Int = 25, force: Bool = false) async {
        if isLoading { return }
        if !force, let last = lastRefreshDate, Date().timeIntervalSince(last) < 3 {
            return
        }

        isLoading = true
        errorMessage = nil
        defer {
            isLoading = false
            lastRefreshDate = Date()
        }

        guard HKHealthStore.isHealthDataAvailable() else {
            isAvailable = false
            if showSampleData {
                records = SampleSwimData.records
                bodyReadiness = SampleSwimData.bodyReadiness
            }
            return
        }

        let store = self.healthStore
        let allowSample = self.showSampleData

        // 后台并发执行训练列表解析与身体指标读取，主线程零阻塞
        async let fetchedRecordsResult: Result<[SwimRecord], Error> = Task.detached(priority: .userInitiated) {
            do {
                let items = try await Self.fetchAndParseWorkoutsOffMain(healthStore: store, limit: limit)
                return .success(items)
            } catch {
                return .failure(error)
            }
        }.value

        async let fetchedReadiness: BodyReadinessSnapshot = Task.detached(priority: .userInitiated) {
            await Self.fetchBodyReadinessOffMain(healthStore: store)
        }.value

        let (recordsResult, snapshot) = await (fetchedRecordsResult, fetchedReadiness)

        switch recordsResult {
        case .success(let parsed):
            if parsed.isEmpty && allowSample {
                records = SampleSwimData.records
            } else {
                records = parsed
            }
        case .failure(let error):
            errorMessage = "读取训练记录失败：\(error.localizedDescription)"
            if allowSample {
                records = SampleSwimData.records
            }
        }

        if snapshot.hasAnyMetric {
            bodyReadiness = snapshot
        } else if allowSample {
            bodyReadiness = SampleSwimData.bodyReadiness
        } else {
            bodyReadiness = snapshot
        }
    }

    func loadBodyReadiness() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            if showSampleData {
                bodyReadiness = SampleSwimData.bodyReadiness
            }
            return
        }
        let store = self.healthStore
        let snapshot = await Task.detached(priority: .utility) {
            await Self.fetchBodyReadinessOffMain(healthStore: store)
        }.value

        if snapshot.hasAnyMetric {
            bodyReadiness = snapshot
        } else if showSampleData {
            bodyReadiness = SampleSwimData.bodyReadiness
        } else {
            bodyReadiness = snapshot
        }
    }

    func toggleSampleData(_ enabled: Bool) {
        showSampleData = enabled
        if enabled {
            if records.allSatisfy(\.isSampleData) || records.isEmpty {
                records = SampleSwimData.records
            }
            if bodyReadiness == nil || !(bodyReadiness?.hasAnyMetric ?? false) || bodyReadiness?.isSampleData == true {
                bodyReadiness = SampleSwimData.bodyReadiness
            }
        } else {
            records.removeAll(where: \.isSampleData)
            if bodyReadiness?.isSampleData == true {
                bodyReadiness = nil
            }
        }
    }

    // MARK: - 后台并发解析（nonisolated，彻底脱离 MainActor）

    private nonisolated static func fetchAndParseWorkoutsOffMain(
        healthStore: HKHealthStore,
        limit: Int
    ) async throws -> [SwimRecord] {
        let subpredicates = WorkoutCategory.allCases.map {
            HKQuery.predicateForWorkouts(with: $0.hkActivityType)
        }
        let combinedPredicate = NSCompoundPredicate(orPredicateWithSubpredicates: subpredicates)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(combinedPredicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: limit
        )
        let workouts = try await descriptor.result(for: healthStore)
        guard !workouts.isEmpty else { return [] }

        // 使用 TaskGroup 并发拆解所有训练记录（单次受限于前 limit 场，速度提升 5~10x）
        return await withTaskGroup(of: (Int, SwimRecord?).self, returning: [SwimRecord].self) { group in
            for (index, workout) in workouts.enumerated() {
                guard let category = WorkoutCategory.fromHealthKit(workout.workoutActivityType) else { continue }
                group.addTask {
                    let record = await buildRecordOffMain(healthStore: healthStore, workout: workout, category: category)
                    return (index, record)
                }
            }

            var indexed: [(Int, SwimRecord)] = []
            indexed.reserveCapacity(workouts.count)
            for await (idx, rec) in group {
                if let rec {
                    indexed.append((idx, rec))
                }
            }
            return indexed.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    private nonisolated static func fetchBodyReadinessOffMain(healthStore: HKHealthStore) async -> BodyReadinessSnapshot {
        let now = Date()
        let sevenDaysAgo = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now.addingTimeInterval(-7 * 86400)
        let ninetyDaysAgo = Calendar.current.date(byAdding: .day, value: -90, to: now) ?? now.addingTimeInterval(-90 * 86400)

        let bpmUnit = HKUnit.count().unitDivided(by: .minute())
        let msUnit = HKUnit.secondUnit(with: .milli)
        let kgUnit = HKUnit.gramUnit(with: .kilo)
        let vo2Unit = HKUnit.literUnit(with: .milli).unitDivided(by: HKUnit.gramUnit(with: .kilo).unitMultiplied(by: .minute()))

        async let rhrSamples = fetchQuantitySamples(healthStore: healthStore, identifier: .restingHeartRate, start: sevenDaysAgo, end: now)
        async let hrvSamples = fetchQuantitySamples(healthStore: healthStore, identifier: .heartRateVariabilitySDNN, start: sevenDaysAgo, end: now)
        async let weightSamples = fetchQuantitySamples(healthStore: healthStore, identifier: .bodyMass, start: ninetyDaysAgo, end: now, limit: 1)
        async let vo2Samples = fetchQuantitySamples(healthStore: healthStore, identifier: .vo2Max, start: ninetyDaysAgo, end: now, limit: 1)
        async let sleepMetrics = fetchSleepMetrics(healthStore: healthStore, now: now)

        let rhrValues = (await rhrSamples).map { $0.quantity.doubleValue(for: bpmUnit) }
        let hrvValues = (await hrvSamples).map { $0.quantity.doubleValue(for: msUnit) }
        let latestWeight = (await weightSamples).first?.quantity.doubleValue(for: kgUnit)
        let latestVO2 = (await vo2Samples).first?.quantity.doubleValue(for: vo2Unit)
        let (lastNightSleep, avgSleep7d) = await sleepMetrics

        return BodyReadinessSnapshot(
            capturedAt: now,
            restingHeartRateBPM: rhrValues.first,
            restingHeartRate7DayAvgBPM: rhrValues.isEmpty ? nil : rhrValues.reduce(0, +) / Double(rhrValues.count),
            hrvSDNNMs: hrvValues.first,
            hrv7DayAvgMs: hrvValues.isEmpty ? nil : hrvValues.reduce(0, +) / Double(hrvValues.count),
            lastNightSleepHours: lastNightSleep,
            sleep7DayAvgHours: avgSleep7d,
            bodyMassKg: latestWeight,
            vo2Max: latestVO2,
            isSampleData: false
        )
    }

    private nonisolated static func fetchQuantitySamples(
        healthStore: HKHealthStore,
        identifier: HKQuantityTypeIdentifier,
        start: Date,
        end: Date,
        limit: Int? = nil
    ) async -> [HKQuantitySample] {
        let type = HKQuantityType(identifier)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: limit
        )
        return (try? await descriptor.result(for: healthStore)) ?? []
    }

    private nonisolated static func fetchSleepMetrics(healthStore: HKHealthStore, now: Date) async -> (lastNightHours: Double?, avg7DayHours: Double?) {
        let calendar = Calendar.current
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now.addingTimeInterval(-7 * 86400)
        let sleepType = HKCategoryType(.sleepAnalysis)
        let predicate = HKQuery.predicateForSamples(withStart: sevenDaysAgo, end: now, options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: sleepType, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        guard let samples = try? await descriptor.result(for: healthStore), !samples.isEmpty else {
            return (nil, nil)
        }

        let asleepValues: Set<Int> = [
            HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
            HKCategoryValueSleepAnalysis.asleepCore.rawValue,
            HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
            HKCategoryValueSleepAnalysis.asleepREM.rawValue
        ]
        let asleepSamples = samples.filter { asleepValues.contains($0.value) }
        guard !asleepSamples.isEmpty else { return (nil, nil) }

        var nightDurations: [Date: TimeInterval] = [:]
        for sample in asleepSamples {
            let wakeDay = calendar.startOfDay(for: sample.endDate)
            let duration = max(0, sample.endDate.timeIntervalSince(sample.startDate))
            nightDurations[wakeDay, default: 0] += duration
        }

        let sortedNights = nightDurations.sorted { $0.key > $1.key }
        let lastNightHours = sortedNights.first.map { $0.value / 3600.0 }
        let totalHours = sortedNights.reduce(0.0) { $0 + $1.value / 3600.0 }
        let avgHours = sortedNights.isEmpty ? nil : totalHours / Double(sortedNights.count)
        return (lastNightHours, avgHours)
    }

    private nonisolated static func buildRecordOffMain(
        healthStore: HKHealthStore,
        workout: HKWorkout,
        category: WorkoutCategory
    ) async -> SwimRecord {
        let energyKcal = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?
            .sumQuantity()?.doubleValue(for: .kilocalorie())

        let heartRateUnit = HKUnit.count().unitDivided(by: .minute())
        let hrStats = workout.statistics(for: HKQuantityType(.heartRate))
        let avgHR = hrStats?.averageQuantity()?.doubleValue(for: heartRateUnit)
        let maxHR = hrStats?.maximumQuantity()?.doubleValue(for: heartRateUnit)

        async let hrSamplesTask = fetchHeartRateSamples(healthStore: healthStore, for: workout)
        async let strokeSamplesTask: [HKQuantitySample] = category.isSwimming
            ? fetchStrokeSamples(healthStore: healthStore, for: workout)
            : []

        let heartRateSamples = await hrSamplesTask
        let hrTuples = heartRateSamples.map { sample in
            (
                start: sample.startDate,
                end: sample.endDate,
                bpm: sample.quantity.doubleValue(for: heartRateUnit)
            )
        }
        let hrZones = SwimRecord.computeHeartRateZones(
            samples: hrTuples,
            fallbackDuration: workout.duration
        )

        if category.isSwimming {
            let poolLength: Double = {
                if let lapQty = workout.metadata?[HKMetadataKeyLapLength] as? HKQuantity {
                    let meters = lapQty.doubleValue(for: .meter())
                    if meters > 0 { return meters }
                }
                return 25.0
            }()

            let totalDistance = workout.statistics(for: HKQuantityType(.distanceSwimming))?
                .sumQuantity()?.doubleValue(for: .meter()) ?? 0

            let totalStrokesStat = workout.statistics(for: HKQuantityType(.swimmingStrokeCount))?
                .sumQuantity()?.doubleValue(for: .count()) ?? 0

            let strokeSamples = await strokeSamplesTask
            let laps = extractLapMetricsLinear(
                from: workout,
                strokeSamples: strokeSamples,
                poolLength: poolLength
            )

            let computedStrokesFromLaps = laps.reduce(0.0) { $0 + $1.strokeCount }
            let finalTotalStrokes = totalStrokesStat > 0 ? totalStrokesStat : computedStrokesFromLaps
            let finalDistance = totalDistance > 0 ? totalDistance : Double(laps.count) * poolLength

            return SwimRecord(
                id: workout.uuid,
                category: .poolSwim,
                startDate: workout.startDate,
                endDate: workout.endDate,
                durationSeconds: workout.duration,
                totalDistanceMeters: finalDistance,
                poolLengthMeters: poolLength,
                totalStrokes: finalTotalStrokes,
                activeEnergyKcal: energyKcal,
                averageHeartRateBPM: avgHR,
                maxHeartRateBPM: maxHR,
                laps: laps,
                segments: [],
                heartRateZones: hrZones,
                isSampleData: false
            )
        } else {
            let segments = extractFitnessSegmentsLinear(from: workout, heartRateSamples: hrTuples)
            return SwimRecord(
                id: workout.uuid,
                category: category,
                startDate: workout.startDate,
                endDate: workout.endDate,
                durationSeconds: workout.duration,
                totalDistanceMeters: 0,
                poolLengthMeters: 25,
                totalStrokes: 0,
                activeEnergyKcal: energyKcal,
                averageHeartRateBPM: avgHR,
                maxHeartRateBPM: maxHR,
                laps: [],
                segments: segments,
                heartRateZones: hrZones,
                isSampleData: false
            )
        }
    }

    private nonisolated static func fetchHeartRateSamples(
        healthStore: HKHealthStore,
        for workout: HKWorkout
    ) async -> [HKQuantitySample] {
        let hrType = HKQuantityType(.heartRate)
        let windowPredicate = HKQuery.predicateForSamples(
            withStart: workout.startDate,
            end: workout.endDate,
            options: .strictStartDate
        )
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: hrType, predicate: windowPredicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        return (try? await descriptor.result(for: healthStore)) ?? []
    }

    private nonisolated static func fetchStrokeSamples(
        healthStore: HKHealthStore,
        for workout: HKWorkout
    ) async -> [HKQuantitySample] {
        let strokeType = HKQuantityType(.swimmingStrokeCount)
        let predicate = HKQuery.predicateForObjects(from: workout)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: strokeType, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        if let linked = try? await descriptor.result(for: healthStore), !linked.isEmpty {
            return linked
        }

        let windowPredicate = HKQuery.predicateForSamples(
            withStart: workout.startDate,
            end: workout.endDate,
            options: .strictStartDate
        )
        let fallbackDescriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: strokeType, predicate: windowPredicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        return (try? await fallbackDescriptor.result(for: healthStore)) ?? []
    }

    /// 双指针 O(N+M) 线性分段心率聚合（替代原 O(N*M) 嵌套 filter）
    private nonisolated static func extractFitnessSegmentsLinear(
        from workout: HKWorkout,
        heartRateSamples: [(start: Date, end: Date, bpm: Double)]
    ) -> [WorkoutSegmentMetric] {
        let segmentEvents = (workout.workoutEvents ?? [])
            .filter { $0.type == .segment || $0.type == .lap }
            .sorted { $0.dateInterval.start < $1.dateInterval.start }

        guard !segmentEvents.isEmpty else { return [] }

        var cursor = 0
        var results: [WorkoutSegmentMetric] = []
        results.reserveCapacity(segmentEvents.count)

        for (idx, event) in segmentEvents.enumerated() {
            let segStart = event.dateInterval.start
            let segEnd = event.dateInterval.end

            while cursor < heartRateSamples.count && heartRateSamples[cursor].start < segStart {
                cursor += 1
            }
            var sum = 0.0
            var count = 0
            var probe = cursor
            while probe < heartRateSamples.count && heartRateSamples[probe].start <= segEnd {
                sum += heartRateSamples[probe].bpm
                count += 1
                probe += 1
            }

            results.append(
                WorkoutSegmentMetric(
                    index: idx + 1,
                    startDate: segStart,
                    endDate: segEnd,
                    averageHeartRateBPM: count > 0 ? (sum / Double(count)) : nil
                )
            )
        }
        return results
    }

    /// 双指针 O(N+M) 线性逐趟划数匹配（替代原 O(N*M) 全量 filter）
    private nonisolated static func extractLapMetricsLinear(
        from workout: HKWorkout,
        strokeSamples: [HKQuantitySample],
        poolLength: Double
    ) -> [SwimLapMetric] {
        let lapEvents = (workout.workoutEvents ?? [])
            .filter { $0.type == .lap }
            .sorted { $0.dateInterval.start < $1.dateInterval.start }

        if !lapEvents.isEmpty {
            var sampleIdx = 0
            var results: [SwimLapMetric] = []
            results.reserveCapacity(lapEvents.count)

            for (index, event) in lapEvents.enumerated() {
                let lapStart = event.dateInterval.start
                let lapEnd = event.dateInterval.end
                let lowBound = lapStart.addingTimeInterval(-1.0)
                let highBound = lapEnd.addingTimeInterval(1.0)

                while sampleIdx < strokeSamples.count {
                    let s = strokeSamples[sampleIdx]
                    let mid = s.startDate.addingTimeInterval(s.endDate.timeIntervalSince(s.startDate) / 2.0)
                    if mid < lowBound {
                        sampleIdx += 1
                    } else {
                        break
                    }
                }

                var lapStrokes = 0.0
                var sampleFallbackStroke: SwimStroke?
                while sampleIdx < strokeSamples.count {
                    let s = strokeSamples[sampleIdx]
                    let mid = s.startDate.addingTimeInterval(s.endDate.timeIntervalSince(s.startDate) / 2.0)
                    if mid <= highBound {
                        lapStrokes += s.quantity.doubleValue(for: .count())
                        if sampleFallbackStroke == nil,
                           let styleRaw = s.metadata?[HKMetadataKeySwimmingStrokeStyle] as? Int,
                           let hkStyle = HKSwimmingStrokeStyle(rawValue: styleRaw) {
                            sampleFallbackStroke = SwimStroke.fromHealthKit(hkStyle)
                        }
                        sampleIdx += 1
                    } else {
                        break
                    }
                }

                let eventStroke: SwimStroke = {
                    if let styleRaw = event.metadata?[HKMetadataKeySwimmingStrokeStyle] as? Int,
                       let hkStyle = HKSwimmingStrokeStyle(rawValue: styleRaw) {
                        return SwimStroke.fromHealthKit(hkStyle)
                    }
                    return sampleFallbackStroke ?? .choice
                }()

                results.append(
                    SwimLapMetric(
                        lapIndex: index + 1,
                        startDate: lapStart,
                        endDate: lapEnd,
                        distanceMeters: poolLength,
                        strokeStyle: eventStroke,
                        strokeCount: lapStrokes
                    )
                )
            }
            return results
        }

        if !strokeSamples.isEmpty {
            return strokeSamples.enumerated().map { idx, sample in
                let stroke: SwimStroke = {
                    if let styleRaw = sample.metadata?[HKMetadataKeySwimmingStrokeStyle] as? Int,
                       let hkStyle = HKSwimmingStrokeStyle(rawValue: styleRaw) {
                        return SwimStroke.fromHealthKit(hkStyle)
                    }
                    return .choice
                }()
                return SwimLapMetric(
                    lapIndex: idx + 1,
                    startDate: sample.startDate,
                    endDate: sample.endDate,
                    distanceMeters: poolLength,
                    strokeStyle: stroke,
                    strokeCount: sample.quantity.doubleValue(for: .count())
                )
            }
        }

        return []
    }
}
