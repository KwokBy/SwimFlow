# SwimFlow Cloud — 无状态单次训练 AI 教练网关

专为 **SwimFlow（iPhone + Apple Watch）** 打造的无状态 AI 教练分析网关，运行在 **Cloudflare Workers 免费套餐**上：

* **零用户存储、零账号体系**：云端**不落盘、不存库、不记训练日志内容**；用户的 Apple Watch 训练记录、身体状态、主观 RPE 与 AI 复盘报告 100% 保存在各自 iPhone 本地。
* **API Key 安全隔离**：专业教练 Prompt 维护在 [src/prompts.ts](src/prompts.ts)，你的 LLM API Key 加密存储在 Cloudflare Secrets（`AI_API_KEY`）中，**绝不打包进 iOS 客户端**。
* **兼容任意 OpenAI 协议模型**：默认对接 Google AI Studio 免费额度（`gemini-3.5-flash-lite`，并支持 `AI_FALLBACK_MODELS` 兜底切换），也可在 [wrangler.jsonc](wrangler.jsonc) 中改为任意 OpenAI 兼容端点（如 DeepSeek、OpenRouter、OpenAI 等）。

## 接口清单

1. `GET /health` — 公开健康检查，返回当前模型与 `storesUserData: false`
2. `POST /v1/analyze/workout` — 无状态单次训练深度复盘 + 动态微调下一次训练计划
   * 请求头：`X-SwimFlow-App: swimflow-ios-v1`、`Content-Type: application/json`
   * 请求体上限：64 KB，单 IP 每小时默认限流 20 次（可通过 `RATE_LIMIT_PER_HOUR` 调整）
3. `POST /v1/onboarding/plan` — 根据首次初始化填写的现状、目标与本地健康快照生成专属初始计划与双练排期

## 部署步骤

```bash
cd cloud
npm install

# 1. 登录你的 Cloudflare 免费账号
npx wrangler login

# 2. 加密写入你的 Google AI Studio（或其他 OpenAI 兼容服务）API Key
npx wrangler secret put AI_API_KEY

# 3. 本地测试并部署上线
npm run typecheck && npm test && npm run deploy
```

部署成功后，将控制台输出的 `https://swimflow-cloud.<your-subdomain>.workers.dev` 域名（不含 `https://`）填入 iOS 工程的 `SwimFlow/Resources/Config.local.xcconfig` 即可。

> **如何自定义模型或 Prompt**：直接编辑 [src/prompts.ts](src/prompts.ts) 或 [wrangler.jsonc](wrangler.jsonc) 中的 `AI_BASE_URL` / `AI_MODEL`，重新运行 `npm run deploy` 即可实时生效，无需重新编译 iOS App。
