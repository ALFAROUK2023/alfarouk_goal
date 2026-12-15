import SwiftUI
import UniformTypeIdentifiers

struct SettingsView:View {
    @EnvironmentObject var store:GoalStore
    @AppStorage("appearance") private var appearance="dark"
    @AppStorage("appLock") private var lock=false
    @State private var resetConfirm=false
    @State private var preview=""
    @State private var importing=false
    @State private var pending:Data?
    @State private var confirm=false
    @State private var restoreConfirm=false
    @State private var exported:URL?
    @State private var password=""
    @State private var encrypt=false
    @State private var busy=false
    var body:some View {
        Form {
            Section("المظهر") {
                Picker("السمة",selection:$appearance) {Text("داكن").tag("dark");Text("فاتح").tag("light");Text("النظام").tag("system")}
            }
            Section("الخصوصية") {NavigationLink("رمز التطبيق"){PINSettingsView()};Toggle("القفل ببصمة الوجه أو رمز الجهاز",isOn:$lock);Text("تُحفظ بياناتك محليًا على هذا الجهاز.").font(.caption)}
            Section("النسخ الاحتياطي ونقل البيانات") {
                SecureField("كلمة مرور النسخة المشفرة",text:$password)
                Toggle("تشفير النسخة المصدرة",isOn:$encrypt)
                Button("استيراد نسخة") {importing=true}.disabled(busy)
                Button("تجهيز نسخة للمشاركة",action:export).disabled(busy || (encrypt && password.count<8))
                if let exported {ShareLink("مشاركة النسخة",item:exported)}
                Button("استعادة نقطة ما قبل الاستيراد") {restoreConfirm=true}.disabled(busy)
                if busy {ProgressView("جارٍ تجهيز البيانات…")}
                Text("لنسخة أندرويد المشفرة أدخل كلمة المرور قبل اختيار الملف. المشاركة تكشف النسخ غير المشفرة لمن تختاره.").font(.caption).foregroundStyle(.secondary)
            }
            Section("التخصيص والتنبيهات") {
                NavigationLink("مركز التنبيهات"){ReminderCenterView()}
                NavigationLink("الأوزان والنقاط والفصل الدراسي"){AdvancedSettingsView()}
            }
            Section("إدارة البيانات"){Button("إعادة ضبط بيانات التطبيق",role:.destructive){resetConfirm=true}}
            Section("التطبيق") {Text("أهداف الفاروق · iOS");Text("نسخة SwiftUI مستقلة · 0.5.1").foregroundStyle(.secondary)}
        }.navigationTitle("الإعدادات")
        .confirmationDialog("حذف بيانات نسخة iOS؟ ستُحفظ نقطة استعادة قبل الحذف.",isPresented:$resetConfirm,titleVisibility:.visible){
            Button("إعادة الضبط",role:.destructive){store.perform{try store.importBackup(JSONEncoder().encode(GoalStore.empty()))}}
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json,.data]) {result in
            do {
                let url=try result.get();let access=url.startAccessingSecurityScopedResource();defer{if access{url.stopAccessingSecurityScopedResource()}}
                let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
                guard size<=50_000_000 else{throw PortError.invalid("الملف كبير جدًا")}
                let input=try Data(contentsOf:url);let pass=password;busy=true
                Task {
                    do {
                        let decoded=try await Task.detached(priority:.userInitiated) {
                            if (try? JSONDecoder().decode(BackupCrypto.Envelope.self,from:input)) != nil {return try BackupCrypto.decrypt(input,password:pass)}
                            return input
                        }.value
                        let incoming=try GoalStore.decode(decoded);preview=BackupTransfer.preview(incoming);pending=decoded;confirm=true
                    }catch{store.error=error.localizedDescription}
                    busy=false;password=""
                }
            }catch{store.error=error.localizedDescription}
        }
        .confirmationDialog("محتويات النسخة\n"+preview,isPresented:$confirm,titleVisibility:.visible) {
            Button("دمج مع البيانات الحالية"){store.perform{if let pending{try store.importBackup(pending,merge:true)}};pending=nil}
            Button("استبدال",role:.destructive){store.perform{if let pending{try store.importBackup(pending)}};pending=nil}
            Button("إلغاء",role:.cancel){pending=nil}
        }
        .confirmationDialog("العودة إلى ما قبل آخر استيراد؟",isPresented:$restoreConfirm,titleVisibility:.visible) {
            Button("استعادة",role:.destructive){store.perform{try store.restore()}}
        }
    }
    private func export() {
        let document=BackupTransfer.sanitized(store.document);let pass=password;let encrypted=encrypt;busy=true
        Task {
            do {
                exported=try await Task.detached(priority:.userInitiated) {
                    var data=try JSONEncoder().encode(document)
                    if encrypted{data=try BackupCrypto.encrypt(data,password:pass)}
                    let dir=URL.temporaryDirectory.appending(path:UUID().uuidString)
                    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
                    let url=dir.appending(path:encrypted ? "alfarouk-goals.afbackup":"alfarouk-goals.json")
                    try data.write(to:url,options:[.atomic,.completeFileProtection]);return url
                }.value
            }catch{store.error=error.localizedDescription}
            busy=false;password=""
        }
    }
}

