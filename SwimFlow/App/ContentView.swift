import SwiftUI

enum AppTab: Hashable {
    case plans
    case schedule
    case history
}

struct ContentView: View {
    @EnvironmentObject private var planStore: PlanStore
    @State private var selectedTab: AppTab = .plans

    var body: some View {
        TabView(selection: $selectedTab) {
            PlansView(selectedTab: $selectedTab)
                .tabItem {
                    Label("计划", systemImage: "figure.pool.swim")
                }
                .tag(AppTab.plans)

            ScheduleView()
                .tabItem {
                    Label("排期", systemImage: "calendar.badge.clock")
                }
                .tag(AppTab.schedule)

            HistoryView()
                .tabItem {
                    Label("复盘", systemImage: "sparkles")
                }
                .tag(AppTab.history)
        }
        .tint(Color.accentColor)
        .fullScreenCover(isPresented: Binding(
            get: { !planStore.hasCompletedOnboarding },
            set: { newValue in
                if !newValue && !planStore.hasCompletedOnboarding {
                    planStore.markOnboardingSkipped()
                }
            }
        )) {
            OnboardingView(isRerun: false)
        }
    }
}
