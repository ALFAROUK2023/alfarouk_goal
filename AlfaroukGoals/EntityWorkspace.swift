import SwiftUI

enum EntityDefaults {
    static func record(table:String,day:String=Dates.day())->Record {
        let now=DomainEngine.iso(Date())
        var fields:[String:JSONValue]=["id":.string(UUID().uuidString),"title":.string(""),"description":.string(""),"notes":.string(""),"createdAt":.string(now),"updatedAt":.string(now),"scheduledDate":.string(day),"status":.string("scheduled"),"isCompleted":.number(0),"completedAt":.null]
        for key in ["courseId","lectureId","room","instructor","code","colorHex","absenceExcuse"]{fields[key] = .string("")}
        fields["priority"] = .string("medium");fields["durationMinutes"] = .number(table=="lectures" || table=="lecture_schedules" ? 90:30)
        fields["reminderLeadMinutes"] = .null
        fields["startTime"] = table=="lectures" || table=="lecture_schedules" ? .string("08:00"):.null
        fields["preparationChecklist"] = .string("[]");fields["isArchived"] = .number(0)
        fields["weight"] = .number(2);fields["points"] = .number(table=="assignments" ? 35:(table=="projects" ? 50:20))
        fields["subtasks"] = .string("[]");fields["recurrenceType"] = .string("none");fields["recurrenceDays"] = .string("[]")
        fields["sourceType"] = .string("manual");fields["recurrenceSeriesId"] = .null
        fields["deadline"] = .string(now);fields["progressPercentage"] = .number(0)
        fields["manualProgressPercentage"] = .number(0);fields["isMilestoneProgressMode"] = .number(1);fields["milestones"] = .string("[]")
        fields["dayOfWeek"] = .number(Double(DomainEngine.weekday(Date())))
        return Record(fields:fields)
    }
}

