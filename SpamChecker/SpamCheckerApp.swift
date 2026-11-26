import SwiftUI

@main
struct SpamCheckerApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            MainTabs()
                .environmentObject(store)
                .tint(.indigo)
        }
    }
}

struct MainTabs: View {
    var body: some View {
        TabView {
            MailCheckView().tabItem { Label("メール検査", systemImage: "envelope.badge") }
            PhoneCheckView().tabItem { Label("電話検索", systemImage: "phone") }
            HistoryView().tabItem { Label("履歴", systemImage: "clock.arrow.circlepath") }
            SettingsView().tabItem { Label("設定", systemImage: "gearshape") }
        }
    }
}
