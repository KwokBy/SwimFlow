import {
  FITNESS_WORKOUT_COACH_PROMPT,
  ONBOARDING_PROGRAM_ARCHITECT_PROMPT,
  SWIM_WORKOUT_COACH_PROMPT
} from "./prompts";
import type {
  AICoachProposal,
  AdaptationScope,
  OnboardingPlanRequest,
  OnboardingPlanResult,
  WorkoutAnalysisResult,
  WorkoutAnalyzeRequest,
  WorkerEnv
} from "./types";

const MAX_LAPS = 200;
const MAX_SEGMENTS = 100;
const MAX_QUESTION_LEN = 500;
const VALID_CATEGORIES = new Set([
  "poolSwim",
  "traditionalStrength",
  "functionalStrength",
  "hiit",
  "core"
]);

export function validateWorkoutAnalyzeRequest(raw: unknown): WorkoutAnalyzeRequest {
  if (!raw || typeof raw !== "object") {
    throw new Error("请求体必须是有效的 JSON 对象");
  }
  const obj = raw as Record<string, unknown>;
  if (!obj.workout || typeof obj.workout !== "object") {
    throw new Error("缺少单次训练数据（workout）");
  }
  const workout = obj.workout as Record<string, unknown>;
  const category = typeof workout.category === "string" ? workout.category.trim() : "";
  if (!VALID_CATEGORIES.has(category)) {
    throw new Error(`不支持的运动类型：${category || "空"}`);
  }
  const durationSeconds = Number(workout.durationSeconds);
  if (!Number.isFinite(durationSeconds) || durationSeconds <= 0) {
    throw new Error("训练时长（durationSeconds）必须大于 0");
  }

  const sanitizedWorkout = {
    ...workout,
    category,
    durationSeconds,
    laps: Array.isArray(workout.laps) ? workout.laps.slice(0, MAX_LAPS) : undefined,
    segments: Array.isArray(workout.segments) ? workout.segments.slice(0, MAX_SEGMENTS) : undefined
  };

  const userQuestion =
    typeof obj.userQuestion === "string"
      ? obj.userQuestion.trim().slice(0, MAX_QUESTION_LEN)
      : undefined;

  return {
    workout: sanitizedWorkout as WorkoutAnalyzeRequest["workout"],
    matchedPlan:
      obj.matchedPlan && typeof obj.matchedPlan === "object"
        ? (obj.matchedPlan as WorkoutAnalyzeRequest["matchedPlan"])
        : null,
    nextUpcomingSession:
      obj.nextUpcomingSession && typeof obj.nextUpcomingSession === "object"
        ? (obj.nextUpcomingSession as WorkoutAnalyzeRequest["nextUpcomingSession"])
        : null,
    subjectiveFeedback:
      obj.subjectiveFeedback && typeof obj.subjectiveFeedback === "object"
        ? (obj.subjectiveFeedback as WorkoutAnalyzeRequest["subjectiveFeedback"])
        : null,
    bodyReadiness:
      obj.bodyReadiness && typeof obj.bodyReadiness === "object"
        ? (obj.bodyReadiness as WorkoutAnalyzeRequest["bodyReadiness"])
        : null,
    athleteProfile:
      obj.athleteProfile && typeof obj.athleteProfile === "object"
        ? (obj.athleteProfile as WorkoutAnalyzeRequest["athleteProfile"])
        : null,
    userQuestion: userQuestion || undefined
  };
}

export function validateOnboardingPlanRequest(raw: unknown): OnboardingPlanRequest {
  if (!raw || typeof raw !== "object") {
    throw new Error("请求体必须是有效的 JSON 对象");
  }
  const obj = raw as Record<string, unknown>;
  if (!obj.athleteProfile || typeof obj.athleteProfile !== "object") {
    throw new Error("缺少个人现状与目标（athleteProfile）");
  }
  return {
    athleteProfile: obj.athleteProfile as OnboardingPlanRequest["athleteProfile"],
    healthSummary:
      obj.healthSummary && typeof obj.healthSummary === "object"
        ? (obj.healthSummary as OnboardingPlanRequest["healthSummary"])
        : null
  };
}

