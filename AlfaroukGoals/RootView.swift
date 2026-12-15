import SwiftUI
import LocalAuthentication

struct RootView: View {
    @EnvironmentObject var store: GoalStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    @AppStorage("appLock") private var lock = false
    @AppStorage("pinEnabled") private var pinEnabled=false
    @State private var enteredPIN=""
    @State private var route:NotificationRoute?
    @State private var tab=0
    @StateObject private var notifications=NotificationCoordinator.shared
    @State private var unlocked = false
    @State private var authenticating = false
    @State private var authError = ""
    var body: some View {
        ZStack {
            if store.ready && (!(lock || pinEnabled || PINVault.configured) || unlocked) {
                TabView(selection:$tab) {
                    NavigationStack { HubDashboardView() }.tabItem { Label("الرئيسية",systemImage:"square.grid.2x2") }.tag(0)
                    NavigationStack { NativeLearningView() }.tabItem { Label("التعلّم",systemImage:"book.closed") }.tag(1)
                    NavigationStack { UniversityView() }.tabItem { Label("الجامعة",systemImage:"graduationcap") }.tag(2)
                    NavigationStack { QuranCommandView() }.tabItem { Label("القرآن",systemImage:"book") }.tag(3)
                    NavigationStack { UnifiedProgressView() }.tabItem { Label("التقدم",systemImage:"chart.bar.xaxis") }.tag(4)
                }.tint(.primary).toolbar(.hidden,for:.tabBar).safeAreaInset(edge:.bottom,spacing:0){TacticalBar(selection:$tab)}
            } else {
                VStack(spacing:24) {
                    Image(systemName:"lock.shield").font(.system(size:60))
                    Text("أهداف الفاروق").font(.largeTitle.bold())
                    if store.ready {
                        if PINVault.configured {
                            SecureField("رمز التطبيق",text:$enteredPIN).keyboardType(.numberPad).textContentType(.password)
                            Button("فتح بالرمز") {
                                do{unlocked=try PINVault.verify(enteredPIN);authError=unlocked ? "":"رمز غير صحيح";enteredPIN=""}catch{authError=error.localizedDescription}
                            }.buttonStyle(.bordered)
                        }
                        if lock || !PINVault.configured {Button("فتح بمصادقة الجهاز",action:authenticate).buttonStyle(.borderedProminent).disabled(authenticating)}
                        Text(authError).font(.caption)
                    } else { Text("تعذر فتح البيانات المحلية. أعد تشغيل التطبيق للمحاولة مجددًا.") }
                }.padding()
            }
            if phase != .active { Color(uiColor:.systemBackground).ignoresSafeArea().overlay(Image(systemName:"shield.lefthalf.filled").font(.largeTitle)) }
        }
        .background(scheme == .dark ? CyberTheme.darkBackground:CyberTheme.lightBackground).scrollContentBackground(.hidden)
        .onChange(of:phase) { _, value in
            if value == .background { unlocked = false }
            if value == .active {store.prepareQuranToday();NotificationCoordinator.shared.refresh(document:store.document)}
        }
        .sheet(item:$route){route in
            NavigationStack{if route.id.hasPrefix("activity:"){HubActivityDestination(activityID:String(route.id.dropFirst(9)))}else if let record=store.rows("tasks").first(where:{$0.id==route.id}){LinkedRecordWorkspace(record:record,table:"tasks")}}
        }
        .onChange(of:unlocked){_,value in if value{openPending()}}
        .onReceive(notifications.$destination) { value in
            guard let value else{return}
            if ["university","assignment","project","lecture","exam"].contains(value.components(separatedBy:":").first ?? "") {tab=2}
            else if value.hasPrefix("quran") || value=="mushaf" {tab=3}
            else if value=="education" || value=="specialization" {tab=1}
            else{tab=0}
            openPending()
        }
        .alert("تنبيه",isPresented:Binding(get:{store.error != nil},set:{if !$0 {store.error=nil}})) { Button("حسنًا") {store.error=nil} } message: { Text(store.error ?? "") }
    }
    private func openPending(){
        guard (!(lock || pinEnabled || PINVault.configured) || unlocked),let destination=notifications.destination else{return}
        if destination.hasPrefix("activity:"){route=NotificationRoute(id:destination);notifications.destination=nil;return}
        guard destination.hasPrefix("task:") else{return}
        route=NotificationRoute(id:String(destination.dropFirst(5)));notifications.destination=nil
    }
    private func authenticate() {
        authenticating = true
        let context = LAContext()
        context.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"فتح أهداف الفاروق") { success,error in
            DispatchQueue.main.async { unlocked=success; authenticating=false; authError=error?.localizedDescription ?? "" }
        }
    }
}
struct Metric: View {
    let title: String; let value: String; let symbol: String
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Image(systemName:symbol).foregroundStyle(.secondary)
            Text(value).font(.system(.title,design:.rounded).bold())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,alignment:.leading).padding().background(.quaternary,in:RoundedRectangle(cornerRadius:20))
    }
}


struct NotificationRoute:Identifiable {let id:String}
