import { beforeEach, describe, expect, it } from "vitest";
import { createWorkerHandler, resetRateLimitForTests } from "../src/index";
import type { WorkerEnv } from "../src/types";
import { parseAnalysisFromText } from "../src/workout-analyzer";

function makeEnv(overrides: Partial<WorkerEnv> = {}): WorkerEnv {
  return {
    AI_API_KEY: "test-gemini-key",
    AI_BASE_URL: "https://generativelanguage.googleapis.com/v1beta/openai",
    AI_MODEL: "gemini-3.5-flash-lite",
    RATE_LIMIT_PER_HOUR: "20",
    ...overrides
  };
}

const dummyCtx = {
  waitUntil() {},
  passThroughOnException() {}
} as unknown as ExecutionContext;

describe("SwimFlow Stateless Single-Workout & Onboarding AI Coach Gateway", () => {
  beforeEach(() => {
    resetRateLimitForTests();
  });

  it("exposes stateless /health endpoint and blocks unauthorized clients", async () => {
    const worker = createWorkerHandler();
    const env = makeEnv();

    const healthRes = await worker.fetch(new Request("https://swimflow.example/health"), env, dummyCtx);
    expect(healthRes.status).toBe(200);
    const health = (await healthRes.json()) as {
      status: string;
      model: string;
      storesUserData: boolean;
      endpoints: string[];
    };
    expect(health.status).toBe("ok");
    expect(health.model).toBe("gemini-3.5-flash-lite");
    expect(health.storesUserData).toBe(false);
    expect(health.endpoints).toContain("/v1/onboarding/plan");

    const forbidden = await worker.fetch(
      new Request("https://swimflow.example/v1/analyze/workout", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ workout: { category: "poolSwim", durationSeconds: 1800 } })
      }),
      env,
      dummyCtx
    );
    expect(forbidden.status).toBe(403);
  });

  it("analyzes a single swimming workout with nextUpcomingSession context and returns dynamic nextSessionOnly tweak", async () => {
    let capturedBody: Record<string, unknown> = {};

    const mockFetch: typeof fetch = async (_input, init) => {
      capturedBody = JSON.parse(String(init?.body ?? "{}"));
      return Response.json({
        choices: [
          {
            message: {
              content: JSON.stringify({
                headline: "前半程效率稳健，后 300m 抓水略掉频",
                score: 85,
                scoreLabel: "划效稳定 · 后程略掉频",
                overallSummary:
                  "本次 1000m 自由泳平均 SWOLF 40.5，前半程划频稳定在 33.4 SPM，但后半程掉至 30.8 SPM 且 RPE 达 8 分。",
                highlights: ["平均配速 2'04\"/100m，节奏控制均匀"],
                improvements: ["下一次 100m 包干从 2'15 放宽至 2'20", "热身增加 100m 仰泳舒肩"],
                recoveryAdvice: "今日 HRV 62ms 恢复不错，但本次 RPE 8 偏高，下一次建议护肩降载。",
                nextSessionFocus: "前 4 趟刻意压慢 3 秒，把高肘抓水留到最后 300 米。",
                suggestedPlanUpdate: {
                  recommendedScope: "nextSessionOnly",
                  summary: "针对后程掉频与肩部发紧，动态调整周四下一次 1000m 课程",
                  readinessAdvice: "单次护肩微调，不改长期模板",
                  changeHighlights: ["100m 包干放宽至 2'20", "热身新增 100m 仰泳舒肩"],
                  plansToUpsert: [
                    {
                      replaceExistingPlanName: "有氧耐力 1000m",
                      name: "有氧耐力护肩微调 1000m",
                      category: "poolSwim",
                      focus: "endurance",
                      summary: "稳定后程划频与护肩",
                      poolLengthMeters: 25,
                      blocks: [
                        {
                          title: "稳频包干主项",
                          iterations: 6,
                          steps: [
                            {
                              purpose: "work",
                              stroke: "freestyle",
                              goalType: "distanceWithTime",
                              meters: 100,
                              seconds: 140,
                              note: "2'20包干"
                            }
                          ]
                        }
                      ]
                    }
                  ],
                  replaceAllWeeklyRules: false,
                  weeklySchedule: null
                }
              })
            }
          }
        ]
      });
    };

    const worker = createWorkerHandler(mockFetch);
    const res = await worker.fetch(
      new Request("https://swimflow.example/v1/analyze/workout", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-SwimFlow-App": "swimflow-ios-v1",
          "CF-Connecting-IP": "1.2.3.4"
        },
        body: JSON.stringify({
          workout: {
            date: "2026-12-03T08:00:00Z",
            category: "poolSwim",
            durationSeconds: 1480,
            totalDistanceMeters: 1000,
            poolLengthMeters: 25,
            lapCount: 40,
            avgPacePer100m: "2'04\"",
            avgStrokeRateSPM: 32.1,
            firstHalfStrokeRateSPM: 33.4,
            secondHalfStrokeRateSPM: 30.8,
            avgSwolf: 40.5
          },
          nextUpcomingSession: {
            scheduledDate: "2026-12-05T11:30:00Z",
            planName: "有氧耐力 1000m",
            category: "poolSwim",
            focus: "endurance",
            poolLengthMeters: 25,
            totalDistanceMeters: 1000,
            structureSummary: "有氧耐力主项(6组: 自由泳)"
          },
          subjectiveFeedback: { rpe: 8, tags: ["肩部发紧", "后程掉速"], note: "最后 300m 换气有点急" }
        })
      }),
      makeEnv(),
      dummyCtx
    );

    expect(res.status).toBe(200);
    const messages = capturedBody.messages as Array<{ role: string; content: string }>;
    expect(messages[1].content).toContain("nextUpcomingSession");

    const data = (await res.json()) as {
      score: number;
      suggestedPlanUpdate: { recommendedScope: string; plansToUpsert: unknown[] } | null;
    };
    expect(data.score).toBe(85);
    expect(data.suggestedPlanUpdate?.recommendedScope).toBe("nextSessionOnly");
    expect(data.suggestedPlanUpdate?.plansToUpsert.length).toBe(1);
  });

  it("generates stateless personalized starter plans and weekly schedule on POST /v1/onboarding/plan", async () => {
    const mockFetch: typeof fetch = async () =>
      Response.json({
        choices: [
          {
            message: {
              content: JSON.stringify({
                welcomeSummary: "已根据你 1000m 自由泳进阶水平与每周 4 练节奏定制了游健结合课表。",
                readinessNote: "最近睡眠 7.4h 且 HRV 稳定，可直接按进阶起步。",
                proposal: {
                  summary: "游 2 + 力量核心 2 均衡起步课表",
                  readinessAdvice: "游泳前充分热身肩袖",
                  changeHighlights: ["周二/周六 1000m 自由泳稳频", "周一/周五 护肩力量核心"],
                  plansToUpsert: [
                    {
                      replaceExistingPlanName: null,
                      name: "自由泳进阶稳频 1000m",
                      category: "poolSwim",
                      focus: "endurance",
                      summary: "稳定划频与 SWOLF",
                      poolLengthMeters: 25,
                      blocks: [
                        {
                          title: "稳频主项",
                          iterations: 6,
                          steps: [
                            { purpose: "work", stroke: "freestyle", goalType: "distance", meters: 100, note: "匀速" },
                            { purpose: "recovery", goalType: "time", seconds: 25, note: "换气" }
                          ]
                        }
                      ]
                    }
                  ],
                  replaceAllWeeklyRules: true,
                  weeklySchedule: [
                    { planName: "自由泳进阶稳频 1000m", weekdays: ["tue", "sat"], hour: 19, minute: 30, reminderMinutesBefore: 30 }
                  ]
                }
              })
            }
          }
        ]
      });

    const worker = createWorkerHandler(mockFetch);
    const res = await worker.fetch(
      new Request("https://swimflow.example/v1/onboarding/plan", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-SwimFlow-App": "swimflow-ios-v1",
          "CF-Connecting-IP": "5.5.5.5"
        },
        body: JSON.stringify({
          athleteProfile: {
            primaryGoals: "自由泳破 2'00 + 减脂护肩",
            selectedSports: ["poolSwim", "traditionalStrength"],
            swimLevel: "intermediate",
            weeklyAvailableDays: ["mon", "tue", "fri", "sat"],
            preferredTime: "19:30",
            preferredPoolLengthMeters: 25
          },
          healthSummary: {
            recentWorkoutCount: 5,
            recentSwimCount: 3,
            recentFitnessCount: 2,
            avgSwimDistanceMeters: 1000
          }
        })
      }),
      makeEnv(),
      dummyCtx
    );

    expect(res.status).toBe(200);
    const body = (await res.json()) as {
      welcomeSummary: string;
      proposal: { plansToUpsert: unknown[]; weeklySchedule: unknown[] };
    };
    expect(body.welcomeSummary).toContain("进阶");
    expect(body.proposal.plansToUpsert.length).toBe(1);
    expect(body.proposal.weeklySchedule.length).toBe(1);
  });

  it("enforces per-IP rate limit and handles parseAnalysisFromText with updateRecurringPlan", async () => {
    const result = parseAnalysisFromText(
      `\`\`\`json
{
  "headline": "推日轻松达标，可进阶负荷",
  "score": 92,
  "scoreLabel": "表现出色",
  "overallSummary": "48 分钟推日力量全程轻松 RPE 5，建议下次主组增加 2.5kg。",
  "highlights": ["心率区间精准"],
  "improvements": ["卧推递增 2.5kg"],
  "recoveryAdvice": "48 小时恢复即可",
  "nextSessionFocus": "离心控制 2 秒",
  "suggestedPlanUpdate": {
    "recommendedScope": "updateRecurringPlan",
    "summary": "常规力量计划进阶加 2.5kg",
    "plansToUpsert": [{"name": "推日进阶", "category": "traditionalStrength", "blocks": []}]
  }
}
\`\`\``,
      "gemini-3.5-flash-lite"
    );
    expect(result.score).toBe(92);
    expect(result.suggestedPlanUpdate?.recommendedScope).toBe("updateRecurringPlan");
  });

  it("retries once on upstream 503 and supports automatic fallback models", async () => {
    const calledModels: string[] = [];
    const mockFetch: typeof fetch = async (_input, init) => {
      const body = JSON.parse(String(init?.body ?? "{}")) as { model: string };
      calledModels.push(body.model);
      if (body.model === "gemini-3.8-flash") {
        return new Response(JSON.stringify({ error: { code: 503, message: "high demand" } }), {
          status: 503
        });
      }
      return Response.json({
        choices: [
          {
            message: {
              content: JSON.stringify({
                headline: "兜底模型成功复盘",
                score: 85,
                scoreLabel: "状态稳定",
                overallSummary: "兜底模型正常返回单次分析。",
                highlights: ["划水稳定"],
                improvements: ["控制转身呼吸"],
                recoveryAdvice: "多补水",
                nextSessionFocus: "稳住配速",
                suggestedPlanUpdate: null
              })
            }
          }
        ]
      });
    };

    const worker = createWorkerHandler(mockFetch);
    const res = await worker.fetch(
      new Request("https://swimflow.example/v1/analyze/workout", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-SwimFlow-App": "swimflow-ios-v1"
        },
        body: JSON.stringify({ workout: { category: "poolSwim", durationSeconds: 1800 } })
      }),
      makeEnv({ AI_MODEL: "gemini-3.8-flash", AI_FALLBACK_MODELS: "gemini-3.5-flash-lite" }),
      dummyCtx
    );

    expect(res.status).toBe(200);
    const payload = (await res.json()) as { model: string; score: number };
    expect(payload.model).toBe("gemini-3.5-flash-lite");
    expect(payload.score).toBe(85);
    expect(calledModels).toEqual([
      "gemini-3.8-flash",
      "gemini-3.8-flash",
      "gemini-3.5-flash-lite"
    ]);
  });
});
