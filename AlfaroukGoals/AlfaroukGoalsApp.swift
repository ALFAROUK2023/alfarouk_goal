import SwiftUI

@main struct AlfaroukGoalsApp: App {
    @StateObject private var store = GoalStore()
    @AppStorage("appearance") private var appearance = "dark"
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store)
                .font(.custom("IBMPlexSansArabic-Regular",size:16,relativeTo:.body))
                .environment(\.layoutDirection,.rightToLeft)
                .environment(\.locale,Locale(identifier:"ar"))
                .preferredColorScheme(appearance == "system" ? nil : (appearance == "dark" ? .dark : .light))
        }
    }
}
