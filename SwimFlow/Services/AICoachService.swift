import Combine
import Foundation

enum AICoachError: LocalizedError, Sendable {
    case gatewayNotConfigured
    case invalidEndpointURL
    case networkFailure(String)
    case rateLimited(String)
    case httpError(statusCode: Int, message: String)
    case invalidResponse(String)

    var errorDescription: String? {
        switch self {
        case .gatewayNotConfigured:
            return "尚未配置 AI 教练云端网关。请按 README 免费部署自己的 Cloudflare Worker，并在 Config.local.xcconfig 填入 SWIMFLOW_AI_GATEWAY_HOST。"
        case .invalidEndpointURL:
            return "教练服务地址格式异常。"
        case .networkFailure(let detail):
            return "网络连接失败，请确认网络通畅后重试（\(detail)）。"
        case .rateLimited(let message):
            return message.isEmpty ? "分析过于频繁，请稍后再试。" : message
        case .httpError(let code, let message):
            let text = message.isEmpty ? "HTTP \(code)" : message
            return "教练服务暂时不可用（\(text)）。"
        case .invalidResponse(let detail):
            return "复盘结果解析失败：\(detail)"
        }
    }
}

/// 单次训练无状态 AI 教练与初始化专属规划服务（直连用户自托管的 Cloudflare Workers 无状态网关，云端不存储任何用户数据）
@MainActor
final class AICoachService: ObservableObject {
    static let placeholderGatewayHost = "your-swimflow-cloud.workers.dev"
    static let analyzeEndpointPath = "/v1/analyze/workout"
    static let onboardingEndpointPath = "/v1/onboarding/plan"
    static let appClientHeaderValue = "swimflow-ios-v1"

    /// 从 Info.plist（由 Config.xcconfig / Config.local.xcconfig 注入）解析 AI 教练网关基地址
    static var defaultGatewayBaseURL: String {
        let rawHost = (Bundle.main.object(forInfoDictionaryKey: "SwimFlowAIGatewayHost") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return normalizeGatewayBaseURL(rawHost)
    }

    static func normalizeGatewayBaseURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("$(") else { return "" }
        let withoutTrailingSlash = trimmed.replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
        if withoutTrailingSlash.lowercased().hasPrefix("http://") || withoutTrailingSlash.lowercased().hasPrefix("https://") {
            return withoutTrailingSlash
        }
        return "https://\(withoutTrailingSlash)"
    }

    static func isConfiguredGatewayURL(_ baseURL: String) -> Bool {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return !trimmed.contains(placeholderGatewayHost) && !trimmed.contains("your-subdomain.workers.dev")
    }

    @Published private(set) var analyzingRecordIds: Set<UUID> = []
    @Published private(set) var lastErrorByRecord: [UUID: String] = [:]
    @Published private(set) var isGeneratingOnboardingPlan: Bool = false

    private let session: URLSession
    private let gatewayBaseURLOverride: String?