export function parseAnalysisFromText(rawText: string, model: string): WorkoutAnalysisResult {
  const parsed = parseFirstJsonObject(rawText, ["overallSummary", "headline"]);
  return normalizeAnalysisResult(parsed, model);
}

export function parseOnboardingPlanFromText(rawText: string, model: string): OnboardingPlanResult {
  const parsed = parseFirstJsonObject(rawText, ["proposal", "plansToUpsert"]);
  const rawProposal = (parsed.proposal && typeof parsed.proposal === "object"
    ? parsed.proposal
    : parsed) as Record<string, unknown>;
  const proposal = normalizeSuggestedPlanUpdate(rawProposal);
  if (!proposal || proposal.plansToUpsert.length === 0) {
    throw new Error("初始化方案未包含有效训练计划（plansToUpsert）");
  }

  return {
    model,
    generatedAt: new Date().toISOString(),
    welcomeSummary:
      asNonEmptyString(parsed.welcomeSummary) ??
      proposal.summary ??
      "已结合你的现状与目标生成专属初始训练计划与周排期。",
    readinessNote:
      asNonEmptyString(parsed.readinessNote) ??
      proposal.readinessAdvice ??
      "前两周先以建立稳定运动习惯和动作质量为主，循序渐进。",
    proposal: {
      ...proposal,
      replaceAllWeeklyRules: true
    }
  };
}

function parseFirstJsonObject(rawText: string, priorityKeys: string[]): Record<string, unknown> {
  const cleaned = rawText.replace(/<think>[\s\S]*?<\/think>/gi, "").trim();
  if (!cleaned) {
    throw new Error("AI 返回内容为空");
  }

  const candidates: string[] = [];
  const fenceRegex = /```(?:json)?\s*([\s\S]*?)```/gi;
  let match: RegExpExecArray | null;
  const fenced: string[] = [];
  while ((match = fenceRegex.exec(cleaned)) !== null) {
    if (match[1]) fenced.push(match[1].trim());
  }
  candidates.push(...fenced.reverse());

  const outermost = extractOutermostJSONObject(cleaned, priorityKeys);
  if (outermost) candidates.push(outermost);
  candidates.push(cleaned);

  let lastErr = "未找到有效 JSON 对象";
  for (const candidate of candidates) {
    if (!candidate.startsWith("{")) continue;
    try {
      const parsed = JSON.parse(candidate);
      if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
        return parsed as Record<string, unknown>;
      }
    } catch (e) {
      lastErr = e instanceof Error ? e.message : String(e);
    }
  }

  throw new Error(`解析 AI 返回 JSON 失败：${lastErr}`);
}

function normalizeAnalysisResult(obj: Record<string, unknown>, model: string): WorkoutAnalysisResult {
  const headline = asNonEmptyString(obj.headline) ?? "单次训练复盘已完成";
  const overallSummary = asNonEmptyString(obj.overallSummary) ?? asNonEmptyString(obj.summary);
  if (!overallSummary) {
    throw new Error("缺少 overallSummary 字段");
  }

  const rawScore = Number(obj.score);
  const score = Number.isFinite(rawScore) ? Math.min(100, Math.max(0, Math.round(rawScore))) : 80;
  const scoreLabel = asNonEmptyString(obj.scoreLabel) ?? scoreToDefaultLabel(score);
  const highlights = asStringArray(obj.highlights, 6);
  const improvements = asStringArray(obj.improvements, 6);
  const recoveryAdvice =
    asNonEmptyString(obj.recoveryAdvice) ?? "注意补充水分与蛋白质，保证 7 小时以上睡眠后进行下一次训练。";
  const nextSessionFocus =
    asNonEmptyString(obj.nextSessionFocus) ?? "下一次训练先稳住动作质量与节奏，再循序渐进提升负荷。";

  const suggestedPlanUpdate = normalizeSuggestedPlanUpdate(obj.suggestedPlanUpdate);

  return {
    model,
    analyzedAt: new Date().toISOString(),
    headline,
    score,
    scoreLabel,
    overallSummary,
    highlights,
    improvements,
    recoveryAdvice,
    nextSessionFocus,
    suggestedPlanUpdate
  };
}

