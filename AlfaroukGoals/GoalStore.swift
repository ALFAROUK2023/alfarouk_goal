import Foundation
import Combine
import UserNotifications

@MainActor final class GoalStore: ObservableObject {
    @Published private(set) var document: [String: JSONValue] = [:]
    @Published var error: String?
    @Published private(set) var ready = false
    private let file: URL
    static let tables: [String] = ["tasks", "courses", "lectures", "lecture_schedules", "assignments", "projects", "daily_snapshots", "reward_ledger", "achievements", "app_settings", "quran_records", "activity_logs", "club_plans", "club_plan_days", "club_exercises", "club_workout_sessions", "club_session_exercises", "club_exercise_sets", "club_nutrition_targets", "club_food_items", "club_food_logs", "club_body_measurements", "club_fitness_goals", "club_personal_records", "club_supplements", "club_supplement_intakes"]
    init(file: URL? = nil) {
        self.file = file ?? URL.applicationSupportDirectory.appending(path: "AlfaroukGoals/state.json")
        do {
            if FileManager.default.fileExists(atPath: self.file.path) {
                document = try Self.decode(Data(contentsOf: self.file))
            } else { document = Self.empty() }
            ready = true
            document=DomainEngine.normalize(document)
        } catch { self.error = "تعذر فتح البيانات: \(error.localizedDescription)" }
    }
    static func empty() -> [String: JSONValue] {
        var d: [String: JSONValue] = ["appId": .string("com.alfarouk.goals"),"version": .string("2.0")]
        for t in tables { d[t] = .array([]) }; return d
    }
    static func decode(_ data: Data) throws -> [String: JSONValue] {
        guard data.count <= 50_000_000 else { throw PortError.invalid("الملف أكبر من الحد المسموح") }
        let d = try JSONDecoder().decode([String: JSONValue].self,from: data)
        guard d["appId"]?.string == "com.alfarouk.goals", ["1.0","2.0"].contains(d["version"]?.string ?? "") else {
            throw PortError.invalid("صيغة نسخة أهداف الفاروق غير مدعومة؛ اختر JSON غير مشفر")
        }
        for t in tables {
            guard let value = d[t] else { continue }
            guard case .array(let rows) = value else { throw PortError.invalid("جدول غير صالح: \(t)") }
            var ids = Set<String>()
            for row in rows {
                guard case .object(let f) = row else { throw PortError.invalid("سجل غير صالح") }
                try BackupValidation.validate(f,table:t)
                let key = BackupTransfer.primaryKey(t)
                let id = f[key]?.string ?? f["dateStr"]?.string ?? ""
                guard !id.isEmpty, ids.insert(id).inserted else { throw PortError.invalid("معرّفات مفقودة أو مكررة: \(t)") }
            }
        }
        guard d["tasks"] != nil else { throw PortError.invalid("جدول المهام مفقود") }
        return d
    }
    func rows(_ table: String) -> [Record] {
        DomainEngine.records(document,table)
    }
    func commit(_ proposed: [String: JSONValue]) throws {
        let next=DomainEngine.normalize(proposed)
        guard ready else { throw PortError.invalid("البيانات لم تفتح؛ أعد تشغيل التطبيق بعد معالجة الخطأ") }
        let fm = FileManager.default
        try fm.createDirectory(at: file.deletingLastPathComponent(),withIntermediateDirectories:true)
        var directory=file.deletingLastPathComponent()
        var values=URLResourceValues();values.isExcludedFromBackup=true;try directory.setResourceValues(values)
        let data = try JSONEncoder().encode(next)
        try data.write(to:file,options:[.atomic,.completeFileProtection])
        document = next
        NotificationCoordinator.shared.refresh(document:next)
    }
    func upsert(_ record: Record, table: String) throws {
        if table=="tasks",!record.isLinked,["daily","weekly","weekdays"].contains(record.text("recurrenceType")),(record.text("recurrenceSeriesId").isEmpty || record.text("recurrenceSeriesId")==record.id) {
            let through=DomainEngine.instant(record.text("iosRepeatThrough")) ?? DomainEngine.calendar.date(byAdding:.day,value:30,to:Date()) ?? Date()
            try commit(RecurrenceEngine.save(record,in:document,through:through));return
        }
        var values = rows(table); if let i = values.firstIndex(where: {$0.id == record.id}) { values[i] = record } else { values.append(record) }
        var next = document; next[table] = .array(values.map { .object(StorageSchema.write($0,table:table)) }); try commit(next)
    }
    func restore() throws {
        let url=file.deletingLastPathComponent().appending(path:"before-import.json")
        let next=try Self.decode(Data(contentsOf:url));try commit(next)
    }
    func writePreference(_ key:String,value:String) throws {
        var settings=rows("app_settings").map(\.fields)
        if let index=settings.firstIndex(where: {$0["key"]?.string==key}) {settings[index]["value"] = .string(value)}
        else {settings.append(["key":.string(key),"value":.string(value)])}
        var next=document;next["app_settings"] = .array(settings.map{.object($0)});try commit(next)
    }
    func remove(_ record: Record, table: String) throws {
        var next = document
        next[table] = .array(rows(table).filter { $0.id != record.id }.map { .object(StorageSchema.write($0,table:table)) })
        if table != "tasks" {
            let kinds:[String:String] = ["assignments":"university_assignment","projects":"university_project","lectures":"university_lecture","lecture_schedules":"university_lecture"]
            let linked=rows("tasks").filter { task in
                let matches=task.text("sourceId")==record.id && (task.text("sourceType")==kinds[table] || (table=="quran_records" && task.text("sourceType").hasPrefix("quran_")))
                return !matches
            }
            next["tasks"] = .array(linked.map{.object($0.fields)})
        }
        try commit(next)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:["goals:"+record.id])
    }
    func toggle(_ record: Record, table: String) throws {
        let next=try DomainEngine.complete(document,record:record,table:table,done:!record.complete)
        try commit(next)
    }

    func importBackup(_ data: Data, merge:Bool=false) throws {
        let incoming = try Self.decode(data)
        let next=merge ? BackupTransfer.merge(current:document,incoming:incoming):BackupTransfer.sanitized(incoming)
        // Preserve complete raw tables, including historical fitness data and unknown fields.
        let rollback = file.deletingLastPathComponent().appending(path:"before-import.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(document).write(to:rollback,options:[.atomic,.completeFileProtection])
        try commit(next)
    }
    func export() throws -> URL {
        let dir = URL.temporaryDirectory.appending(path:UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        let url = dir.appending(path:"alfarouk-goals-ios.json")
        try JSONEncoder().encode(document).write(to:url,options:[.atomic,.completeFileProtection]); return url
    }
    func perform(_ action: () throws -> Void) { do { try action() } catch { self.error = error.localizedDescription } }
}
