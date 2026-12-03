import type { WorkerEnv } from "./types";
import {
  analyzeSingleWorkout,
  generateOnboardingPlan,
  validateOnboardingPlanRequest,
  validateWorkoutAnalyzeRequest
} from "./workout-analyzer";

const EXPECTED_APP_CLIENT = "swimflow-ios-v1";
const MAX_BODY_BYTES = 64 * 1024;
const RATE_WINDOW_MS = 60 * 60 * 1000;

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, X-SwimFlow-App"
};

/** 轻量级单实例内存限流表（无状态防刷，不落盘、不存任何用户训练数据） */
const ipRequestTimestamps = new Map<string, number[]>();

export function resetRateLimitForTests(): void {
  ipRequestTimestamps.clear();
}

function checkRateLimit(ip: string, limitPerHour: number, nowMs = Date.now()): boolean {
  const cutoff = nowMs - RATE_WINDOW_MS;
  const recent = (ipRequestTimestamps.get(ip) ?? []).filter((ts) => ts > cutoff);
  if (recent.length >= limitPerHour) {
    ipRequestTimestamps.set(ip, recent);
    return false;
  }
  recent.push(nowMs);
  ipRequestTimestamps.set(ip, recent);
  if (ipRequestTimestamps.size > 2000) {
    for (const [key, list] of ipRequestTimestamps) {
      if (list.every((ts) => ts <= cutoff)) {
        ipRequestTimestamps.delete(key);
      }
    }
  }
  return true;
}

function withCors(response: Response): Response {
  const headers = new Headers(response.headers);
  for (const [k, v] of Object.entries(CORS_HEADERS)) {
    headers.set(k, v);
  }
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers
  });
}

function normalizePath(pathname: string): string {
  const trimmed = pathname.replace(/\/+$/, "") || "/";
  if (trimmed.startsWith("/swimflow/")) {
    return trimmed.slice("/swimflow".length);
  }
  return trimmed;
}

async function guardAndReadJson(
  request: Request,
  env: WorkerEnv
): Promise<{ ok: true; data: unknown } | { ok: false; response: Response }> {
  const appHeader = request.headers.get("X-SwimFlow-App")?.trim();
  if (appHeader !== EXPECTED_APP_CLIENT) {
    return {
      ok: false,
      response: withCors(
        Response.json(
          { error: "未授权的客户端请求，请从 SwimFlow iOS 应用内发起分析。" },
          { status: 403 }
        )
      )
    };
  }

  const limitPerHour = Math.max(1, Number.parseInt(env.RATE_LIMIT_PER_HOUR ?? "20", 10) || 20);
  const clientIp = request.headers.get("CF-Connecting-IP") ?? "unknown";
  if (!checkRateLimit(clientIp, limitPerHour)) {
    return {
      ok: false,
      response: withCors(
        Response.json(
          { error: "请求过于频繁，请稍后再试（每小时限额保护）。" },
          { status: 429 }
        )
      )
    };
  }

  const rawText = await request.text();
  if (rawText.length > MAX_BODY_BYTES) {
    return {
      ok: false,
      response: withCors(Response.json({ error: "数据包超过 64KB 限制。" }, { status: 413 }))
    };
  }

  try {
    return { ok: true, data: JSON.parse(rawText) };
  } catch {
    return {
      ok: false,
      response: withCors(Response.json({ error: "请求体不是合法的 JSON 格式。" }, { status: 400 }))
    };
  }
}

export function createWorkerHandler(fetcher: typeof fetch = fetch) {
  return {
    async fetch(request: Request, env: WorkerEnv, _ctx: ExecutionContext): Promise<Response> {
      if (request.method === "OPTIONS") {
        return new Response(null, { status: 204, headers: CORS_HEADERS });
      }

      const url = new URL(request.url);
      const path = normalizePath(url.pathname);

      if (request.method === "GET" && (path === "/" || path === "/health")) {
        return withCors(
          Response.json({
            service: "swimflow-cloud",
            mode: "stateless-single-workout-coach",
            endpoints: ["/v1/analyze/workout", "/v1/onboarding/plan"],
            status: "ok",
            model: (env.AI_MODEL ?? "gemini-3.5-flash-lite").trim(),
            storesUserData: false,
            timestamp: new Date().toISOString()
          })
        );
      }

      // 1. 单次训练复盘 + 动态调整下一次计划
      if (request.method === "POST" && (path === "/v1/analyze/workout" || path === "/analyze/workout")) {
        const guarded = await guardAndReadJson(request, env);
        if (!guarded.ok) return guarded.response;

        let validated;
        try {
          validated = validateWorkoutAnalyzeRequest(guarded.data);
        } catch (err) {
          const message = err instanceof Error ? err.message : String(err);
          return withCors(Response.json({ error: message }, { status: 400 }));
        }

        const startedAt = Date.now();
        try {
          const analysis = await analyzeSingleWorkout(env, validated, fetcher);
          console.log(
            JSON.stringify({
              message: "single_workout_analyzed",
              category: validated.workout.category,
              model: analysis.model,
              score: analysis.score,
              recommendedScope: analysis.suggestedPlanUpdate?.recommendedScope ?? null,
              hasSuggestedPlan: analysis.suggestedPlanUpdate !== null,
              latencyMs: Date.now() - startedAt
            })
          );
          return withCors(Response.json(analysis, { status: 200 }));
        } catch (err) {
          const message = err instanceof Error ? err.message : String(err);
          console.error(
            JSON.stringify({
              message: "single_workout_analyze_failed",
              category: validated.workout.category,
              latencyMs: Date.now() - startedAt,
              error: message
            })
          );
          return withCors(Response.json({ error: message }, { status: 502 }));
        }
      }

      // 2. 初始化现状+目标+健康快照 -> 生成专属初始计划与周排期（无状态）
      if (request.method === "POST" && (path === "/v1/onboarding/plan" || path === "/onboarding/plan")) {
        const guarded = await guardAndReadJson(request, env);
        if (!guarded.ok) return guarded.response;

        let validated;
        try {
          validated = validateOnboardingPlanRequest(guarded.data);
        } catch (err) {
          const message = err instanceof Error ? err.message : String(err);
          return withCors(Response.json({ error: message }, { status: 400 }));
        }

        const startedAt = Date.now();
        try {
          const result = await generateOnboardingPlan(env, validated, fetcher);
          console.log(
            JSON.stringify({
              message: "onboarding_plan_generated",
              model: result.model,
              planCount: result.proposal.plansToUpsert.length,
              scheduleCount: result.proposal.weeklySchedule?.length ?? 0,
              latencyMs: Date.now() - startedAt
            })
          );
          return withCors(Response.json(result, { status: 200 }));
        } catch (err) {
          const message = err instanceof Error ? err.message : String(err);
          console.error(
            JSON.stringify({
              message: "onboarding_plan_failed",
              latencyMs: Date.now() - startedAt,
              error: message
            })
          );
          return withCors(Response.json({ error: message }, { status: 502 }));
        }
      }

      return withCors(
        Response.json({ error: `Route not found: ${request.method} ${path}` }, { status: 404 })
      );
    }
  };
}

export default createWorkerHandler();
