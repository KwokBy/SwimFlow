import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
#if canImport(HealthKit)
import HealthKit
#endif

/// 支持的训练大类（直接对应 Apple Watch 原生「体能训练」分类）
enum WorkoutCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    /// 泳池游泳
    case poolSwim
    /// 传统力量训练（器械/杠铃/哑铃）
    case traditionalStrength
    /// 功能性力量训练（自重/壶铃/综合体能）
    case functionalStrength
    /// 高强度间歇训练（HIIT）
    case hiit
    /// 核心训练
    case core

    var id: String { rawValue }

    var isSwimming: Bool {
        self == .poolSwim
    }

    var isFitness: Bool {
        !isSwimming
    }

    var displayName: String {
        switch self {
        case .poolSwim: return "泳池游泳"
        case .traditionalStrength: return "力量训练"
        case .functionalStrength: return "功能性力量"
        case .hiit: return "HIIT 燃脂"
        case .core: return "核心训练"
        }
    }

    var shortName: String {
        switch self {
        case .poolSwim: return "游泳"
        case .traditionalStrength: return "力量"
        case .functionalStrength: return "功能"
        case .hiit: return "HIIT"
        case .core: return "核心"
        }
    }

    /// Apple Watch 原生「体能训练」App 里对应的运动名称，方便引导用户找到
    var watchAppEntryName: String {
        switch self {
        case .poolSwim: return "泳池游泳"
        case .traditionalStrength: return "传统力量训练"
        case .functionalStrength: return "功能性力量训练"
        case .hiit: return "高强度间歇训练"
        case .core: return "核心训练"
        }
    }

    var systemImage: String {
        switch self {
        case .poolSwim: return "figure.pool.swim"
        case .traditionalStrength: return "dumbbell.fill"
        case .functionalStrength: return "figure.strengthtraining.functional"
        case .hiit: return "flame.fill"
        case .core: return "figure.core.training"
        }
    }

    static var fitnessCategories: [WorkoutCategory] {
        [.traditionalStrength, .functionalStrength, .hiit, .core]
    }

    #if canImport(SwiftUI)
    var tintColor: Color {
        switch self {
        case .poolSwim: return Color(red: 0.04, green: 0.52, blue: 0.90)
        case .traditionalStrength: return Color(red: 0.90, green: 0.36, blue: 0.18)
        case .functionalStrength: return Color(red: 0.86, green: 0.50, blue: 0.12)
        case .hiit: return Color(red: 0.88, green: 0.22, blue: 0.36)
        case .core: return Color(red: 0.48, green: 0.35, blue: 0.88)
        }
    }
    #endif

    #if canImport(HealthKit)
    var hkActivityType: HKWorkoutActivityType {
        switch self {
        case .poolSwim: return .swimming
        case .traditionalStrength: return .traditionalStrengthTraining
        case .functionalStrength: return .functionalStrengthTraining
        case .hiit: return .highIntensityIntervalTraining
        case .core: return .coreTraining
        }
    }

    static func fromHealthKit(_ type: HKWorkoutActivityType) -> WorkoutCategory? {
        switch type {
        case .swimming: return .poolSwim
        case .traditionalStrengthTraining: return .traditionalStrength
        case .functionalStrengthTraining: return .functionalStrength
        case .highIntensityIntervalTraining: return .hiit
        case .coreTraining: return .core
        default: return nil
        }
    }
    #endif
}

/// 健身训练肌群 / 部位标签
enum FitnessMuscleGroup: String, Codable, CaseIterable, Identifiable, Sendable {
    case chest
    case back
    case legs
    case shoulders
    case arms
    case core
    case fullBody
    case mobility

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .chest: return "胸部"
        case .back: return "背部"
        case .legs: return "腿臀"
        case .shoulders: return "肩部"
        case .arms: return "手臂"
        case .core: return "核心"
        case .fullBody: return "全身"
        case .mobility: return "热身/拉伸"
        }
    }

    var shortName: String {
        switch self {
        case .chest: return "胸"
        case .back: return "背"
        case .legs: return "腿"
        case .shoulders: return "肩"
        case .arms: return "臂"
        case .core: return "核"
        case .fullBody: return "全"
        case .mobility: return "伸"
        }
    }

    var systemImage: String {
        switch self {
        case .chest: return "figure.strengthtraining.traditional"
        case .back: return "figure.rowing"
        case .legs: return "figure.run"
        case .shoulders: return "figure.arms.open"
        case .arms: return "dumbbell"
        case .core: return "figure.core.training"
        case .fullBody: return "flame.fill"
        case .mobility: return "figure.flexibility"
        }
    }

    #if canImport(SwiftUI)
    var tintColor: Color {
        switch self {
        case .chest: return Color(red: 0.90, green: 0.34, blue: 0.22)
        case .back: return Color(red: 0.12, green: 0.55, blue: 0.85)
        case .legs: return Color(red: 0.14, green: 0.65, blue: 0.45)
        case .shoulders: return Color(red: 0.90, green: 0.56, blue: 0.12)
        case .arms: return Color(red: 0.78, green: 0.30, blue: 0.52)
        case .core: return Color(red: 0.48, green: 0.35, blue: 0.88)
        case .fullBody: return Color(red: 0.88, green: 0.22, blue: 0.36)
        case .mobility: return Color(red: 0.15, green: 0.68, blue: 0.66)
        }
    }
    #endif
}

