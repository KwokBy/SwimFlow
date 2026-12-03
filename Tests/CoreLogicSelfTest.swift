import Foundation
import WorkoutKit

@main
struct CoreLogicSelfTest {
    static func main() async {
        var passed = 0

        func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ label: String) {
            if actual != expected {
                fputs("❌ FAIL [\(label)]: expected \(expected), got \(actual)\n", stderr)
                exit(1)
            }
            passed += 1
        }

        func assertTrue(_ condition: Bool, _ label: String) {
            if !condition {
                fputs("❌ FAIL [\(label)]\n", stderr)
                exit(1)
            }
            passed += 1
        }

        // 1. 验证全部 11 套内置模板均能合法序列化为 Apple Watch WorkoutKit WorkoutPlan
        assertEqual(SwimTemplates.all.count, 11, "Total templates == 11")
        for template in SwimTemplates.all {
            let bytes = try! WorkoutKitService.makeWorkoutPlan(from: template).dataRepresentation
            assertTrue(bytes.count > 80, "WorkoutKit serialization for \(template.name)")
        }

        let tempFile = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("swimflow_dynamic_loop_test_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempFile) }

        await MainActor.run {
            let store = PlanStore(storageURL: tempFile)
            let coach = AICoachService()

            // 2. 验证初始化引导：现状+目标 -> 本地智能兜底生成初始计划与周排期
            assertEqual(store.hasCompletedOnboarding, false, "Initial hasCompletedOnboarding == false")
            let onboardingProfile = AthleteProfile(
                primaryGoals: "自由泳稳在 2'05/100m + 护肩力量",
                selectedGoalTags: ["提升自由泳配速与划效", "强背护肩防伤"],
                currentStatusSummary: "目前每次游 1000m，工作日中午健身晚上游泳",
                selectedSports: [.poolSwim, .traditionalStrength, .core],
                swimLevel: .intermediate,
                fitnessLevel: .intermediate,
                swimWeekdays: [.tuesday, .thursday, .saturday],
                swimPreferredHour: 19,
                swimPreferredMinute: 30,
                fitnessWeekdays: [.monday, .tuesday, .thursday, .friday],
                fitnessPreferredHour: 12,
                fitnessPreferredMinute: 15,
                selectedPoolLengths: [.short25m, .olympic50m],
                preferredPoolLength: .short25m,
                injuryOrLimitations: "右肩易紧"
            )
            assertEqual(onboardingProfile.sameDayDoubleSessionDays, [.tuesday, .thursday], "Detected Tue & Thu as same-day double sessions")
            let onboardingReq = coach.buildOnboardingRequest(
                profile: onboardingProfile,
                records: SampleSwimData.records,
                bodyReadiness: SampleSwimData.bodyReadiness
            )
            assertEqual(onboardingReq.athleteProfile.swimLevel, "intermediate", "Onboarding req swimLevel")
            assertEqual(onboardingReq.athleteProfile.sameDayDoubleSessionDays, ["tue", "thu"], "Onboarding req forwards sameDayDoubleSessionDays")
            assertEqual(onboardingReq.athleteProfile.fitnessPreferredTime, "12:15", "Fitness slot 12:15")
            assertEqual(onboardingReq.athleteProfile.swimPreferredTime, "19:30", "Swim slot 19:30")

            store.completeOnboarding(profile: onboardingProfile, proposal: nil, sourceLabel: "SelfTest-Onboarding")
            assertEqual(store.hasCompletedOnboarding, true, "Completed onboarding persisted")
            assertEqual(store.plans.count, 3, "Onboarding generated 3 plans (swim + strength + core)")
            assertEqual(store.weeklyRules.count, 2, "Onboarding generated independent fitness 12:15 + swim 19:30 rules")
            assertTrue(store.categories(for: .tuesday).contains(.poolSwim) && store.categories(for: .tuesday).contains(.traditionalStrength), "Tuesday has BOTH fitness and swim")
            let cal = Calendar.current
            let sameDayDoubleSessions = Dictionary(grouping: store.upcomingSessions) { cal.startOfDay(for: $0.scheduledDate) }
                .values.filter { $0.count >= 2 }
            assertTrue(!sameDayDoubleSessions.isEmpty, "Generated same-day double session entries (12:15 + 19:30)")

            // 验证多选模板批量添加
            let batchAdded = store.duplicateTemplates([SwimTemplates.hiitFullBody20Min, SwimTemplates.medleyRhythm1600])
            assertEqual(batchAdded.count, 2, "Batch added 2 templates")

            // 3. 验证单次复盘带入 nextUpcomingSession，并测试「仅动态调整下一次训练」机制
            let swimSample = SampleSwimData.records.first(where: \.isSwimming)!
            let nextSwimSession = store.nextUpcomingSession(matchingCategory: .poolSwim)!
            let originalSwimPlan = store.plan(for: nextSwimSession.planId)!
            let originalPlanCount = store.plans.count

            let fb = WorkoutSubjectiveFeedback(rpe: 8, tags: ["肩部发紧", "后程掉速"], note: "后 300m 换气有点急")
            store.saveFeedback(fb, for: swimSample.id)

            let req = coach.buildSingleWorkoutRequest(
                record: swimSample,
                matchedPlan: originalSwimPlan,
                nextUpcomingSession: (nextSwimSession, originalSwimPlan),
                feedback: fb,
                bodyReadiness: SampleSwimData.bodyReadiness,
                profile: store.athleteProfile,
                userQuestion: "最后 300m 为什么划不动了？"
            )
            assertEqual(req.nextUpcomingSession?.planName, originalSwimPlan.name, "Single workout req carries nextUpcomingSession")

            let gatewayJSON = """
            {
              "model": "gemini-4-neon",
              "analyzedAt": "2026-12-03T03:50:00Z",
              "headline": "前半程稳健，后 300m 抓水略掉频",
              "score": 84,
              "scoreLabel": "划效稳定 · 后程略掉频",
              "overallSummary": "本次 1000m 自由泳平均 SWOLF 40.5，后半程划频下降且伴随右肩发紧。",
              "highlights": ["前 20 趟 SWOLF 稳定"],
              "improvements": ["下一次 100m 包干放宽至 2'20", "热身增加 100m 仰泳舒肩"],
              "recoveryAdvice": "下次课先单次护肩降载。",
              "nextSessionFocus": "前 4 趟压慢 3 秒，把高肘抓水留到最后 300m。",
              "suggestedPlanUpdate": {
                "recommendedScope": "nextSessionOnly",
                "summary": "仅动态调整下一次游泳课：加入 100m 仰泳舒肩并放宽包干 5 秒",
                "readinessAdvice": "护肩优先",
                "changeHighlights": ["100m 包干 2'20", "热身 100m 仰泳舒肩"],
                "plansToUpsert": [
                  {
                    "replaceExistingPlanName": "\(originalSwimPlan.name)",
                    "name": "动态护肩微调 1000m",
                    "category": "poolSwim",
                    "focus": "technique",
                    "summary": "单次护肩稳频微调",
                    "poolLengthMeters": 25,
                    "warmup": { "purpose": "work", "stroke": "backstroke", "goalType": "distance", "meters": 100, "note": "仰泳舒肩" },
                    "blocks": [
                      {
                        "title": "稳频包干主项（6×100m）",
                        "iterations": 6,
                        "steps": [
                          { "purpose": "work", "stroke": "freestyle", "goalType": "distanceWithTime", "meters": 100, "seconds": 140, "note": "2'20包干" }
                        ]
                      }
                    ],
                    "cooldown": { "purpose": "work", "stroke": "breaststroke", "goalType": "distance", "meters": 100, "note": "慢游冷身" }
                  }
                ],
                "replaceAllWeeklyRules": false,
                "weeklySchedule": null
              }
            }
            """

            let report = try! AICoachService.decodeAnalysisReport(from: gatewayJSON.data(using: .utf8)!)
            assertEqual(report.suggestedPlanUpdate?.resolvedRecommendedScope, .nextSessionOnly, "Decoded recommendedScope == nextSessionOnly")
            store.saveAnalysis(report, for: swimSample.id)

            // 应用「仅动态调整下一次」：仅覆盖该次日程，不污染常规模板列表，且重排周规则后依然保留！
            _ = store.applyDynamicNextSessionAdaptation(
                report.suggestedPlanUpdate!,
                targetSessionId: nextSwimSession.id,
                scope: .nextSessionOnly,
                sourceLabel: "SelfTest-Dynamic"
            )
            assertEqual(store.plans.count, originalPlanCount, "nextSessionOnly keeps regular plans list clean")
            let adaptedSession = store.sessions.first(where: { $0.id == nextSwimSession.id })!
            assertEqual(adaptedSession.isDynamicallyAdapted, true, "Target session marked isDynamicallyAdapted")
            let adaptedPlan = store.plan(for: adaptedSession.planId)!
            assertEqual(adaptedPlan.name, "动态护肩微调 1000m", "Target session points to dynamically adapted plan")

            // 关键回归验证：调用 regenerateRuleSessions() 后，动态微调的下一次计划绝对不被规则覆盖！
            store.regenerateRuleSessions()
            let afterRegen = store.sessions.first(where: { $0.id == nextSwimSession.id })!
            assertEqual(afterRegen.isDynamicallyAdapted, true, "Dynamic adaptation survives regenerateRuleSessions()")
            assertEqual(store.plan(for: afterRegen.planId)?.name, "动态护肩微调 1000m", "Adapted plan intact after regenerateRuleSessions()")

            // 验证动态微调后的计划可直接编码为 Apple Watch WorkoutKit
            let wkBytes = try! WorkoutKitService.makeWorkoutPlan(from: adaptedPlan).dataRepresentation
            assertTrue(wkBytes.count > 100, "Dynamically adapted plan encodes cleanly to Apple Watch WorkoutKit")

            // 验证磁盘持久化重读无损
            let reloaded = PlanStore(storageURL: tempFile)
            assertEqual(reloaded.hasCompletedOnboarding, true, "Reloaded hasCompletedOnboarding == true")
            let reloadedSession = reloaded.sessions.first(where: { $0.id == nextSwimSession.id })!
            assertEqual(reloadedSession.isDynamicallyAdapted, true, "Reloaded session keeps isDynamicallyAdapted")
            assertEqual(reloaded.plan(for: reloadedSession.planId)?.name, "动态护肩微调 1000m", "Reloaded override plan resolved")
        }

        print("✅ SwimFlow Onboarding + Dynamic Next-Session SelfTest passed all \(passed) assertions!")
    }
}
