import Foundation

/// 星期几（与 Calendar.component(.weekday) 对齐：1 = 周日, 2 = 周一 ... 7 = 周六）
enum Weekday: Int, Codable, CaseIterable, Identifiable, Comparable, Sendable {
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7
    case sunday = 1

    var id: Int { rawValue }

    /// 按周一到周日排序的序号（0...6）
    var mondayFirstOrder: Int {
        switch self {
        case .monday: return 0
        case .tuesday: return 1
        case .wednesday: return 2
        case .thursday: return 3
        case .friday: return 4
        case .saturday: return 5
        case .sunday: return 6
        }
    }

    static func < (lhs: Weekday, rhs: Weekday) -> Bool {
        lhs.mondayFirstOrder < rhs.mondayFirstOrder
    }

    var shortTitle: String {
        switch self {
        case .monday: return "周一"
        case .tuesday: return "周二"
        case .wednesday: return "周三"
        case .thursday: return "周四"
        case .friday: return "周五"
        case .saturday: return "周六"
        case .sunday: return "周日"
        }
    }

    var singleChar: String {
        switch self {
        case .monday: return "一"
        case .tuesday: return "二"
        case .wednesday: return "三"
        case .thursday: return "四"
        case .friday: return "五"
        case .saturday: return "六"
        case .sunday: return "日"
        }
    }

    var apiToken: String {
        switch self {
        case .monday: return "mon"
        case .tuesday: return "tue"
        case .wednesday: return "wed"
        case .thursday: return "thu"
        case .friday: return "fri"
        case .saturday: return "sat"
        case .sunday: return "sun"
        }
    }

    static var orderedMondayFirst: [Weekday] {
        [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
    }
}

/// 提醒提前时间选项
enum ReminderLeadTime: Int, Codable, CaseIterable, Identifiable, Sendable {
    case none = -1
    case atTime = 0
    case fifteenMinutes = 15
    case thirtyMinutes = 30
    case sixtyMinutes = 60

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .none: return "不提醒"
        case .atTime: return "准点提醒"
        case .fifteenMinutes: return "提前 15 分钟"
        case .thirtyMinutes: return "提前 30 分钟"
        case .sixtyMinutes: return "提前 1 小时"
        }
    }
}

/// 每周固定训练排期规则（例如：每周一、三 19:30 执行「自由泳包干间歇」）
struct WeeklyScheduleRule: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var planId: UUID
    var weekdays: [Weekday]
    var hour: Int
    var minute: Int
    var reminderLeadTime: ReminderLeadTime
    var isEnabled: Bool
    var syncToWatch: Bool

    init(
        id: UUID = UUID(),
        planId: UUID,
        weekdays: [Weekday] = [.monday, .wednesday, .friday],
        hour: Int = 19,
        minute: Int = 30,
        reminderLeadTime: ReminderLeadTime = .thirtyMinutes,
        isEnabled: Bool = true,
        syncToWatch: Bool = true
    ) {
        self.id = id
        self.planId = planId
        self.weekdays = weekdays.sorted()
        self.hour = min(23, max(0, hour))
        self.minute = min(59, max(0, minute))
        self.reminderLeadTime = reminderLeadTime
        self.isEnabled = isEnabled
        self.syncToWatch = syncToWatch
    }

    var formattedTime: String {
        String(format: "%02d:%02d", hour, minute)
    }

    var formattedWeekdays: String {
        let sorted = weekdays.sorted()
        if sorted.count == 7 { return "每天" }
        if sorted == [.monday, .tuesday, .wednesday, .thursday, .friday] { return "工作日" }
        if sorted == [.saturday, .sunday] { return "周末" }
        return sorted.map(\.shortTitle).joined(separator: " · ")
    }
}

