import SwiftUI

/// 专业模板库弹窗：支持多选一次批量添加多套游泳/健身计划 + 空白新建
struct TemplateLibrarySheet: View {
    @Environment(\.dismiss) private var dismiss

    let onCreateBlank: (WorkoutCategory) -> Void
    let onAddTemplates: ([SwimPlan]) -> Void
    let onPreviewWatch: (SwimPlan) -> Void

    @State private var selectedCategories: Set<WorkoutCategory> = []
    @State private var selectedTemplateIds: Set<UUID> = []

    private var filteredTemplates: [SwimPlan] {
        guard !selectedCategories.isEmpty else { return SwimTemplates.all }
        return SwimTemplates.all.filter { selectedCategories.contains($0.category) }
    }

    private var selectedTemplates: [SwimPlan] {
        SwimTemplates.all.filter { selectedTemplateIds.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // 自由新建快捷区
                        VStack(alignment: .leading, spacing: 10) {
                            Text("从空白自由新建")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.secondary)

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                                quickCreateButton(title: "新建游泳计划", icon: "figure.pool.swim", tint: WorkoutCategory.poolSwim.tintColor, category: .poolSwim)
                                quickCreateButton(title: "新建力量计划", icon: "dumbbell.fill", tint: WorkoutCategory.traditionalStrength.tintColor, category: .traditionalStrength)
                                quickCreateButton(title: "新建 HIIT 计划", icon: "flame.fill", tint: WorkoutCategory.hiit.tintColor, category: .hiit)
                                quickCreateButton(title: "新建核心计划", icon: "figure.core.training", tint: WorkoutCategory.core.tintColor, category: .core)
                            }
                        }

                        Divider()

                        // 多选专业模板库
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("专业模板库（点选可多选批量添加）")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if !selectedTemplateIds.isEmpty {
                                    Text("已选 \(selectedTemplateIds.count) 套")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Color.accentColor)
                                }
                            }

                            // 多选运动类别筛选条
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    filterChip(title: "全部", isOn: selectedCategories.isEmpty) {
                                        selectedCategories.removeAll()
                                    }
                                    ForEach(WorkoutCategory.allCases) { cat in
                                        filterChip(title: cat.shortName, isOn: selectedCategories.contains(cat)) {
                                            if selectedCategories.contains(cat) {
                                                selectedCategories.remove(cat)
                                            } else {
                                                selectedCategories.insert(cat)
                                            }
                                        }
                                    }
                                }
                            }

                            ForEach(filteredTemplates) { template in
                                let isSelected = selectedTemplateIds.contains(template.id)
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(isSelected ? template.category.tintColor : Color.secondary)

                                        CategoryPill(category: template.category)
                                        Text(template.focus.displayName)
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Text(template.headlineMetricText)
                                            .font(.caption.weight(.bold).monospacedDigit())
                                            .foregroundStyle(template.category.tintColor)
                                    }

                                    Text(template.name)
                                        .font(.subheadline.weight(.bold))

                                    if !template.summary.isEmpty {
                                        Text(template.summary)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }

                                    HStack {
                                        Button {
                                            onPreviewWatch(template)
                                        } label: {
                                            Label("手表预览", systemImage: "applewatch")
                                                .font(.caption2.weight(.medium))
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)

                                        Spacer()

                                        Text(isSelected ? "已勾选" : "点卡片多选")
                                            .font(.caption2)
                                            .foregroundStyle(isSelected ? template.category.tintColor : .secondary)
                                    }
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(isSelected ? template.category.tintColor : Color.clear, lineWidth: 1.5)
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if isSelected {
                                        selectedTemplateIds.remove(template.id)
                                    } else {
                                        selectedTemplateIds.insert(template.id)
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                }

                // 底部多选批量添加栏
                if !selectedTemplates.isEmpty {
                    HStack(spacing: 12) {
                        Button("清空") {
                            selectedTemplateIds.removeAll()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                        Button {
                            onAddTemplates(selectedTemplates)
                            dismiss()
                        } label: {
                            Label("一键添加已选的 \(selectedTemplates.count) 套计划", systemImage: "plus.circle.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("添加训练计划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func filterChip(title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(isOn ? .bold : .medium))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(isOn ? Color.accentColor : Color(.secondarySystemGroupedBackground), in: Capsule())
                .foregroundStyle(isOn ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private func quickCreateButton(
        title: String,
        icon: String,
        tint: Color,
        category: WorkoutCategory
    ) -> some View {
        Button {
            dismiss()
            onCreateBlank(category)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