function normalizeSuggestedPlanUpdate(raw: unknown): AICoachProposal | null {
  if (!raw || typeof raw !== "object") return null;
  const obj = raw as Record<string, unknown>;
  const plans = Array.isArray(obj.plansToUpsert)
    ? obj.plansToUpsert.filter((p): p is Record<string, unknown> => Boolean(p && typeof p === "object"))
    : [];
  const schedule = Array.isArray(obj.weeklySchedule)
    ? obj.weeklySchedule.filter((r): r is Record<string, unknown> => Boolean(r && typeof r === "object"))
    : null;

  if (plans.length === 0 && (!schedule || schedule.length === 0)) {
    return null;
  }

  const rawScope = typeof obj.recommendedScope === "string" ? obj.recommendedScope.trim() : "";
  const recommendedScope: AdaptationScope =
    rawScope === "updateRecurringPlan" ? "updateRecurringPlan" : "nextSessionOnly";

  return {
    summary: asNonEmptyString(obj.summary) ?? "基于本次单次复盘动态微调的下一次训练方案",
    readinessAdvice: asNonEmptyString(obj.readinessAdvice) ?? "",
    changeHighlights: asStringArray(obj.changeHighlights, 6),
    recommendedScope,
    plansToUpsert: plans,
    weeklySchedule: schedule && schedule.length > 0 ? schedule : null,
    replaceAllWeeklyRules:
      typeof obj.replaceAllWeeklyRules === "boolean" ? obj.replaceAllWeeklyRules : false
  };
}

function asNonEmptyString(val: unknown): string | null {
  if (typeof val !== "string") return null;
  const trimmed = val.trim();
  return trimmed.length > 0 ? trimmed : null;
}

function asStringArray(val: unknown, maxCount: number): string[] {
  if (!Array.isArray(val)) return [];
  return val
    .filter((item): item is string => typeof item === "string")
    .map((s) => s.trim())
    .filter((s) => s.length > 0)
    .slice(0, maxCount);
}

function scoreToDefaultLabel(score: number): string {
  if (score >= 90) return "表现出色 · 状态在线";
  if (score >= 80) return "完成度高 · 稳步提升";
  if (score >= 70) return "节奏良好 · 有优化空间";
  return "注意负荷 · 优先恢复调整";
}

function extractOutermostJSONObject(text: string, priorityKeys: string[]): string | null {
  let inString = false;
  let escaped = false;
  let depth = 0;
  let start = -1;
  const blocks: string[] = [];

  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (ch === "\\") {
        escaped = true;
      } else if (ch === '"') {
        inString = false;
      }
      continue;
    }
    if (ch === '"') {
      inString = true;
    } else if (ch === "{") {
      if (depth === 0) start = i;
      depth += 1;
    } else if (ch === "}") {
      if (depth > 0) {
        depth -= 1;
        if (depth === 0 && start !== -1) {
          blocks.push(text.slice(start, i + 1));
          start = -1;
        }
      }
    }
  }

  return (
    blocks.reverse().find((b) => priorityKeys.some((k) => b.includes(k))) ??
    blocks[0] ??
    null
  );
}

