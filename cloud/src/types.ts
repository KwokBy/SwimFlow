export interface WorkerEnv {
  /** Cloudflare Secret: Google Gemini API Key */
  AI_API_KEY?: string;
  /** 可选自定义 OpenAI 兼容网关地址（默认 Google Gemini OpenAI 兼容端点） */
  AI_BASE_URL?: string;
  /** 模型 ID（默认 gemini-3.5-flash-lite，支持 Google AI Studio 免费额度） */
  AI_MODEL?: string;
  /** 可选兜底模型列表（逗号分隔，当主模型遇到 429/503/404 时自动切换） */
  AI_FALLBACK_MODELS?: string;
  /** 单 IP 每小时最大分析次数（默认 20，防刷保护免费额度） */
  RATE_LIMIT_PER_HOUR?: string;
}

export type WorkoutCategory =
  | "poolSwim"
  | "traditionalStrength"
  | "functionalStrength"
  | "hiit"
  | "core";

export type AdaptationScope = "nextSessionOnly" | "updateRecurringPlan";

export interface SwimLapInput {
  lapIndex: number;
  stroke: string;
  distanceMeters: number;
  durationSeconds: number;
  strokeCount: number;
  pacePer100m?: string | null;
  strokeRateSPM?: number | null;
  swolf?: number | null;
}

export interface StrokeBreakdownInput {
  stroke: string;
  lapCount: number;
  distanceMeters: number;
  avgPacePer100m?: string | null;
  avgStrokeRateSPM?: number | null;
  avgSwolf?: number | null;
}

export interface HeartRateZoneInput {
  zoneNumber: number;
  title: string;
  bpmRangeLabel: string;
  minutes: number;
}

export interface WorkoutSegmentInput {
  index: number;
  durationSeconds: number;
  averageHeartRateBPM?: number | null;
}

export interface SingleWorkoutPayload {
  date: string;
  category: WorkoutCategory | string;
  durationSeconds: number;
  activeEnergyKcal?: number | null;
  avgHeartRateBPM?: number | null;
  maxHeartRateBPM?: number | null;
  totalDistanceMeters?: number | null;
  poolLengthMeters?: number | null;
  lapCount?: number | null;
  totalStrokes?: number | null;
  avgPacePer100m?: string | null;
  avgStrokeRateSPM?: number | null;
  firstHalfStrokeRateSPM?: number | null;
  secondHalfStrokeRateSPM?: number | null;
  avgSwolf?: number | null;
  strokeBreakdowns?: StrokeBreakdownInput[];
  laps?: SwimLapInput[];
  kcalPerMinute?: number | null;
  heartRateZones?: HeartRateZoneInput[];
  segments?: WorkoutSegmentInput[];
  completionRatio?: number | null;
}

export interface MatchedPlanContext {
  name: string;
  category: string;
  focus: string;
  summary?: string;
  poolLengthMeters?: number | null;
  totalDistanceMeters?: number | null;
  totalWorkSets?: number | null;
  estimatedMinutes?: number | null;
  structureSummary: string;
}

export interface NextUpcomingSessionContext {
  scheduledDate: string;
  planName: string;
  category: string;
  focus: string;
  poolLengthMeters?: number | null;
  totalDistanceMeters?: number | null;
  totalWorkSets?: number | null;
  estimatedMinutes?: number | null;
  structureSummary: string;
}

export interface SubjectiveFeedbackContext {
  rpe: number;
  rpeLabel?: string;
  tags: string[];
  note: string;
}

export interface BodyReadinessContext {
  restingHeartRateBPM?: number | null;
  restingHeartRate7DayAvgBPM?: number | null;
  hrvSDNNMs?: number | null;
  hrv7DayAvgMs?: number | null;
  lastNightSleepHours?: number | null;
  sleep7DayAvgHours?: number | null;
  bodyMassKg?: number | null;
  vo2Max?: number | null;
  summaryLabel?: string | null;
}

export interface AthleteProfileContext {
  primaryGoals?: string;
  currentStatusSummary?: string;
  selectedSports?: string[];
  swimLevel?: string;
  fitnessLevel?: string;
  weeklyAvailableDays?: string[];
  swimWeekdays?: string[];
  swimPreferredTime?: string;
  fitnessWeekdays?: string[];
  fitnessPreferredTime?: string;
  sameDayDoubleSessionDays?: string[];
  preferredTime?: string;
  preferredPoolLengthMeters?: number;
  availablePoolLengthsMeters?: number[];
  fitnessEquipment?: string;
  injuryOrLimitations?: string;
}

export interface WorkoutAnalyzeRequest {
  workout: SingleWorkoutPayload;
  matchedPlan?: MatchedPlanContext | null;
  nextUpcomingSession?: NextUpcomingSessionContext | null;
  subjectiveFeedback?: SubjectiveFeedbackContext | null;
  bodyReadiness?: BodyReadinessContext | null;
  athleteProfile?: AthleteProfileContext | null;
  userQuestion?: string;
}

export interface OnboardingHealthSummary {
  recentWorkoutCount: number;
  recentSwimCount: number;
  recentFitnessCount: number;
  avgSwimDistanceMeters?: number | null;
  avgSwimSwolf?: number | null;
  avgSwimPacePer100m?: string | null;
  bodyReadiness?: BodyReadinessContext | null;
}

export interface OnboardingPlanRequest {
  athleteProfile: AthleteProfileContext;
  healthSummary?: OnboardingHealthSummary | null;
}

export interface AICoachProposal {
  summary: string;
  readinessAdvice: string;
  changeHighlights: string[];
  recommendedScope?: AdaptationScope;
  plansToUpsert: Record<string, unknown>[];
  weeklySchedule?: Record<string, unknown>[] | null;
  replaceAllWeeklyRules?: boolean | null;
}

export interface WorkoutAnalysisResult {
  model: string;
  analyzedAt: string;
  headline: string;
  score: number;
  scoreLabel: string;
  overallSummary: string;
  highlights: string[];
  improvements: string[];
  recoveryAdvice: string;
  nextSessionFocus: string;
  suggestedPlanUpdate: AICoachProposal | null;
}

export interface OnboardingPlanResult {
  model: string;
  generatedAt: string;
  welcomeSummary: string;
  readinessNote: string;
  proposal: AICoachProposal;
}