struct EntityWorkspace:View {
    @EnvironmentObject var store:GoalStore
    let initial:Record;let table:String
    @State private var focus=false
    @State private var edit=false
    @State private var newItem=""
    @State private var newMilestone=""
    var current:Record {store.rows(table).first{$0.id==initial.id} ?? initial}
    func string(_ key:String)->Binding<String> {
        Binding(get:{current.text(key)},set:{value in
            if key=="status" {
                store.perform{
                    let done=["completed","submitted"].contains(value)
                    var next=store.document
                    if done || current.complete{next=try DomainEngine.complete(next,record:current,table:table,done:done)}
                    guard var record=DomainEngine.records(next,table).first(where:{$0.id==current.id}) else{throw PortError.invalid("السجل لم يعد موجودًا")}
                    record.fields["status"] = .string(value)
                    DomainEngine.put(record,table:table,in:&next);try store.commit(next)
                }
            }else{save{
                $0.fields[key] = .string(value)
            }}
        })
    }
    func integer(_ key:String)->Binding<Int> {
        Binding(get:{current.number(key)},set:{value in save{$0.fields[key] = .number(Double(value))}})
    }
    func flag(_ key:String)->Binding<Bool> {
        Binding(get:{current.flag(key)},set:{value in save{$0.fields[key] = .number(value ? 1:0)}})
    }
    func date(_ key:String)->Binding<Date> {
        Binding(get:{DomainEngine.instant(current.text(key)) ?? Date()},set:{value in save{$0.fields[key] = .string(DomainEngine.iso(value))}})
    }
    func save(_ change:(inout Record)->Void) {
        var record=current;change(&record);store.perform{try store.upsert(record,table:table)}
    }
    var body:some View {
        Form {
            Section {
                Text(current.title).font(.title2.bold())
                if !current.text("description").isEmpty{Text(current.text("description"))}
                Button("تعديل البيانات الأساسية"){edit=true}
                if ["tasks","assignments","projects","quran_records","lectures"].contains(table){
                    Button(current.complete ? "إلغاء الإنجاز":"تسجيل الإنجاز") {store.perform{try store.toggle(current,table:table)}}
                }
            }
            if table=="tasks"{taskSections}
            if table=="quran_records"{QuranSessionFields(record:current)}
            if ["lectures","lecture_schedules"].contains(table){lectureSections}
            if ["assignments","projects"].contains(table){academicSections}
            if table=="courses"{Section("إدارة المقرر"){Toggle("مؤرشف",isOn:flag("isArchived"));NavigationLink("الدرجات والاختبارات"){StudyPlannerView(courseId:current.id)}}}
            Section("الملاحظات"){TextField("ملاحظات",text:string("notes"),axis:.vertical).lineLimit(3...10)}
        }.navigationTitle(current.title)
        .sheet(isPresented:$edit){NavigationStack{RecordEditor(table:table,existing:current)}}
        .sheet(isPresented:$focus){NavigationStack{HubSessionView()}}
    }
    @ViewBuilder private var taskSections:some View {
        Section("الوقت والحالة") {
            TextField("بداية HH:mm",text:string("startTime")).keyboardType(.numbersAndPunctuation)
            TextField("نهاية HH:mm",text:string("endTime")).keyboardType(.numbersAndPunctuation)
            Picker("الحالة",selection:string("status")) {
                ForEach(["scheduled","dueNow","inProgress","completed","overdue","skipped","cancelled"],id:\.self){Text(statusLabel($0)).tag($0)}
            }
            Button("جلسة تركيز"){
                if let activity=store.hubActivity("task:"+current.id){store.startHubSession(activity);focus=store.lifeHub.active?.activityID==activity.id}
            }
        }
        if !current.isLinked {
            Section("التكرار") {
                Picker("التكرار",selection:string("recurrenceType")) {
                    Text("بدون").tag("none");Text("يوميًا").tag("daily");Text("الأحد–الخميس").tag("weekdays");Text("أسبوعيًا").tag("weekly")
                }
                DatePicker("تكرار حتى",selection:date("iosRepeatThrough"),in:Dates.parse(current.dateKey)...,displayedComponents:.date)
                if current.text("recurrenceType")=="weekly" {
                    ForEach([6,7,1,2,3,4,5],id:\.self){day in
                        Toggle(weekdayName(day),isOn:Binding(get:{(current.fields["recurrenceDays"]?.decoded.elements ?? []).contains(.number(Double(day)))},set:{included in
                            var days=current.fields["recurrenceDays"]?.decoded.elements ?? []
                            days.removeAll{$0.integer==day};if included{days.append(.number(Double(day)))}
                            save{$0.fields["recurrenceDays"] = .encodedString(.array(days))}
                        }))
                    }
                }
            }
        }
        Section("المهام الفرعية") {
            let subtasks=current.fields["subtasks"]?.decoded.elements ?? []
            ForEach(Array(subtasks.enumerated()),id:\.offset){index,item in
                Toggle(item.at([.field("title")]).string,isOn:Binding(get:{item.at([.field("isCompleted")]).flag},set:{done in
                    var next=subtasks;next[index]=item.replacing([.field("isCompleted")],with:.bool(done));save{$0.fields["subtasks"] = .encodedString(.array(next))}
                }))
            }.onDelete{indices in save{$0.fields["subtasks"] = .encodedString(.array(subtasks.enumerated().filter{!indices.contains($0.offset)}.map(\.element)))}}
            HStack{TextField("مهمة فرعية",text:$newItem);Button("إضافة"){
                guard !newItem.trimmingCharacters(in:.whitespaces).isEmpty else{return}
                let item:JSONValue = .object(["id":.string(UUID().uuidString),"title":.string(newItem),"isCompleted":.bool(false)])
                save{$0.fields["subtasks"] = .encodedString(.array(subtasks+[item]))};newItem=""
            }}
        }
    }
    @ViewBuilder private var lectureSections:some View {
        Section("المحاضرة") {
            TextField("البداية HH:mm",text:string("startTime"))
            Stepper("المدة: \(current.number("durationMinutes")) دقيقة",value:integer("durationMinutes"),in:5...720,step:5)
            TextField("القاعة",text:string("room"));TextField("المحاضر",text:string("instructor"))
            if table=="lecture_schedules" {
                Picker("اليوم",selection:integer("dayOfWeek")){ForEach([6,7,1,2,3,4,5],id:\.self){Text(weekdayName($0)).tag($0)}}
                DatePicker("يسري من",selection:date("effectiveFrom"))
            }else{
                LabeledContent("الحضور",value:attendanceLabel(current.attendance(at:Date())))
                TextField("عذر الغياب",text:string("absenceExcuse"))
                Button("إلغاء محاضرة هذا اليوم",role:.destructive){save{$0.fields["notes"] = .string("__CANCELLED__")}}
            }
            TextField("قائمة التحضير (عنصر لكل سطر)",text:Binding(get:{(current.fields["preparationChecklist"]?.decoded.elements ?? []).map(\.string).joined(separator:"\n")},set:{value in save{$0.fields["preparationChecklist"] = .encodedString(.array(value.split(separator:"\n").map{.string(String($0))}))}}),axis:.vertical)
        }
    }
    @ViewBuilder private var academicSections:some View {
        Section("التسليم والتقدم") {
            DatePicker("الموعد النهائي",selection:date("deadline"))
            Picker("الحالة",selection:string("status")) {
                ForEach(["notStarted","inProgress","completed","submitted","overdue"],id:\.self){Text(statusLabel($0)).tag($0)}
            }
            if table=="projects" {Toggle("احتساب التقدم من المراحل",isOn:flag("isMilestoneProgressMode"))}
            if table=="assignments" || !current.flag("isMilestoneProgressMode") {
                Stepper("التقدم: \(current.number(table=="projects" ? "manualProgressPercentage":"progressPercentage"))٪",value:integer(table=="projects" ? "manualProgressPercentage":"progressPercentage"),in:0...100,step:5)
            }
            ProgressView(value:min(100,max(0,current.effectiveProgress)),total:100)
        }
        if table=="projects" {
            Section("المراحل") {
                ForEach(current.milestones){milestone in
                    Toggle(milestone.title,isOn:Binding(get:{milestone.flag("isCompleted")},set:{done in
                        var all=current.milestones
                        guard let i=all.firstIndex(where:{$0.id==milestone.id}) else{return}
                        all[i].fields["isCompleted"] = .number(done ? 1:0)
                        all[i].fields["completedAt"] = done ? .string(DomainEngine.iso(Date())):.null
                        save{$0.fields["milestones"] = .encodedString(.array(all.map{.object($0.fields)}))}
                    }))
                    Stepper("الوزن: \(milestone.number("weight"))",value:Binding(get:{milestone.number("weight")},set:{value in
                        var all=current.milestones;guard let i=all.firstIndex(where:{$0.id==milestone.id}) else{return}
                        all[i].fields["weight"] = .number(Double(value));save{$0.fields["milestones"] = .encodedString(.array(all.map{.object($0.fields)}))}
                    }),in:1...20)
                }.onDelete{indices in
                    let remaining=current.milestones.enumerated().filter{!indices.contains($0.offset)}.map{JSONValue.object($0.element.fields)}
                    save{$0.fields["milestones"] = .encodedString(.array(remaining))}
                }
                HStack{TextField("مرحلة جديدة",text:$newMilestone);Button("إضافة"){
                    guard !newMilestone.trimmingCharacters(in:.whitespaces).isEmpty else{return}
                    let fields:[String:JSONValue]=["id":.string(UUID().uuidString),"projectId":.string(current.id),"title":.string(newMilestone),"weight":.number(1),"orderIndex":.number(Double(current.milestones.count)),"isCompleted":.number(0)]
                    let all=current.milestones.map{JSONValue.object($0.fields)}+[.object(fields)]
                    save{$0.fields["milestones"] = .encodedString(.array(all))};newMilestone=""
                }}
            }
        }
    }
}
func weekdayName(_ value:Int)->String {[1:"الاثنين",2:"الثلاثاء",3:"الأربعاء",4:"الخميس",5:"الجمعة",6:"السبت",7:"الأحد"][value] ?? ""}
func statusLabel(_ value:String)->String {["scheduled":"مجدولة","dueNow":"حان وقتها","inProgress":"قيد التنفيذ","completed":"مكتملة","overdue":"متأخرة","skipped":"تم التخطي","cancelled":"ملغاة","notStarted":"لم يبدأ","submitted":"تم التسليم"][value] ?? value}
func attendanceLabel(_ value:String)->String {["upcoming":"قادمة","open":"التحضير متاح","attended":"حضور","absent":"غياب","excused":"غياب بعذر","cancelled":"ملغاة"][value] ?? value}

struct FocusView:View {
    @EnvironmentObject var store:GoalStore
    @Environment(\.dismiss) var dismiss
    let record:Record
    @State private var seconds=1500
    @State private var deadline:Date?
    let timer=Timer.publish(every:1,on:.main,in:.common).autoconnect()
    var body:some View {
        VStack(spacing:32){
            Text(record.title).font(.title2.bold())
            Text(String(format:"%02d:%02d",seconds/60,seconds%60)).font(.system(size:70,weight:.light,design:.monospaced)).monospacedDigit()
            HStack {
                Button(deadline==nil ? "بدء":"إيقاف مؤقت") {deadline=deadline==nil ? Date().addingTimeInterval(Double(seconds)):nil}.buttonStyle(.borderedProminent)
                Button("إعادة"){deadline=nil;seconds=1500}.buttonStyle(.bordered)
            }
            Button("أكملت المهمة"){store.perform{try store.toggle(record,table:"tasks")};dismiss()}
            Button("إغلاق"){dismiss()}
        }.padding().onReceive(timer){now in if let deadline{seconds=max(0,Int(ceil(deadline.timeIntervalSince(now))));if seconds==0{self.deadline=nil}}}
    }
}
