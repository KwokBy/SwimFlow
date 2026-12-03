import SwiftUI

/// 运动类型彩色胶囊（泳池游泳 / 力量训练 / 功能性力量 / HIIT / 核心）
struct CategoryPill: View {
    let category: WorkoutCategory
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: category.systemImage)
                .font(.caption2)
            Text(compact ? category.shortName : category.displayName)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, compact ? 7 : 8)
        .padding(.vertical, 3.5)
        .foregroundStyle(category.tintColor)
        .background(category.tintColor.opacity(0.14), in: Capsule())
    }
}

/// 健身目标肌群彩色胶囊
struct MuscleGroupPill: View {
    let group: FitnessMuscleGroup
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: group.systemImage)
                .font(.caption2)
            Text(compact ? group.shortName : group.displayName)
                .font(.caption.weight(.medium))
        }
        .padding(.horizontal, compact ? 7 : 9)
        .padding(.vertical, 4)
        .foregroundStyle(group.tintColor)
        .background(group.tintColor.opacity(0.14), in: Capsule())
    }
}

/// 泳姿彩色胶囊标签
struct StrokePill: View {
    let stroke: SwimStroke
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: stroke.systemImage)
                .font(.caption2)
            Text(compact ? stroke.shortName : stroke.displayName)
                .font(.caption.weight(.medium))
        }
        .padding(.horizontal, compact ? 7 : 9)
        .padding(.vertical, 4)
        .foregroundStyle(stroke.tintColor)
        .background(stroke.tintColor.opacity(0.14), in: Capsule())
    }
}

/// 复盘/计划顶部核心数据卡片
struct MetricTile: View {
    let title: String
    let value: String
    var subtitle: String? = nil
    var icon: String
    var tint: Color = .accentColor

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(.primary)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// 游泳渐变深海蓝英雄卡片背景
struct OceanHeroBackground: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        LinearGradient(
            colors: [
                Color(red: 0.03, green: 0.37, blue: 0.66),
                Color(red: 0.02, green: 0.56, blue: 0.78)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// 健身活力暖橙红渐变英雄卡片背景
struct FitnessHeroBackground: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        LinearGradient(
            colors: [
                Color(red: 0.78, green: 0.23, blue: 0.14),
                Color(red: 0.92, green: 0.44, blue: 0.16)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
