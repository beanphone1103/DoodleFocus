import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            TaskListView()
                .tabItem {
                    Label("待辦", systemImage: "checklist")
                }

            FocusTimerView()
                .tabItem {
                    Label("專注", systemImage: "timer")
                }

            DailyMissionView()
                .tabItem {
                    Label("每日", systemImage: "star.circle")
                }

            PetView()
                .tabItem {
                    Label("夥伴", systemImage: "pawprint")
                }
        }
    }
}