/// 具体某一天的日程排期实例（可由周规则展开，也可单独预约某天某时）
struct ScheduledSession: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var planId: UUID
    /// 关联的周规则 ID（为空表示单次临时排期）
    var ruleId: UUID?
    /// 训练开始的日期与时间
    var scheduledDate: Date
    var reminderLeadTime: ReminderLeadTime
    var isSyncedToWatch: Bool
    /// 同步给 Apple Watch WorkoutScheduler 时使用的 plan UUID（用于精准删除/更新）
    var watchWorkoutPlanId: UUID
    var isCompleted: Bool
    /// 是否由单次训练 AI 复盘动态微调过（重排周规则时保留本次定制内容不被覆盖）
    var isDynamicallyAdapted: Bool
    /// 动态微调摘要说明（用于排期与首页卡片轻提示）
    var adaptationNote: String?

    enum CodingKeys: String, CodingKey {
        case id, planId, ruleId, scheduledDate, reminderLeadTime
        case isSyncedToWatch, watchWorkoutPlanId, isCompleted
        case isDynamicallyAdapted, adaptationNote
    }

    init(
        id: UUID = UUID(),
        planId: UUID,
        ruleId: UUID? = nil,
        scheduledDate: Date,
        reminderLeadTime: ReminderLeadTime = .thirtyMinutes,
        isSyncedToWatch: Bool = false,
        watchWorkoutPlanId: UUID = UUID(),
        isCompleted: Bool = false,
        isDynamicallyAdapted: Bool = false,
        adaptationNote: String? = nil
    ) {
        self.id = id
        self.planId = planId
        self.ruleId = ruleId
        self.scheduledDate = scheduledDate
        self.reminderLeadTime = reminderLeadTime
        self.isSyncedToWatch = isSyncedToWatch
        self.watchWorkoutPlanId = watchWorkoutPlanId
        self.isCompleted = isCompleted
        self.isDynamicallyAdapted = isDynamicallyAdapted
        self.adaptationNote = adaptationNote
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        planId = try c.decode(UUID.self, forKey: .planId)
        ruleId = try c.decodeIfPresent(UUID.self, forKey: .ruleId)
        scheduledDate = try c.decode(Date.self, forKey: .scheduledDate)
        reminderLeadTime = try c.decodeIfPresent(ReminderLeadTime.self, forKey: .reminderLeadTime) ?? .thirtyMinutes
        isSyncedToWatch = try c.decodeIfPresent(Bool.self, forKey: .isSyncedToWatch) ?? false
        watchWorkoutPlanId = try c.decodeIfPresent(UUID.self, forKey: .watchWorkoutPlanId) ?? UUID()
        isCompleted = try c.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        isDynamicallyAdapted = try c.decodeIfPresent(Bool.self, forKey: .isDynamicallyAdapted) ?? false
        adaptationNote = try c.decodeIfPresent(String.self, forKey: .adaptationNote)
    }

    /// WorkoutKit 调度所需的 DateComponents（年/月/日/时/分）
    func workoutScheduleDateComponents(calendar: Calendar = .current) -> DateComponents {
        calendar.dateComponents([.year, .month, .day, .hour, .minute], from: scheduledDate)
    }

    /// 本地提醒触发时间
    var reminderFireDate: Date? {
        guard reminderLeadTime != .none else { return nil }
        return scheduledDate.addingTimeInterval(TimeInterval(-reminderLeadTime.rawValue * 60))
    }
}

/// 负责根据周排期规则生成未来 N 天的具体日程
enum ScheduleGenerator {
    static func upcomingDates(
        for rule: WeeklyScheduleRule,
        from referenceDate: Date = Date(),
        daysAhead: Int = 14,
        calendar: Calendar = .current
    ) -> [Date] {
        guard rule.isEnabled, !rule.weekdays.isEmpty, daysAhead > 0 else { return [] }
        let targetWeekdays = Set(rule.weekdays.map(\.rawValue))
        let startOfToday = calendar.startOfDay(for: referenceDate)
        var dates: [Date] = []

        for offset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: startOfToday) else { continue }
            let weekdayValue = calendar.component(.weekday, from: day)
            guard targetWeekdays.contains(weekdayValue) else { continue }

            var comps = calendar.dateComponents([.year, .month, .day], from: day)
            comps.hour = rule.hour
            comps.minute = rule.minute
            comps.second = 0

            if let candidate = calendar.date(from: comps), candidate >= referenceDate.addingTimeInterval(-3600) {
                dates.append(candidate)
            }
        }
        return dates
    }
}
