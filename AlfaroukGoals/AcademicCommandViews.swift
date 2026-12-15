import SwiftUI

struct UniversityView:View {
    @EnvironmentObject var store:GoalStore
    @State private var day=Date()
    @State private var adding=false
    var lectures:[Record]{guard store.academicDateBelongs(Dates.day(day)) else{return []};let ids=Set(store.academicCourses().map(\.id));return DomainEngine.occurrences(on:day,document:store.document).filter{ids.contains($0.text("courseId"))}}
    var body:some View {
        ScrollView {VStack(alignment:.leading,spacing:18){
            CyberPanel(title:"ACADEMIC COMMAND // قيادة الفصل"){
                Text(store.academic.terms.first{$0.id==store.academic.activeTermID}?.title ?? "مسارك الجامعي").font(.title2.bold())
                DatePicker("يوم الدراسة",selection:$day,displayedComponents:.date)
                HStack{Metric(title:"محاضرات",value:"\(lectures.count)",symbol:"graduationcap");Metric(title:"تحتاج تحضيرًا",value:"\(lectures.filter{(store.academic.lectures[GoalStore.lectureKey($0)] ?? LecturePreparation()).preparationFraction<1}.count)",symbol:"list.clipboard")}
                NavigationLink("الفصول والسجل الأكاديمي"){AcademicTermsView()}
            }
            CyberPanel(title:"PREPARATION // التحضير والحضور"){
                if let current=lectures.first(where:{$0.attendance(at:Date())=="open"}){Text("محاضرتك الآن: "+current.title).font(.headline)}
                if let next=lectures.first(where:{$0.start>Date()}){Text("التالية: \(next.title) · \(next.text("startTime"))").foregroundStyle(.secondary)}
                if lectures.isEmpty{Text("لا توجد محاضرات في هذا اليوم").foregroundStyle(.secondary)}
                ForEach(lectures){r in NavigationLink{LecturePreparationView(lecture:r)}label:{VStack(alignment:.leading,spacing:6){Text(r.title).font(.headline);Text("\(r.text("startTime")) · \(r.text("room")) · \(attendanceLabel(r.attendance(at:Date())))").font(.caption);ProgressView(value:(store.academic.lectures[GoalStore.lectureKey(r)] ?? LecturePreparation()).preparationFraction)}}.buttonStyle(.plain);Divider()}
                NavigationLink("الجدول الأسبوعي"){RecordListView(table:"lecture_schedules",title:"الجدول الأسبوعي")}
            }
            CyberPanel(title:"PRIORITIES // أولوياتك"){
                let ids=Set(store.academicCourses().map(\.id))
                let due=(store.rows("assignments")+store.rows("projects")).filter{ids.contains($0.text("courseId")) && store.academicDateBelongs($0.dateKey) && !$0.complete}.sorted{$0.dateKey<$1.dateKey}
                ForEach(Array(due.prefix(5).enumerated()),id:\.offset){_,r in NavigationLink{AcademicWorkView(record:r,table:store.rows("assignments").contains{$0.id==r.id} ? "assignments":"projects")}label:{LabeledContent(r.title,value:r.dateKey)}}
                NavigationLink("الاختبارات وخطة المذاكرة"){AcademicExamPlannerView()}
                let exams=store.preferenceJSON("studyPlanner").at([.field("exams")]).elements.filter{exam in ids.contains(exam.at([.field("course")]).string) && (DomainEngine.instant(exam.at([.field("date")]).string) ?? .distantPast)>Date()}.sorted{$0.at([.field("date")]).string<$1.at([.field("date")]).string}
                ForEach(Array(exams.prefix(3)),id:\.self){exam in NavigationLink{AcademicExamDetailView(examID:exam.at([.field("id")]).string)}label:{LabeledContent("اختبار: "+exam.at([.field("title")]).string,value:String(exam.at([.field("date")]).string.prefix(10)))}}
            }
            CyberPanel(title:"COURSES // مقرراتك"){
                ForEach(store.academicCourses()){r in NavigationLink{AcademicCourseView(course:r)}label:{VStack(alignment:.leading){Text(r.title).font(.headline);Text(r.text("code")+" · "+r.text("instructor")).font(.caption)}};Divider()}
                Button("إضافة مقرر"){adding=true}
            }
            NavigationLink("المعدل الفصلي والتراكمي"){AcademicGPAView()}
        }.padding()}.navigationTitle("الجامعة").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented:$adding){NavigationStack{RecordEditor(table:"courses")}}
        .onAppear{do{_ = try store.readAcademic()}catch{store.error=error.localizedDescription}}
    }
}
struct AcademicCourseView:View {
    @EnvironmentObject var store:GoalStore
    let course:Record
    @State private var section=0
    var body:some View {List{
        Section{Text(course.title).font(.title2.bold());Text(course.text("instructor")+" · "+course.text("room"));Picker("المساحة",selection:$section){Text("نظرة عامة").tag(0);Text("المحاضرات").tag(1);Text("الأعمال").tag(2)}.pickerStyle(.segmented)}
        if section==0{Section("مركز المقرر"){
            NavigationLink("المواضيع والفهم والمراجعة"){AcademicTopicsView(courseID:course.id)}
            NavigationLink("الدرجات والتقييمات"){AcademicGradebookView(course:course)}
            NavigationLink("الاختبارات وخطة المذاكرة"){AcademicExamPlannerView(courseID:course.id)}
            NavigationLink("سجل الحضور ونسبة الغياب"){AcademicAttendanceView(courseID:course.id)}
            NavigationLink("ملفات المادة"){AcademicFilesView(ownerID:course.id)}
            NavigationLink("بيانات المقرر"){EntityWorkspace(initial:course,table:"courses")}
        }}
        if section==1{Section("المحاضرات المسجلة"){ForEach(store.rows("lectures").filter{$0.text("courseId")==course.id && store.academicDateBelongs($0.dateKey)}.sorted{$0.dateKey>$1.dateKey}){r in NavigationLink{LecturePreparationView(lecture:r)}label:{LabeledContent(r.title,value:r.dateKey)}}};NavigationLink("التحضير حسب اليوم"){LectureDayView()}}
        if section==2{AcademicCourseWorkSection(course:course,table:"assignments",title:"التكاليف");AcademicCourseWorkSection(course:course,table:"projects",title:"المشاريع")}
    }.navigationTitle(course.title).navigationBarTitleDisplayMode(.inline)}
}
struct AcademicCourseWorkSection:View {
    @EnvironmentObject var store:GoalStore
    let course:Record;let table:String;let title:String
    @State private var adding=false
    var body:some View{Section(title){ForEach(store.rows(table).filter{$0.text("courseId")==course.id && store.academicDateBelongs($0.dateKey)}){r in NavigationLink{AcademicWorkView(record:r,table:table)}label:{VStack(alignment:.leading){Text(r.title);Text("\(r.dateKey) · \(statusLabel(r.text("status")))").font(.caption)}}};Button("إضافة "+title){adding=true}}.sheet(isPresented:$adding){NavigationStack{RecordEditor(table:table,initialCourseID:course.id)}}}
}
struct AcademicWorkView:View {
    @EnvironmentObject var store:GoalStore
    let record:Record;let table:String
    var body:some View{List{AcademicRequirementsSection(record:record,table:table);NavigationLink("متطلبات العمل والمراحل والتسليم"){EntityWorkspace(initial:record,table:table)};NavigationLink("ملفات العمل"){AcademicFilesView(ownerID:record.id)};NavigationLink("مواضيع المقرر"){AcademicTopicsView(courseID:record.text("courseId"))}}.navigationTitle(record.title)}
}
struct LecturePreparationView:View {
    @EnvironmentObject var store:GoalStore
    let lecture:Record
    @State private var draft=LecturePreparation()
    @State private var loaded=false
    @State private var correcting=false
    @State private var reason=""
    @State private var postponing=false
    @State private var postponedDate=Date().addingTimeInterval(86400)
    var key:String{GoalStore.lectureKey(lecture)}
    var current:Record{store.rows("lectures").first{GoalStore.lectureKey($0)==key} ?? lecture}
    var body:some View{Form{
        Section{Text(lecture.title).font(.title2.bold());Text("\(lecture.dateKey) · \(lecture.text("startTime")) · \(lecture.text("room"))");ProgressView(value:draft.preparationFraction);Text("التحضير \(Int(draft.preparationFraction*100))٪")}
        Section("قبل المحاضرة — التحضير"){
            Toggle("اطلعت على عنوان المحاضرة ومحتواها",isOn:$draft.previewed)
            Toggle("راجعت المتطلبات والمحاضرة السابقة",isOn:$draft.prerequisitesReviewed)
            Toggle("حضرت أسئلتي ونقاط عدم الفهم",isOn:$draft.questionsPrepared)
            Toggle("جهزت الملفات والأدوات المطلوبة",isOn:$draft.materialsReady)
            TextField("أسئلة أريد طرحها",text:$draft.questions,axis:.vertical).lineLimit(3...8)
            Toggle("ذكّرني بالتحضير قبل المحاضرة",isOn:Binding(get:{draft.preparationReminder != nil},set:{draft.preparationReminder=$0 ? max(Date().addingTimeInterval(60),current.start.addingTimeInterval(-3600)):nil})).disabled(current.start<=Date() && draft.preparationReminder==nil)
            if draft.preparationReminder != nil{DatePicker("وقت التحضير",selection:Binding(get:{draft.preparationReminder ?? Date()},set:{draft.preparationReminder=$0}))}
        }
        Section("الحضور"){
            LabeledContent("الحالة",value:attendanceLabel(current.attendance(at:Date())))
            Button("تسجيل حضوري الآن"){store.perform{try store.toggle(current,table:"lectures")}}.disabled(current.attendance(at:Date()) != "open")
            Text("التحضير لا يسجل الحضور تلقائيًا. التسجيل المباشر أثناء وقت المحاضرة.").font(.caption).foregroundStyle(.secondary)
            Button("تصحيح الحضور أو إضافة عذر"){correcting=true}
            Button("تأجيل محاضرة هذا اليوم"){postponing=true}.disabled(current.flag("isCompleted"))
            NavigationLink("تعديل الموعد والقاعة أو إلغاء المحاضرة"){EntityWorkspace(initial:current,table:"lectures")}
        }
        Section("بعد المحاضرة"){
            Toggle("فهمت المحاضرة",isOn:$draft.understood);Toggle("ذاكرتها وحللت تطبيقاتها",isOn:$draft.studied);Toggle("راجعتها مرة أخرى",isOn:$draft.reviewed)
            Stepper("مستوى الفهم: \(draft.confidence) من 5",value:$draft.confidence,in:0...5)
            TextField("ملخصي وما يحتاج مراجعة",text:$draft.summary,axis:.vertical).lineLimit(3...10)
            Toggle("موعد للمراجعة",isOn:Binding(get:{draft.nextReview != nil},set:{draft.nextReview=$0 ? Date().addingTimeInterval(86400):nil}))
            if draft.nextReview != nil{DatePicker("راجع في",selection:Binding(get:{draft.nextReview ?? Date()},set:{draft.nextReview=$0}))}
        }
        Section{NavigationLink("ملفات المحاضرة"){AcademicFilesView(ownerID:key)};NavigationLink("المواضيع المرتبطة"){AcademicTopicsView(courseID:lecture.text("courseId"),lectureID:key)}}
    }.navigationTitle("التحضير والمحاضرة").toolbar{ToolbarItem(placement:.confirmationAction){Button("حفظ",action:save).disabled(!loaded)}}
    .onAppear{if !loaded{draft=store.academic.lectures[key] ?? LecturePreparation();loaded=true}}
    .onChange(of:store.academic.lectures[key]?.reviewed){old,value in if draft.reviewed == (old ?? false){draft.reviewed=value ?? false}}
    .onChange(of:store.academic.lectures[key]?.nextReview){old,value in if draft.nextReview==old{draft.nextReview=value}}
    .sheet(isPresented:$correcting){NavigationStack{Form{TextField("سبب التصحيح أو عذر الغياب",text:$reason,axis:.vertical);Button("تصحيح إلى حضور"){correct(attended:true)};Button("تسجيل غياب بعذر"){correct(attended:false)}}.navigationTitle("تصحيح موثق").toolbar{Button("إلغاء"){correcting=false}}}}
    .sheet(isPresented:$postponing){NavigationStack{Form{DatePicker("الموعد التعويضي",selection:$postponedDate,in:Date()...);TextField("سبب التأجيل",text:$reason);Button("اعتماد التأجيل"){postpone()}}.navigationTitle("محاضرة تعويضية").toolbar{Button("إلغاء"){postponing=false}}}}
    }
    func save(){
        if let date=draft.preparationReminder,date>=current.start{store.error="اختر تذكير التحضير قبل بداية المحاضرة";return}
        store.updateAcademic{$0.lectures[key]=draft}
    }
    func correct(attended:Bool){
        guard !reason.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{store.error="اكتب سبب التصحيح";return}
        store.perform{
            guard current.start<=Date() else{throw PortError.invalid("لا يمكن إثبات حضور محاضرة مستقبلية")}
            var next=store.document,r=current
            if r.text("notes")=="__CANCELLED__"{throw PortError.invalid("المحاضرة ملغاة")}
            if r.id.hasPrefix("occ_"){r.fields["id"] = .string("attendance_"+r.text("scheduleId")+"_"+r.dateKey)}
            r.fields["isCompleted"] = .number(attended ? 1:0);r.fields["completedAt"] = attended ? .string(DomainEngine.iso(Date())):.null;r.fields["absenceExcuse"] = .string(attended ? "":reason)
            r.fields["status"] = .string(attended ? "completed":"scheduled")
            DomainEngine.set(DomainEngine.records(next,"lectures").filter{$0.id != current.id || current.id==r.id},table:"lectures",in:&next)
            DomainEngine.put(r,table:"lectures",in:&next)
            DomainEngine.put(Record(fields:["id":.string(UUID().uuidString),"title":.string("تصحيح حضور: "+lecture.title),"entity_id":.string(r.id),"entity_type":.string("lecture"),"action":.string("attendance_corrected"),"details":.string(reason),"timestamp":.string(DomainEngine.iso(Date())),"points":.number(0)]),table:"activity_logs",in:&next)
            try store.commit(next);correcting=false;reason=""
        }
    }
    func postpone(){store.perform{
        guard !current.flag("isCompleted"),postponedDate>Date(),!reason.trimmingCharacters(in:.whitespaces).isEmpty else{throw PortError.invalid("اختر موعدًا مستقبليًا واكتب سبب التأجيل")}
        var next=store.document,cancelled=current,replacement=current
        if cancelled.id.hasPrefix("occ_"){cancelled.fields["id"] = .string("attendance_"+cancelled.text("scheduleId")+"_"+cancelled.dateKey)}
        cancelled.fields["notes"] = .string("__CANCELLED__")
        replacement.fields["id"] = .string(UUID().uuidString);replacement.fields["scheduleId"] = .null
        replacement.fields["scheduledDate"] = .string(Dates.day(postponedDate))
        let time=DomainEngine.calendar.dateComponents([.hour,.minute],from:postponedDate)
        replacement.fields["startTime"] = .string(String(format:"%02d:%02d",time.hour ?? 0,time.minute ?? 0))
        let length=max(60,current.end.timeIntervalSince(current.start))
        let end=DomainEngine.calendar.dateComponents([.hour,.minute],from:postponedDate.addingTimeInterval(length))
        replacement.fields["endTime"] = .string(String(format:"%02d:%02d",end.hour ?? 0,end.minute ?? 0))
        replacement.fields["durationMinutes"] = .number(length/60)
        replacement.fields["notes"] = .string("محاضرة تعويضية عن \(current.dateKey): \(reason)")
        replacement.fields["isCompleted"] = .number(0);replacement.fields["completedAt"] = .null;replacement.fields["status"] = .string("scheduled")
        DomainEngine.set(DomainEngine.records(next,"lectures").filter{$0.id != current.id},table:"lectures",in:&next)
        DomainEngine.put(cancelled,table:"lectures",in:&next)
        let conflicts=DomainEngine.conflicts(replacement,with:DomainEngine.occurrences(on:postponedDate,document:next)+store.rows("tasks").filter{!$0.isLinked})
        guard conflicts.isEmpty else{throw PortError.invalid("الموعد يتعارض مع: "+conflicts.map(\.title).joined(separator:"، "))}
        DomainEngine.put(replacement,table:"lectures",in:&next)
        DomainEngine.put(Record(fields:["id":.string(UUID().uuidString),"title":.string("تأجيل: "+current.title),"entity_id":.string(replacement.id),"entity_type":.string("lecture"),"action":.string("rescheduled"),"details":.string(reason),"timestamp":.string(DomainEngine.iso(Date())),"points":.number(0)]),table:"activity_logs",in:&next)
        var state=try store.readAcademic();state.lectures[GoalStore.lectureKey(replacement)]=draft
        let encoded=String(decoding:try JSONEncoder().encode(state),as:UTF8.self)
        var settings=DomainEngine.records(next,"app_settings").map(\.fields)
        if let i=settings.firstIndex(where:{$0["key"]?.string=="academicSystemV1"}){settings[i]["value"] = .string(encoded)}else{settings.append(["key":.string("academicSystemV1"),"value":.string(encoded)])}
        next["app_settings"] = .array(settings.map{.object($0)});try store.commit(next);postponing=false;reason=""
    }}
}

