# SwimFlow

**SwimFlow** 是一款 100% 本地优先的 **iPhone + Apple Watch 泳池游泳与力量/体能训练伴侣 App**，基于 Apple 官方 **WorkoutKit** 与 **HealthKit** 构建，并可选搭配 **Cloudflare Workers 无状态 AI 教练网关** 实现单次训练深度复盘与下一次课表动态微调。

* **零订阅、零账号、数据 100% 留在本机**：所有 HealthKit 运动数据、身体恢复指标（HRV / 静息心率 / 睡眠）、计划、排期、RPE 体感与 AI 复盘报告均保存在用户自己的 iPhone 本地，不建库、不上传个人历史。
* **原生推送到 Apple Watch「体能训练」**：编排好的游泳分段课表（热身 / 主项包干 / 间歇 / 冷身）与力量/HIIT/核心计划通过 `WorkoutKit` 直接同步到 Apple Watch 原生体能训练 App，抬腕开练。
* **原生支持同日双练**：游泳与健身拥有独立的每周排期与时段设置（例如「午间 12:15 力量 + 晚间 18:00 游泳」）。
* **单次训练 AI 教练复盘 + 动态微调下一次计划（可选）**：结合单次逐趟划频（SPM）/ SWOLF / 配速 / 心率区间、主观 RPE 与身体状态，给出专业复盘，并一键动态微调下一次排期（仅调整下一次或同步更新常规计划）。

---

## 核心功能一览

1. **首次 3 步初始化引导**：录入当前运动水平、多选运动方向与目标、独立配置游泳/健身排期，一键授权 Apple Health / WorkoutKit 并生成专属初始课表。
2. **计划（Plans）**：自由创建/编辑泳池游泳（25m / 50m / 33m）与传统力量、功能性力量、HIIT、核心训练计划；内置 11 套专业模板支持多选批量导入。
3. **排期（Schedule）**：按周设置固定训练规律（原生支持同日双练）与单次日程，一键同步未来 14 天排期至 Apple Watch 并设置开练前本地提醒。
4. **复盘（History & AI Coach）**：自动汇总 Apple Watch 游泳逐趟数据（泳姿、划数、划频、SWOLF、配速）与健身心率区间（Zone 1–5）、今日恢复状态条；记录主观 RPE 与体感标签，一键发起无状态 AI 单次复盘并微调下一次训练。

---

## 系统架构与隐私设计

```text
┌───────────────────────────────────────────────┐
│                iPhone + Apple Watch           │
│  • HealthKit 历史与 HRV/睡眠（仅本地读取）      │
│  • WorkoutKit 同步到手表原生体能训练            │
│  • 计划 / 排期 / RPE / AI 复盘缓存（纯本地）    │
└──────────────────────┬────────────────────────┘
                       │ 可选：单次训练 JSON（HTTPS，无账号、不落盘）
                       ▼
┌───────────────────────────────────────────────┐
│     你自托管的 Cloudflare Workers 无状态网关     │
│  • 统一管理教练 System Prompt（cloud/src）     │
│  • 加密托管你的 AI_API_KEY（Cloudflare Secret） │
│  • 不挂载数据库、不存储用户数据、按 IP 限流      │
└──────────────────────┬────────────────────────┘
                       │ OpenAI 兼容协议
                       ▼
         Google Gemini 免费额度 / 任意兼容 LLM
```

> **安全说明**：开源仓库内**不包含任何 API Key、私有域名或个人 Apple 签名 ID**。你不部署云端网关也可以 100% 离线使用计划编排、Apple Watch 同步、排期提醒与 HealthKit 数据复盘；如需启用 AI 教练，按下方教程免费部署一份属于你自己的 Cloudflare Worker 即可。

---

## 环境要求

* **Mac**：安装 Xcode 16 或更高版本
* **iPhone**：iOS 18.0 或更高版本（WorkoutKit / HealthKit 完整功能需真机运行）
* **Apple Watch**（推荐）：watchOS 10.0 或更高版本，用于接收自定义训练计划并采集游泳/心率数据
* **Apple 账号**：**普通免费 Apple ID 即可**（无需购买 ¥688/年的付费 Apple 开发者账号）

---

## 一、快速安装到 iPhone（约 5 分钟）

### 1. 克隆仓库

```bash
git clone https://github.com/KwokBy/SwimFlow.git
cd SwimFlow
```

### 2. 创建本地配置文件（已被 `.gitignore` 忽略）

```bash
cp SwimFlow/Resources/Config.local.xcconfig.example SwimFlow/Resources/Config.local.xcconfig
```

如果你暂时只需要**纯本地版（不含 AI 教练）**，可以直接跳过修改文件内容，继续第 3 步；如果你已经按第二节部署了自己的 AI 网关，把你的 Worker 域名填进 `Config.local.xcconfig` 即可。

### 3. 在 Xcode 中配置个人免费签名

1. 双击打开根目录下的 `SwimFlow.xcodeproj`。
2. 在左侧项目导航栏点击顶部的 **`SwimFlow`**（蓝图标）→ 选择 Targets 下的 **`SwimFlow`** → 切换到 **`Signing & Capabilities`** 标签页。
3. 勾选 **`Automatically manage signing`**：
   * **Team**：选择你登录的免费个人 Apple ID（如列表为空，点 `Add Account...` 登录你的 Apple ID）。
   * **Bundle Identifier**：将默认的 `com.example.swimflow` 改为你自己的唯一标识（例如 `com.yourname.swimflow`），避免与其他开发者冲突。
4. 确认下方 **`HealthKit`** 能力已开启（工程已默认配置）。

### 4. 编译安装到真机

