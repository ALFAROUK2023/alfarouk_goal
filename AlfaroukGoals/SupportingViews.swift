import SwiftUI

struct LinkedRecordWorkspace:View {
    @EnvironmentObject var store:GoalStore
    let record:Record;let table:String
    var sourceTable:String {
        let type=record.text("sourceType")
        if table != "tasks" || !record.isLinked{return table}
        return type.hasPrefix("quran_") ? "quran_records":(type=="university_assignment" ? "assignments":(type=="university_project" ? "projects":"lectures"))
    }
    var source:Record? {
        if sourceTable==table{return record}
        if sourceTable=="lectures" {return DomainEngine.occurrences(on:Dates.parse(record.dateKey),document:store.document).first{"lecture_\($0.text("scheduleId").isEmpty ? $0.id:$0.text("scheduleId"))_\($0.dateKey)"==record.id}}
        return store.rows(sourceTable).first{$0.id==record.text("sourceId")}
    }
    var body:some View {
        if ["activity_logs","achievements","reward_ledger"].contains(table) {
            Form {
                Text(record.title).font(.title2.bold())
                Text(record.text("descriptionAr"));Text(record.text("details"))
                if table=="achievements"{Label(record.flag("isUnlocked") ? "مفتوح":"مقفل",systemImage:record.flag("isUnlocked") ? "checkmark.seal":"lock")}
                Text(record.text("timestamp"))
            }.navigationTitle(record.title)
        }
        else if let source {
            if sourceTable=="lectures"{LecturePreparationView(lecture:source)}
            else if ["assignments","projects"].contains(sourceTable){AcademicWorkView(record:source,table:sourceTable)}
            else if sourceTable=="quran_records"{QuranPracticeView(recordID:source.id)}
            else if sourceTable=="courses"{AcademicCourseView(course:source)}
            else{EntityWorkspace(initial:source,table:sourceTable)}
        }
        else{ContentUnavailableView("تعذر العثور على المصدر",systemImage:"link")}
    }
}
struct AdvancedSettingsView:View {
    @EnvironmentObject var store:GoalStore
    func integer(_ key:String,default value:Int)->Binding<Int>{Binding(get:{Int(DomainEngine.preference(store.document,key:key)) ?? value},set:{v in store.perform{try store.writePreference(key,value:String(v))}})}
    func flag(_ key:String,default value:Bool)->Binding<Bool>{Binding(get:{let raw=DomainEngine.preference(store.document,key:key);return raw.isEmpty ? value:["1","true"].contains(raw)},set:{v in store.perform{try store.writePreference(key,value:v ? "1":"0")}})}
    func date(_ key:String)->Binding<Date>{Binding(get:{Dates.parse(DomainEngine.preference(store.document,key:key))},set:{v in store.perform{try store.writePreference(key,value:Dates.day(v))}})}
    var body:some View {
        Form{
            Section("الفصل الدراسي"){
                Toggle("التقيد بحدود الفصل",isOn:flag("isSemesterBound",default:false))
                DatePicker("بداية الفصل",selection:date("semesterStartDate"),displayedComponents:.date)
                DatePicker("نهاية الفصل",selection:date("semesterEndDate"),displayedComponents:.date)
            }
            Section("الأهداف"){
                Stepper("هدف المهام: \(integer("dailyTargetTasks",default:5).wrappedValue)",value:integer("dailyTargetTasks",default:5),in:1...100)
                Stepper("هدف النقاط: \(integer("dailyTargetPoints",default:100).wrappedValue)",value:integer("dailyTargetPoints",default:100),in:1...10000,step:10)
            }
            Section("الأوزان"){
                setting("مهمة صغيرة","weightSmall",1);setting("مهمة عادية","weightStandard",2);setting("المحاضرة","weightLecture",2);setting("التكليف","weightAssignment",2);setting("المشروع","weightMajorProject",3)
            }
            Section("النقاط"){
                setting("مهمة صغيرة","pointsSmall",10,range:0...1000);setting("مهمة عادية","pointsStandard",20,range:0...1000);setting("المحاضرة","pointsLecture",20,range:0...1000);setting("التكليف","pointsAssignment",35,range:0...1000);setting("المشروع","pointsMajorProject",50,range:0...1000)
            }
            Section("التنبيهات"){
                Toggle("تفعيل التنبيهات",isOn:flag("notificationsEnabled",default:true))
                setting("قبل المهمة بالدقائق","defaultReminderLeadMinutes",15,range:0...1440)
                setting("قبل المحاضرة بالدقائق","lectureReminderLeadMinutes",15,range:0...1440)
                setting("قبل التكليف بالساعات","assignmentReminderLeadHours",24,range:0...168)
            }
        }.navigationTitle("تخصيص النظام")
    }
    func setting(_ label:String,_ key:String,_ initial:Int,range:ClosedRange<Int>=1...20)->some View{
        Stepper("\(label): \(integer(key,default:initial).wrappedValue)",value:integer(key,default:initial),in:range)
    }
}
struct ModuleReportsView:View {
    @EnvironmentObject var store:GoalStore
    @State private var from=Date()
    @State private var through=Date()
    @State private var module="university"
    @State private var report:URL?
    var body:some View {
        Form {
            Picker("التقرير",selection:$module){Text("الجامعة").tag("university");Text("القرآن").tag("quran");Text("التعلم").tag("learning")}
            DatePicker("من",selection:$from,displayedComponents:.date)
            DatePicker("إلى",selection:$through,in:from...,displayedComponents:.date)
            Button("توليد PDF"){
                store.perform{
                    let tables=module=="university" ? ["lectures","assignments","projects"]:(module=="quran" ? ["quran_records"]:[])
                    var records=tables.flatMap{store.rows($0)}.filter{$0.dateKey>=Dates.day(from) && $0.dateKey<=Dates.day(through)}
                    if module=="learning"{records=store.learning.at([.field("items")]).elements.compactMap{if case .object(let f)=$0{return Record(fields:f)};return nil}}
                    report=try ReportService.weekly(tasks:records,title:module=="university" ? "أهداف الفاروق — التقرير الجامعي":(module=="quran" ? "أهداف الفاروق — تقرير القرآن":"أهداف الفاروق — تقرير التعلم"))
                }
            }
            if let report{ShareLink("مشاركة PDF",item:report)}
        }.navigationTitle("التقارير")
    }
}
struct QuranSessionFields:View {
    @EnvironmentObject var store:GoalStore
    let record:Record
    var current:Record{store.rows("quran_records").first{$0.id==record.id} ?? record}
    func string(_ key:String)->Binding<String>{Binding(get:{current.text(key)},set:{v in save{$0.fields[key] = .string(v)}})}
    func integer(_ key:String)->Binding<Int>{Binding(get:{current.number(key)},set:{v in save{$0.fields[key] = .number(Double(v))}})}
    func save(_ change:(inout Record)->Void){var next=current;change(&next);store.perform{try store.upsert(next,table:"quran_records")}}
    var body:some View {
        Section("السورة والتقييم") {
            Picker("السورة",selection:integer("surahNumber")){Text("حسب الصفحات").tag(0);ForEach(1...114,id:\.self){Text(surahName($0)).tag($0)}}
            Picker("إلى سورة",selection:integer("endSurahNumber")){Text("نفس السورة").tag(0);ForEach(max(1,min(114,current.number("surahNumber")))...114,id:\.self){Text(surahName($0)).tag($0)}}
            Stepper("من آية \(current.number("fromAyah"))",value:integer("fromAyah"),in:1...286)
            Stepper("إلى آية \(current.number("toAyah"))",value:integer("toAyah"),in:max(1,min(286,current.number("fromAyah")))...286)
            Picker("نتيجة التسميع",selection:string("result")){Text("لم يُقيّم").tag("");Text("متقن").tag("متقن");Text("يحتاج مراجعة").tag("يحتاج مراجعة");Text("ضعيف").tag("ضعيف")}
            Toggle("المراجعة تؤكد الحفظ السابق",isOn:Binding(get:{current.flag("confirmsMemorization")},set:{v in save{$0.fields["confirmsMemorization"] = .number(v ? 1:0)}}))
            DatePicker("تذكير بالمراجعة",selection:Binding(get:{DomainEngine.instant(current.text("reviewReminderAt")) ?? Date().addingTimeInterval(86400)},set:{v in save{$0.fields["reviewReminderAt"] = .string(DomainEngine.iso(v))}}))
        }.onChange(of:current.number("surahNumber")){_,n in if n>0{save{$0.fields["surahName"] = .string(surahName(n))}}}
    }
}