/// 支持的游泳泳姿与专项分解动作
enum SwimStroke: String, Codable, CaseIterable, Identifiable, Sendable {
    case freestyle
    case breaststroke
    case backstroke
    case butterfly
    case individualMedley
    case kick
    case pull
    case choice

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .freestyle: return "自由泳"
        case .breaststroke: return "蛙泳"
        case .backstroke: return "仰泳"
        case .butterfly: return "蝶泳"
        case .individualMedley: return "混合泳"
        case .kick: return "打腿专项"
        case .pull: return "划手专项"
        case .choice: return "自选泳姿"
        }
    }

    var shortName: String {
        switch self {
        case .freestyle: return "自"
        case .breaststroke: return "蛙"
        case .backstroke: return "仰"
        case .butterfly: return "蝶"
        case .individualMedley: return "混"
        case .kick: return "腿"
        case .pull: return "手"
        case .choice: return "任"
        }
    }

    var englishCode: String {
        switch self {
        case .freestyle: return "FR"
        case .breaststroke: return "BR"
        case .backstroke: return "BK"
        case .butterfly: return "FL"
        case .individualMedley: return "IM"
        case .kick: return "KICK"
        case .pull: return "PULL"
        case .choice: return "CH"
        }
    }

    /// 预估该泳姿每 100 米所需秒数（用于未设置包干时间时估算总耗时）
    var estimatedSecondsPer100m: Double {
        switch self {
        case .freestyle: return 120
        case .breaststroke: return 145
        case .backstroke: return 135
        case .butterfly: return 130
        case .individualMedley: return 135
        case .kick: return 165
        case .pull: return 125
        case .choice: return 130
        }
    }

    var systemImage: String {
        switch self {
        case .freestyle: return "figure.pool.swim"
        case .breaststroke: return "drop.circle.fill"
        case .backstroke: return "arrow.up.and.down.circle.fill"
        case .butterfly: return "wind"
        case .individualMedley: return "arrow.triangle.2.circlepath.circle.fill"
        case .kick: return "bolt.circle.fill"
        case .pull: return "hand.raised.circle.fill"
        case .choice: return "sparkles"
        }
    }

    #if canImport(SwiftUI)
    var tintColor: Color {
        switch self {
        case .freestyle: return Color(red: 0.04, green: 0.52, blue: 0.90)
        case .breaststroke: return Color(red: 0.07, green: 0.68, blue: 0.56)
        case .backstroke: return Color(red: 0.36, green: 0.42, blue: 0.92)
        case .butterfly: return Color(red: 0.92, green: 0.44, blue: 0.16)
        case .individualMedley: return Color(red: 0.62, green: 0.33, blue: 0.88)
        case .kick: return Color(red: 0.90, green: 0.65, blue: 0.10)
        case .pull: return Color(red: 0.16, green: 0.62, blue: 0.78)
        case .choice: return Color.secondary
        }
    }
    #endif

    #if canImport(HealthKit)
    static func fromHealthKit(_ style: HKSwimmingStrokeStyle) -> SwimStroke {
        switch style {
        case .freestyle: return .freestyle
        case .breaststroke: return .breaststroke
        case .backstroke: return .backstroke
        case .butterfly: return .butterfly
        case .mixed: return .individualMedley
        case .kickboard: return .kick
        case .unknown: return .choice
        @unknown default: return .choice
        }
    }
    #endif
}

/// 常用标准泳池长度
enum PoolLength: Int, Codable, CaseIterable, Identifiable, Sendable {
    case short25m = 25
    case olympic50m = 50
    case compact20m = 20

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .compact20m: return "20m 短池"
        case .short25m: return "25m 标准短池"
        case .olympic50m: return "50m 标准长池"
        }
    }

    var shortLabel: String { "\(rawValue)m 池" }
}