async function callUpstreamModel(
  env: WorkerEnv,
  systemPrompt: string,
  userMessage: string,
  fetcher: typeof fetch
): Promise<{ content: string; model: string }> {
  const apiKey = env.AI_API_KEY?.trim();
  if (!apiKey) {
    throw new Error("云端 AI_API_KEY 尚未配置，请先运行 wrangler secret put AI_API_KEY");
  }

  const baseUrl = (env.AI_BASE_URL ?? "https://generativelanguage.googleapis.com/v1beta/openai")
    .trim()
    .replace(/\/+$/, "");
  const primaryModel = (env.AI_MODEL ?? "gemini-3.5-flash-lite").trim();
  const fallbackModels = (env.AI_FALLBACK_MODELS ?? "")
    .split(",")
    .map((m) => m.trim())
    .filter((m) => m.length > 0 && m !== primaryModel);
  const candidateModels = [primaryModel, ...fallbackModels];

  const endpoint = baseUrl.toLowerCase().endsWith("/chat/completions")
    ? baseUrl
    : `${baseUrl}/chat/completions`;

  let lastErrorMessage = "上游 AI 接口调用失败";

  for (let i = 0; i < candidateModels.length; i++) {
    const model = candidateModels[i];
    const requestBody: Record<string, unknown> = {
      model,
      temperature: 0.4,
      messages: [
        { role: "system", content: systemPrompt },
        { role: "user", content: userMessage }
      ]
    };

    if (baseUrl.includes("generativelanguage.googleapis.com")) {
      requestBody.response_format = { type: "json_object" };
    }

    // 主模型偶发 502/503 高峰抖动时自动重试一次
    const maxAttempts = i === 0 ? 2 : 1;
    for (let attempt = 1; attempt <= maxAttempts; attempt++) {
      const response = await fetcher(endpoint, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${apiKey}`
        },
        body: JSON.stringify(requestBody)
      });

      if (response.ok) {
        const completion = (await response.json()) as {
          choices?: Array<{ message?: { content?: string } }>;
        };
        const content = completion.choices?.[0]?.message?.content;
        if (!content) {
          throw new Error("上游 AI 返回了空内容，请稍后重试");
        }
        return { content, model };
      }

      const errBody = await response.text();
      lastErrorMessage = `上游 AI 接口返回 HTTP ${response.status}：${errBody.slice(0, 220)}`;

      if ((response.status === 502 || response.status === 503) && attempt < maxAttempts) {
        await new Promise((resolve) => setTimeout(resolve, 350));
        continue;
      }

      // 429/503/404 且仍有兜底模型时自动切换下一模型
      if (
        (response.status === 429 || response.status === 503 || response.status === 404) &&
        i + 1 < candidateModels.length
      ) {
        break;
      }

      throw new Error(lastErrorMessage);
    }
  }

  throw new Error(lastErrorMessage);
}

export async function analyzeSingleWorkout(
  env: WorkerEnv,
  payload: WorkoutAnalyzeRequest,
  fetcher: typeof fetch = fetch
): Promise<WorkoutAnalysisResult> {
  const isSwim = payload.workout.category === "poolSwim";
  const systemPrompt = isSwim ? SWIM_WORKOUT_COACH_PROMPT : FITNESS_WORKOUT_COACH_PROMPT;
  const userMessage = `以下是用户本次${isSwim ? "泳池游泳" : "力量/健身"}训练的本地实测数据以及他的下一次排期（无状态单次复盘），请按指定 JSON 结构输出深度专业分析，并务必给出针对下一次训练的动态微调方案 suggestedPlanUpdate：\n\n\`\`\`json\n${JSON.stringify(payload, null, 2)}\n\`\`\``;
  const { content, model } = await callUpstreamModel(env, systemPrompt, userMessage, fetcher);
  return parseAnalysisFromText(content, model);
}

export async function generateOnboardingPlan(
  env: WorkerEnv,
  payload: OnboardingPlanRequest,
  fetcher: typeof fetch = fetch
): Promise<OnboardingPlanResult> {
  const userMessage = `以下是用户在初始化页面填写的当前运动现状、长期训练目标、可练日期以及同步到的本地 Apple Health 摘要（无状态生成，不落盘），请按指定 JSON 结构输出专属初始训练计划与周排期：\n\n\`\`\`json\n${JSON.stringify(payload, null, 2)}\n\`\`\``;
  const { content, model } = await callUpstreamModel(
    env,
    ONBOARDING_PROGRAM_ARCHITECT_PROMPT,
    userMessage,
    fetcher
  );
  return parseOnboardingPlanFromText(content, model);
}