    init(session: URLSession? = nil, gatewayBaseURL: String? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 75
            config.timeoutIntervalForResource = 90
            self.session = URLSession(configuration: config)
        }
        self.gatewayBaseURLOverride = gatewayBaseURL.map(Self.normalizeGatewayBaseURL)
    }

    var activeGatewayBaseURL: String {
        if let override = gatewayBaseURLOverride, !override.isEmpty {
            return override
        }
        return Self.defaultGatewayBaseURL
    }

    func isAnalyzing(_ recordId: UUID) -> Bool {
        analyzingRecordIds.contains(recordId)
    }

    func errorMessage(for recordId: UUID) -> String? {
        lastErrorByRecord[recordId]
    }

    func clearError(for recordId: UUID) {
        lastErrorByRecord.removeValue(forKey: recordId)
    }

    // MARK: - 1. 组装单次训练数据包（含本次实测 + 下一次既定排期，用于动态调整下一次计划）

    func buildSingleWorkoutRequest(
        record: SwimRecord,
        matchedPlan: SwimPlan?,
        nextUpcomingSession: (session: ScheduledSession, plan: SwimPlan)? = nil,
        feedback: WorkoutSubjectiveFeedback?,
        bodyReadiness: BodyReadinessSnapshot?,
        profile: AthleteProfile,
        userQuestion: String?
    ) -> SingleWorkoutAnalyzeRequest {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        let lapRates = record.laps.compactMap(\.strokeRateSPM)
        var firstHalfSPM: Double?
        var secondHalfSPM: Double?
        if lapRates.count >= 4 {
            let mid = lapRates.count / 2
            let first = lapRates[..<mid]
            let second = lapRates[mid...]
            firstHalfSPM = round1(first.reduce(0, +) / Double(first.count))
            secondHalfSPM = round1(second.reduce(0, +) / Double(second.count))
        }

        let lapPayloads: [SingleWorkoutAnalyzeRequest.SwimLapPayload]? = record.isSwimming && !record.laps.isEmpty
            ? record.laps.prefix(120).map { lap in
                SingleWorkoutAnalyzeRequest.SwimLapPayload(
                    lapIndex: lap.lapIndex,
                    stroke: lap.strokeStyle.rawValue,
                    distanceMeters: round1(lap.distanceMeters),
                    durationSeconds: round1(lap.durationSeconds),
                    strokeCount: round1(lap.strokeCount),
                    pacePer100m: lap.paceSecondsPer100m.map { SwimFormatting.formatPacePer100m(secondsPer100m: $0) },
                    strokeRateSPM: lap.strokeRateSPM.map(round1),
                    swolf: lap.swolf.map(round1)
                )
            }
            : nil

        let strokePayloads: [SingleWorkoutAnalyzeRequest.StrokeBreakdownPayload]? = record.isSwimming && !record.strokeBreakdowns.isEmpty
            ? record.strokeBreakdowns.map { item in
                SingleWorkoutAnalyzeRequest.StrokeBreakdownPayload(
                    stroke: item.stroke.rawValue,
                    lapCount: item.lapCount,
                    distanceMeters: round1(item.distanceMeters),
                    avgPacePer100m: item.averagePaceSecondsPer100m.map { SwimFormatting.formatPacePer100m(secondsPer100m: $0) },
                    avgStrokeRateSPM: item.averageStrokeRateSPM.map(round1),
                    avgSwolf: item.averageSwolf.map(round1)
                )
            }
            : nil

        let hrZones: [SingleWorkoutAnalyzeRequest.HeartRateZonePayload]? = !record.heartRateZones.isEmpty
            ? record.heartRateZones.map { z in
                SingleWorkoutAnalyzeRequest.HeartRateZonePayload(
                    zoneNumber: z.zoneNumber,
                    title: z.title,
                    bpmRangeLabel: z.bpmRangeLabel,
                    minutes: round1(z.minutes)
                )
            }
            : nil

        let segmentPayloads: [SingleWorkoutAnalyzeRequest.SegmentPayload]? = !record.segments.isEmpty
            ? record.segments.prefix(80).map { seg in
                SingleWorkoutAnalyzeRequest.SegmentPayload(
                    index: seg.index,
                    durationSeconds: round1(seg.durationSeconds),
                    averageHeartRateBPM: seg.averageHeartRateBPM.map(round1)
                )
            }
            : nil

        let workoutPayload = SingleWorkoutAnalyzeRequest.WorkoutMetricsPayload(
            date: iso.string(from: record.startDate),
            category: record.category.rawValue,
            durationSeconds: round1(record.durationSeconds),
            activeEnergyKcal: record.activeEnergyKcal.map(round1),
            avgHeartRateBPM: record.averageHeartRateBPM.map(round1),
            maxHeartRateBPM: record.maxHeartRateBPM.map(round1),
            totalDistanceMeters: record.isSwimming ? round1(record.totalDistanceMeters) : nil,
            poolLengthMeters: record.isSwimming ? round1(record.poolLengthMeters) : nil,
            lapCount: record.isSwimming ? record.lapCount : nil,
            totalStrokes: record.isSwimming ? round1(record.totalStrokes) : nil,
            avgPacePer100m: record.averagePaceSecondsPer100m.map { SwimFormatting.formatPacePer100m(secondsPer100m: $0) },
            avgStrokeRateSPM: record.averageStrokeRateSPM.map(round1),
            firstHalfStrokeRateSPM: firstHalfSPM,
            secondHalfStrokeRateSPM: secondHalfSPM,
            avgSwolf: record.averageSwolf.map(round1),
            strokeBreakdowns: strokePayloads,
            laps: lapPayloads,
            kcalPerMinute: record.kcalPerMinute.map(round1),
            heartRateZones: hrZones,
            segments: segmentPayloads,
            completionRatio: matchedPlan.flatMap { record.completionRatio(against: $0) }.map { round2($0) }
        )

        let planContext = matchedPlan.map(makePlanContext)

        let nextContext: SingleWorkoutAnalyzeRequest.NextUpcomingSessionContext? = nextUpcomingSession.map { target in
            SingleWorkoutAnalyzeRequest.NextUpcomingSessionContext(
                scheduledDate: iso.string(from: target.session.scheduledDate),
                planName: target.plan.name,
                category: target.plan.category.rawValue,
                focus: target.plan.focus.rawValue,
                poolLengthMeters: target.plan.isSwimming ? target.plan.poolLength.rawValue : nil,
                totalDistanceMeters: target.plan.isSwimming ? target.plan.totalDistanceMeters : nil,
                totalWorkSets: target.plan.isFitness ? target.plan.totalWorkSets : nil,
                estimatedMinutes: target.plan.estimatedMinutes,
                structureSummary: summarizePlanStructure(target.plan)
            )
        }

        let feedbackContext: SingleWorkoutAnalyzeRequest.SubjectiveFeedbackContext? = feedback.map { fb in
            SingleWorkoutAnalyzeRequest.SubjectiveFeedbackContext(
                rpe: fb.rpe,
                rpeLabel: WorkoutSubjectiveFeedback.rpeShortLabel(for: fb.rpe),
                tags: fb.tags,
                note: fb.note
            )
        }

        let trimmedQuestion = userQuestion?.trimmingCharacters(in: .whitespacesAndNewlines)

        return SingleWorkoutAnalyzeRequest(
            workout: workoutPayload,
            matchedPlan: planContext,
            nextUpcomingSession: nextContext,
            subjectiveFeedback: feedbackContext,
            bodyReadiness: makeReadinessContext(bodyReadiness),
            athleteProfile: makeProfileContext(profile),
            userQuestion: (trimmedQuestion?.isEmpty == false) ? trimmedQuestion : nil
        )
    }

    // MARK: - 2. 发起无状态单次训练分析 + 动态次日方案

    func analyzeWorkout(
        record: SwimRecord,
        matchedPlan: SwimPlan?,
        nextUpcomingSession: (session: ScheduledSession, plan: SwimPlan)? = nil,
        feedback: WorkoutSubjectiveFeedback?,
        bodyReadiness: BodyReadinessSnapshot?,
        profile: AthleteProfile,
        userQuestion: String?
    ) async throws -> WorkoutAnalysisReport {
        analyzingRecordIds.insert(record.id)
        lastErrorByRecord.removeValue(forKey: record.id)
        defer { analyzingRecordIds.remove(record.id) }

        let payload = buildSingleWorkoutRequest(
            record: record,
            matchedPlan: matchedPlan,
            nextUpcomingSession: nextUpcomingSession,
            feedback: feedback,
            bodyReadiness: bodyReadiness,
            profile: profile,
            userQuestion: userQuestion
        )

        do {
            let data = try await postJSON(path: Self.analyzeEndpointPath, body: payload)
            var report = try Self.decodeAnalysisReport(from: data)
            report.askedQuestion = payload.userQuestion
            report.rpeAtAnalysis = feedback?.rpe
            return report
        } catch let error as AICoachError {
            lastErrorByRecord[record.id] = error.localizedDescription
            throw error
        } catch {
            let wrapped = AICoachError.networkFailure(error.localizedDescription)
            lastErrorByRecord[record.id] = wrapped.localizedDescription
            throw wrapped
        }
    }

    // MARK: - 3. 初始化引导：现状 + 目标 + 本地健康快照 -> 无状态生成初始专属课表

    func buildOnboardingRequest(
        profile: AthleteProfile,
        records: [SwimRecord],
        bodyReadiness: BodyReadinessSnapshot?
    ) -> OnboardingPlanRequest {
        let realRecords = records.filter { !$0.isSampleData }
        let swims = realRecords.filter(\.isSwimming)
        let fitness = realRecords.filter(\.isFitness)

        let avgDist: Double? = swims.isEmpty ? nil : round1(swims.reduce(0) { $0 + $1.totalDistanceMeters } / Double(swims.count))
        let swolfs = swims.compactMap(\.averageSwolf)
        let avgSwolf: Double? = swolfs.isEmpty ? nil : round1(swolfs.reduce(0, +) / Double(swolfs.count))
        let paces = swims.compactMap(\.averagePaceSecondsPer100m)
        let avgPace: String? = paces.isEmpty ? nil : SwimFormatting.formatPacePer100m(secondsPer100m: paces.reduce(0, +) / Double(paces.count))

        let summary = OnboardingPlanRequest.HealthSummary(
            recentWorkoutCount: realRecords.count,
            recentSwimCount: swims.count,
            recentFitnessCount: fitness.count,
            avgSwimDistanceMeters: avgDist,
            avgSwimSwolf: avgSwolf,
            avgSwimPacePer100m: avgPace,
            bodyReadiness: makeReadinessContext(bodyReadiness)
        )

        return OnboardingPlanRequest(
            athleteProfile: makeProfileContext(profile),
            healthSummary: summary
        )
    }

    func generateOnboardingPlan(
        profile: AthleteProfile,
        records: [SwimRecord],
        bodyReadiness: BodyReadinessSnapshot?
    ) async throws -> OnboardingPlanResponse {
        isGeneratingOnboardingPlan = true
        defer { isGeneratingOnboardingPlan = false }

        let payload = buildOnboardingRequest(
            profile: profile,
            records: records,
            bodyReadiness: bodyReadiness
        )
        let data = try await postJSON(path: Self.onboardingEndpointPath, body: payload, timeoutInterval: 25)
        return try Self.decodeOnboardingResponse(from: data)
    }

    static func decodeAnalysisReport(from data: Data) throws -> WorkoutAnalysisReport {
        do {
            return try JSONDecoder().decode(WorkoutAnalysisReport.self, from: data)
        } catch {
            throw AICoachError.invalidResponse(error.localizedDescription)
        }
    }

    static func decodeOnboardingResponse(from data: Data) throws -> OnboardingPlanResponse {
        do {
            return try JSONDecoder().decode(OnboardingPlanResponse.self, from: data)
        } catch {
            throw AICoachError.invalidResponse(error.localizedDescription)
        }
    }

    // MARK: - 内部请求与上下文构造

    private func postJSON<T: Encodable>(
        path: String,
        body: T,
        timeoutInterval: TimeInterval? = nil
    ) async throws -> Data {
        let baseURL = activeGatewayBaseURL
        guard Self.isConfiguredGatewayURL(baseURL) else {
            throw AICoachError.gatewayNotConfigured
        }
        guard let endpointURL = URL(string: baseURL + path) else {
            throw AICoachError.invalidEndpointURL
        }

        let bodyData = try JSONEncoder().encode(body)
        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        if let timeoutInterval {
            request.timeoutInterval = timeoutInterval
        }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.appClientHeaderValue, forHTTPHeaderField: "X-SwimFlow-App")
        request.httpBody = bodyData

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch let urlError as URLError where urlError.code == .networkConnectionLost || urlError.code == .timedOut {
            // HTTP/2 长连接复用在移动端/弱网切换时偶发 -1005 断连，自动新建连接重试一次
            try? await Task.sleep(nanoseconds: 250_000_000)
            (data, response) = try await session.data(for: request)
        }

        guard let http = response as? HTTPURLResponse else {
            throw AICoachError.networkFailure("未收到有效 HTTP 响应")
        }

        if http.statusCode == 429 {
            throw AICoachError.rateLimited(Self.extractErrorMessage(from: data))
        }

        guard (200...299).contains(http.statusCode) else {
            throw AICoachError.httpError(
                statusCode: http.statusCode,
                message: Self.extractErrorMessage(from: data)
            )
        }

        return data
    }

    private func makePlanContext(_ plan: SwimPlan) -> SingleWorkoutAnalyzeRequest.MatchedPlanContext {
        SingleWorkoutAnalyzeRequest.MatchedPlanContext(
            name: plan.name,
            category: plan.category.rawValue,
            focus: plan.focus.rawValue,
            summary: plan.summary,
            poolLengthMeters: plan.isSwimming ? plan.poolLength.rawValue : nil,
            totalDistanceMeters: plan.isSwimming ? plan.totalDistanceMeters : nil,
            totalWorkSets: plan.isFitness ? plan.totalWorkSets : nil,
            estimatedMinutes: plan.estimatedMinutes,
            structureSummary: summarizePlanStructure(plan)
        )
    }

    private func summarizePlanStructure(_ plan: SwimPlan) -> String {
        plan.blocks.map { block in
            let stepNames = block.steps.map { $0.watchDisplayName(for: plan.category) }.joined(separator: " + ")
            return "\(block.title)(\(block.iterations)组: \(stepNames))"
        }.joined(separator: "; ")
    }

    private func makeReadinessContext(_ br: BodyReadinessSnapshot?) -> SingleWorkoutAnalyzeRequest.BodyReadinessContext? {
        guard let br, br.hasAnyMetric else { return nil }
        return SingleWorkoutAnalyzeRequest.BodyReadinessContext(
            restingHeartRateBPM: br.restingHeartRateBPM.map(round1),
            restingHeartRate7DayAvgBPM: br.restingHeartRate7DayAvgBPM.map(round1),
            hrvSDNNMs: br.hrvSDNNMs.map(round1),
            hrv7DayAvgMs: br.hrv7DayAvgMs.map(round1),
            lastNightSleepHours: br.lastNightSleepHours.map(round2),
            sleep7DayAvgHours: br.sleep7DayAvgHours.map(round2),
            bodyMassKg: br.bodyMassKg.map(round1),
            vo2Max: br.vo2Max.map(round1),
            summaryLabel: br.readinessSummaryLabel
        )
    }

    private func makeProfileContext(_ profile: AthleteProfile) -> SingleWorkoutAnalyzeRequest.AthleteProfileContext {
        SingleWorkoutAnalyzeRequest.AthleteProfileContext(
            primaryGoals: profile.primaryGoals,
            currentStatusSummary: profile.currentStatusSummary,
            selectedSports: profile.selectedSports.map(\.rawValue),
            swimLevel: profile.swimLevel.rawValue,
            fitnessLevel: profile.fitnessLevel.rawValue,
            weeklyAvailableDays: profile.combinedAvailableDays.map(\.apiToken),
            swimWeekdays: profile.includesSwimming ? profile.swimWeekdays.map(\.apiToken) : [],
            swimPreferredTime: profile.formattedSwimTime,
            fitnessWeekdays: profile.includesFitness ? profile.fitnessWeekdays.map(\.apiToken) : [],
            fitnessPreferredTime: profile.formattedFitnessTime,
            sameDayDoubleSessionDays: profile.sameDayDoubleSessionDays.map(\.apiToken),
            preferredTime: profile.formattedSwimTime,
            preferredPoolLengthMeters: profile.preferredPoolLength.rawValue,
            availablePoolLengthsMeters: profile.selectedPoolLengths.map(\.rawValue),
            fitnessEquipment: profile.fitnessEquipment,
            injuryOrLimitations: profile.injuryOrLimitations
        )
    }

    private static func extractErrorMessage(from data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let err = json["error"] as? String {
            return err
        }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func round1(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }

    private func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}