1. 用数据线将 iPhone 连接至 Mac（并在 iPhone 上点“信任此电脑”）。
2. 如果 iPhone 尚未开启开发者模式：打开 iPhone **设置 → 隐私与安全性 → 开发者模式** 并开启（按提示重启一次）。
3. 在 Xcode 顶部设备选择器中选中你的 iPhone，按下 **`⌘R`** 编译运行。
4. 首次安装若弹窗提示“不受信任的开发者”：在 iPhone 打开 **设置 → 通用 → VPN 与设备管理**，点击你的 Apple ID 并选择 **信任**，随后即可打开 SwimFlow 使用。

> **关于免费 Apple ID 7 天签名说明**：使用免费个人 Apple ID 安装的应用有效期为 7 天，到期后只需将手机连上 Mac 在 Xcode 里再按一次 `⌘R` 覆盖安装即可续期，**所有本地训练计划、排期和复盘数据都会完整保留，不会丢失**。

---

## 二、（可选）零成本部署自己的 AI 教练网关

想启用「单次训练 AI 复盘 + 动态微调下一次计划」和「初始化智能生成双练课表」，可以 3 分钟免费部署到自己的 Cloudflare 账号下（Cloudflare Workers 免费版每天 10 万次请求 + Google AI Studio 免费额度，个人使用零费用）：

### 1. 获取免费 LLM API Key

* 推荐前往 [Google AI Studio](https://aistudio.google.com/apikey) 免费创建一个 Gemini API Key（默认配置使用免费可用的 `gemini-3.5-flash-lite` + `gemini-3.8-flash` 自动兜底）。
* 你也可以改为任何 OpenAI 兼容服务（如 DeepSeek、OpenRouter、OpenAI 等），只需修改 `cloud/wrangler.jsonc` 中的 `AI_BASE_URL` 与 `AI_MODEL`。

### 2. 部署 Cloudflare Worker

需要本地安装 Node.js 18+：

```bash
cd cloud
npm install

# 1. 登录你的 Cloudflare 免费账号（会打开浏览器授权）
npx wrangler login

# 2. 将 API Key 加密存入 Cloudflare Secret（不会写入任何代码文件）
npx wrangler secret put AI_API_KEY

# 3. 运行单元测试并部署上线
npm run typecheck && npm test && npm run deploy
```

部署成功后，终端会输出类似下面的线上地址：

```text
https://swimflow-cloud.<your-subdomain>.workers.dev
```

### 3. 将网关域名填入本地 iOS 配置

编辑刚才复制出来的 `SwimFlow/Resources/Config.local.xcconfig`（该文件已被 `.gitignore` 忽略，不会被提交）：

```xcconfig
SWIMFLOW_AI_GATEWAY_HOST = swimflow-cloud.<your-subdomain>.workers.dev
```

> 注意只填域名，不要带 `https://` 前缀。保存后在 Xcode 中重新按一次 **`⌘R`** 安装到手机，AI 教练即刻生效。

### 4. 自定义教练风格与模型

* **修改教练 Prompt**：直接编辑 [cloud/src/prompts.ts](cloud/src/prompts.ts)，再运行 `npm run deploy`，手机端立刻生效，无需重编 iOS App。
* **切换模型或限流**：编辑 [cloud/wrangler.jsonc](cloud/wrangler.jsonc) 中的 `AI_MODEL`、`AI_FALLBACK_MODELS`、`RATE_LIMIT_PER_HOUR` 后重新部署即可。

---

## 三、开发与本地测试

### 1. 运行云端网关单元测试

```bash
cd cloud
npm run typecheck && npm test
```

### 2. 运行 iOS 核心逻辑与 Apple Watch WorkoutKit 序列化自测

```bash
swiftc -O -framework Foundation -framework WorkoutKit \
  SwimFlow/Models/SwimStroke.swift \
  SwimFlow/Models/SwimPlan.swift \
  SwimFlow/Models/SwimRecord.swift \
  SwimFlow/Models/ScheduleItem.swift \
  SwimFlow/Models/SwimTemplates.swift \
  SwimFlow/Models/AICoachModels.swift \
  SwimFlow/Services/WorkoutKitService.swift \
  SwimFlow/Services/NotificationService.swift \
  SwimFlow/Services/PlanStore.swift \
  SwimFlow/Services/SampleSwimData.swift \
  SwimFlow/Services/AICoachService.swift \
  Tests/CoreLogicSelfTest.swift \
  -o /tmp/swimflow_selftest && /tmp/swimflow_selftest && rm -f /tmp/swimflow_selftest
```

---

## 目录结构

```text
SwimFlow/
├── SwimFlow.xcodeproj/              # Xcode 工程文件（通过 Config.xcconfig 隔离私有配置）
├── SwimFlow/
│   ├── App/                         # 应用入口与 3 Tab 主框架
│   ├── Models/                      # 泳姿、计划、模板、排期、HealthKit 记录与 AI 数据模型
│   ├── Services/                    # HealthKit / WorkoutKit / 本地存储 / 无状态 AI 教练服务
│   ├── Views/                       # 计划、排期、复盘、首次引导与教练提案审核界面
│   └── Resources/
│       ├── Assets.xcassets/         # 1024×1024 App Icon 与主题色
│       ├── Config.xcconfig          # 公开默认构建配置（自动 include 本地私有配置）
│       ├── Config.local.xcconfig.example  # 本地配置模板
│       ├── Info.plist               # 权限说明、合规声明与网关变量注入
│       └── SwimFlow.entitlements    # HealthKit 权限声明
├── cloud/                           # Cloudflare Workers 无状态 AI 教练网关与 Vitest 单测
├── Tests/                           # Swift 核心逻辑与 WorkoutKit 序列化自测套件
├── project.yml                      # XcodeGen 工程声明（可选）
└── LICENSE                          # MIT License
```

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源，欢迎 Fork、自托管与提交 PR。
