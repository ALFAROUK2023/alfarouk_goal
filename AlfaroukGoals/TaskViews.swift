import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var store: GoalStore
    @State private var day = Date()
    var today: [Record] { store.rows("tasks").filter { $0.text("scheduledDate") == Dates.day(day) && !$0.text("sourceType").hasPrefix("club") } }
    var score: ProgressScore { ProgressScore(today) }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:22) {
                Text("كل إنجاز يبدأ بخطوة").font(.title.bold())
                DatePicker("يومك",selection:$day,displayedComponents:.date)
                HStack { Metric(title:"الإنجاز",value:"\(Int(score.percentage))٪",symbol:"scope"); Metric(title:"مكتملة",value:"\(score.completed) / \(score.planned)",symbol:"checkmark.seal") }
                SwiftUI.ProgressView(value:score.percentage,total:100).tint(.primary)
                NavigationLink { RecordListView(table:"tasks",title:"المهام",date:Dates.day(day)) } label: { Label("خطط يومك وإدارة المهام",systemImage:"plus.circle.fill").font(.headline) }
                if today.isEmpty { ContentUnavailableView("يوم جديد",systemImage:"sun.max",description:Text("أضف مهمة وابدأ بخطوة صغيرة")) }
                ForEach(today) { r in TaskRow(record:r,table:"tasks") }
                NavigationLink("التقويم والجدول") { RecordListView(table:"tasks",title:"الجدول") }
                NavigationLink("المقارنة بين الفترات") { PeriodComparisonView() }
            }.padding()
        }.navigationTitle("أهداف الفاروق")
        .toolbar { NavigationLink { SettingsView() } label: { Image(systemName:"gearshape") } }
    }
}
struct TaskRow: View {
    @EnvironmentObject var store: GoalStore
    let record: Record; let table: String
    var body: some View {
        HStack(spacing:14) {
            if ["tasks","lectures","assignments","projects","quran_records"].contains(table) {
            Button { store.perform { try store.toggle(record,table:table) } } label: {
                Image(systemName:record.complete ? "checkmark.circle.fill" : "circle").font(.title2)
            }.buttonStyle(.plain).accessibilityLabel(record.complete ? "إلغاء الإنجاز" : "إكمال")
            }
            NavigationLink { LinkedRecordWorkspace(record:record,table:table) } label: {
                VStack(alignment:.leading,spacing:5) {
                    Text(record.title).strikethrough(record.complete)
                    Text([record.text("category"),record.text("scheduledDate"),record.text("startTime")].filter{!$0.isEmpty}.joined(separator:" · ")).font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.buttonStyle(.plain)
        }.padding().background(.quaternary,in:RoundedRectangle(cornerRadius:16))
    }
}
struct RecordListView: View {
    @EnvironmentObject var store: GoalStore
    let table: String; let title: String
    var date: String? = nil
    @State private var search = ""
    @State private var filter = 0
    @State private var adding = false
    var readOnly:Bool {["activity_logs","achievements","reward_ledger"].contains(table)}
    var records: [Record] {
        store.rows(table).filter {
            !(table=="tasks" && $0.text("sourceType").hasPrefix("club")) && (date == nil || $0.text("scheduledDate") == date) &&
            (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)) &&
            (filter == 0 || (filter == 1 ? !$0.complete : $0.complete))
        }.sorted { $0.text("scheduledDate") < $1.text("scheduledDate") }
    }
    var body: some View {
        List {
            Picker("الحالة",selection:$filter) { Text("الكل").tag(0);Text("جارية").tag(1);Text("مكتملة").tag(2) }.pickerStyle(.segmented)
            if records.isEmpty { ContentUnavailableView("لا توجد سجلات",systemImage:"tray",description:Text("اضغط + للإضافة")) }
            ForEach(records) { record in TaskRow(record:record,table:table).listRowSeparator(.hidden).deleteDisabled(readOnly) }
            .onDelete { indices in
                let removing = indices.map { records[$0] }
                store.perform { for record in removing { try store.remove(record,table:table) } }
            }
        }.listStyle(.plain).searchable(text:$search,prompt:"بحث")
        .navigationTitle(title).toolbar { if !readOnly {Button { adding=true } label: { Image(systemName:"plus") }} }
        .sheet(isPresented:$adding) { NavigationStack { RecordEditor(table:table,initialDate:date) } }
    }
}
struct RecordEditor: View {
    @EnvironmentObject var store: GoalStore
    @Environment(\.dismiss) private var dismiss
    let table: String
    var existing: Record? = nil
    var initialDate: String? = nil
    var initialCourseID: String? = nil
    @State private var title = ""
    @State private var notes = ""
    @State private var date = Date()
    @State private var category = "الدراسة"
    @State private var priority = "medium"
    @State private var weight = 2
    @State private var duration = 30
    @State private var course = ""
    @State private var code = ""
    @State private var instructor = ""
    @State private var room = ""
    @State private var fromPage = 1
    @State private var toPage = 1
    @State private var quranType = "memorization"
    @State private var reminder = false
    @State private var reminderDate = Date().addingTimeInterval(3600)
    var body: some View {
        Form {
            Section("التفاصيل") {
                TextField("العنوان",text:$title).accessibilityIdentifier("task-title")
                TextField("ملاحظات",text:$notes,axis:.vertical).lineLimit(3...8)
                DatePicker("التاريخ",selection:$date,displayedComponents:.date)
            }
            if table == "tasks" {
                Section("التخطيط") {
                    Picker("التصنيف",selection:$category) { ForEach(["الدراسة","المهام الشخصية","الروتين اليومي"],id:\.self) { Text($0) } }
                    Picker("الأولوية",selection:$priority) { Text("منخفضة").tag("low");Text("متوسطة").tag("medium");Text("عالية").tag("high") }
                    Stepper("الوزن: \(weight)",value:$weight,in:1...10)
                    Stepper("المدة: \(duration) دقيقة",value:$duration,in:5...720,step:5)
                }
            }
            if table == "courses" {
                Section("المقرر") { TextField("الرمز",text:$code); TextField("المحاضر",text:$instructor);TextField("القاعة",text:$room) }
            }
            if ["lectures","assignments","projects"].contains(table) {
                Picker("المقرر",selection:$course) { Text("بدون مقرر").tag(""); ForEach(store.rows("courses")) { Text($0.title).tag($0.id) } }
            }
            if table == "quran_records" {
                Picker("النوع",selection:$quranType) { Text("حفظ").tag("memorization");Text("مراجعة").tag("revision");Text("تلاوة").tag("recitation") }
                Stepper("من صفحة \(fromPage)",value:$fromPage,in:1...604)
                Stepper("إلى صفحة \(toPage)",value:$toPage,in:fromPage...604)
            }
            Section("التنبيه") { Toggle("تذكير محلي",isOn:$reminder);if reminder { DatePicker("الموعد",selection:$reminderDate,in:Date()...) } }
            Section { Button("حفظ",action:save).disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).accessibilityIdentifier("save-record") }
        }.navigationTitle(existing == nil ? "إضافة" : "تعديل")
        .toolbar { if existing == nil { Button("إلغاء") { dismiss() } } }
        .onAppear(perform:load).onChange(of:fromPage) { _,v in toPage=max(v,toPage) }
    }
    private func load() {
        if existing == nil {course=initialCourseID ?? ""}
        date=Dates.parse(existing?.dateKey ?? initialDate ?? Dates.day())
        guard let r=existing else { return }
        title=r.title;notes=r.text("notes");category=r.text("category").isEmpty ? "الدراسة" : r.text("category")
        priority=r.text("priority").isEmpty ? "medium" : r.text("priority");weight=max(1,r.number("weight"));duration=max(5,r.number("durationMinutes"))
        course=r.text("courseId");code=r.text("code");instructor=r.text("instructor");room=r.text("room")
        fromPage=max(1,min(604,r.number("fromPage")));toPage=max(fromPage,min(604,r.number("toPage")))
        quranType=r.text("type").isEmpty ? "memorization" : r.text("type")
    }
    private func save() {
        var r=existing ?? EntityDefaults.record(table:table,day:Dates.day(date))
        r.fields["title"] = .string(title.trimmingCharacters(in:.whitespacesAndNewlines))
        if reminder {r.fields["iosReminderAt"] = .string(DomainEngine.iso(reminderDate))}
        r.fields["notes"] = .string(notes);r.fields["scheduledDate"] = .string(Dates.day(date))
        if table == "tasks" {
            r.fields["category"] = .string(category);r.fields["priority"] = .string(priority)
            r.fields["weight"] = .number(Double(weight));r.fields["durationMinutes"] = .number(Double(duration))
            if existing == nil { r.fields["sourceType"] = .string("manual");r.fields["points"] = .number(20) }
        }
        if table == "courses" { r.fields["code"] = .string(code);r.fields["instructor"] = .string(instructor);r.fields["room"] = .string(room) }
        r.fields["courseId"] = .string(course)
        if ["assignments","projects"].contains(table) {
            r.fields["deadline"] = .string(DomainEngine.iso(date))
            if existing==nil {r.fields["status"] = .string("notStarted")}
        }
        if table == "quran_records" {
            r.fields["type"] = .string(quranType);r.fields["fromPage"] = .number(Double(fromPage));r.fields["toPage"] = .number(Double(toPage));r.fields["pageCount"] = .number(Double(toPage-fromPage+1))
        }
        do {
            let conflicts=DomainEngine.conflicts(r,with:store.rows("tasks").filter{!$0.isLinked}+store.rows("lectures"))
            if !conflicts.isEmpty {throw PortError.invalid("الوقت يتعارض مع: "+conflicts.map(\.title).joined(separator:"، "))}
            try store.upsert(r,table:table)
            if table=="courses",existing==nil,let termID=store.academic.activeTermID {
                store.updateAcademic{state in
                    if let i=state.terms.firstIndex(where:{$0.id==termID && $0.closedAt==nil}),!state.terms[i].courseIDs.contains(r.id){state.terms[i].courseIDs.append(r.id)}
                }
            }
            if reminder { Reminders.schedule(id:r.id,title:r.title,date:reminderDate) { message in if let message { store.error=message } } }
            dismiss()
        } catch { store.error=error.localizedDescription }
    }
}
