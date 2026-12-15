import SwiftUI
import UniformTypeIdentifiers
import QuickLook

struct AcademicTermsView:View {
    @EnvironmentObject var store:GoalStore
    @State private var title=""
    @State private var start=Date()
    @State private var end=Calendar.current.date(byAdding:.month,value:4,to:Date()) ?? Date()
    @State private var selected=Set<String>()
    @State private var closing:String?
    var body:some View{Form{
        Section("فصل جديد"){
            TextField("السنة والفصل",text:$title);DatePicker("من",selection:$start,displayedComponents:.date);DatePicker("إلى",selection:$end,in:start...,displayedComponents:.date)
            ForEach(store.rows("courses")){r in Toggle(r.title,isOn:Binding(get:{selected.contains(r.id)},set:{if $0{selected.insert(r.id)}else{selected.remove(r.id)}}))}
            Button("إنشاء واعتماد الفصل"){
                let term=AcademicTerm(title:title,start:start,end:end,courseIDs:Array(selected))
                store.updateAcademic{$0.terms.append(term);$0.activeTermID=term.id};title=""
            }.disabled(title.trimmingCharacters(in:.whitespaces).isEmpty || selected.isEmpty || end<start)
        }
        Section("الفصول"){
            ForEach(store.academic.terms){term in
                VStack(alignment:.leading){Text(term.title).font(.headline);Text("\(Dates.day(term.start)) — \(Dates.day(term.end))").font(.caption)
                    if term.closedAt==nil {
                        Button(store.academic.activeTermID==term.id ? "الفصل النشط":"تفعيل هذا الفصل"){store.updateAcademic{$0.activeTermID=term.id}}
                        Button("إغلاق وأرشفة النتائج"){closing=term.id}
                        NavigationLink("تعديل مقررات الفصل"){AcademicTermCoursesView(termID:term.id)}
                    }else{NavigationLink("النتائج المحفوظة"){AcademicArchiveView(term:term)}}
                }
            }
        }
        NavigationLink("أرشيف الفصول المستورد"){ImportedAcademicArchiveView()}
    }.navigationTitle("السجل الأكاديمي").confirmationDialog("حفظ لقطة مستقلة للنتائج دون حذف المقررات؟",isPresented:Binding(get:{closing != nil},set:{if !$0{closing=nil}}),titleVisibility:.visible){Button("أرشفة"){if let closing{store.archiveAcademicTerm(closing)};closing=nil}}}
}
struct AcademicArchiveView:View {
    let term:AcademicTerm
    var body:some View{List{
        Section("الفصل"){Text(term.title);Text("\(Dates.day(term.start)) — \(Dates.day(term.end))")}
        let snapshot=term.snapshot ?? [:]
        let courses=snapshot["courses"]?.elements ?? []
        ForEach(courses,id:\.self){course in
            let id=course.at([.field("id")]).string
            Section(course.at([.field("title")]).string){
                let profile=snapshot["grades"]?.at([.field(id)]) ?? .null
                Text("الهدف: \(profile.at([.field("target")]).integer)٪ · الساعات: \(profile.at([.field("credits")]).double.formatted())")
                ForEach(profile.at([.field("assessments")]).elements,id:\.self){a in LabeledContent(a.at([.field("title")]).string,value:a.at([.field("earned")]) == .null ? "غير مرصودة":"\(a.at([.field("earned")]).double.formatted()) / \(a.at([.field("maximum")]).double.formatted())")}
            }
        }
        ForEach(["lectures","assignments","projects"],id:\.self){table in Section(["lectures":"المحاضرات","assignments":"التكاليف","projects":"المشاريع"][table] ?? table){ForEach(snapshot[table]?.elements ?? [],id:\.self){r in Text(r.at([.field("title")]).string)}}}
    }.navigationTitle("نتائج مؤرشفة")}
}
struct AcademicGradebookView:View {
    @EnvironmentObject var store:GoalStore
    let course:Record
    @State private var draft=AcademicCourse()
    @State private var loaded=false
    @State private var name=""
    @State private var weight=10.0
    @State private var maximum=100.0
    @State private var earned=0.0
    @State private var recorded=false
    @State private var trial=80.0
    var summary:AcademicGradeSummary?{try? AcademicGradeSummary.calculate(draft.assessments,target:draft.target)}
    var body:some View{Form{
        Section("إعداد المادة"){
            Stepper("الساعات: \(draft.credits.formatted())",value:$draft.credits,in:0...30,step:0.5)
            Stepper("الهدف: \(draft.target.formatted())٪",value:$draft.target,in:0...100)
            Stepper("سقف الغياب الذي تحدده: \(draft.absenceLimit.formatted())٪",value:$draft.absenceLimit,in:0...100)
            Picker("سلم المعدل",selection:$draft.gradeScale){Text("4").tag(4.0);Text("5").tag(5.0);Text("100").tag(100.0)}
            Toggle("نتيجة نهائية معتمدة للمعدل",isOn:Binding(get:{draft.finalGradePoint != nil},set:{draft.finalGradePoint=$0 ? 0:nil}))
            if draft.finalGradePoint != nil{Stepper("نقاط المادة: \((draft.finalGradePoint ?? 0).formatted())",value:Binding(get:{draft.finalGradePoint ?? 0},set:{draft.finalGradePoint=$0}),in:0...draft.gradeScale,step:0.1)}
        }
        if let summary{Section("الوضع الحالي"){
            LabeledContent("المكتسب من 100",value:summary.earned.formatted())
            LabeledContent("أوزان لم تُرصد بعد",value:summary.remainingWeight.formatted()+"٪")
            if summary.unallocatedWeight>0{Text("أوزان لم توزّع على تقييمات بعد: \(summary.unallocatedWeight.formatted())٪").foregroundStyle(.secondary)}
            if let needed=summary.requiredOnRemaining{Text(needed>100 ? "الهدف الحالي يتجاوز الدرجات المتبقية المتاحة":"تحتاج متوسط \(needed.formatted(.number.precision(.fractionLength(1))))٪ في المتبقي")}
            Slider(value:$trial,in:0...100,step:1);Text("توقع فقط: إذا حققت \(Int(trial))٪ في المتبقي تصبح النتيجة \((summary.earned+summary.remainingWeight*trial/100).formatted())")
        }}
        Section("التقييمات"){
            ForEach($draft.assessments){$a in VStack(alignment:.leading){TextField("اسم التقييم",text:$a.title);Text("الوزن \(a.weight.formatted())٪ · الحد الأعلى \(a.maximum.formatted())").font(.caption);Toggle("تم رصد الدرجة",isOn:Binding(get:{a.earned != nil},set:{a.earned=$0 ? 0:nil}));if a.earned != nil{TextField("الدرجة",value:Binding(get:{a.earned ?? 0},set:{a.earned=$0}),format:.number).keyboardType(.decimalPad)}}}
            .onDelete{draft.assessments.remove(atOffsets:$0)}
        }
        Section("إضافة تقييم"){
            TextField("الاسم: عملي، نصفي، نهائي…",text:$name)
            TextField("الوزن من 100",value:$weight,format:.number).keyboardType(.decimalPad)
            TextField("الحد الأعلى",value:$maximum,format:.number).keyboardType(.decimalPad)
            Toggle("الدرجة مرصودة",isOn:$recorded)
            if recorded{TextField("الدرجة المكتسبة",value:$earned,format:.number).keyboardType(.decimalPad)}
            Button("إضافة"){
                let a=AcademicAssessment(title:name,weight:weight,maximum:maximum,earned:recorded ? earned:nil)
                do{_ = try AcademicGradeSummary.calculate(draft.assessments+[a],target:draft.target);draft.assessments.append(a);name=""}catch{store.error=error.localizedDescription}
            }.disabled(name.trimmingCharacters(in:.whitespaces).isEmpty)
        }
    }.navigationTitle("درجات "+course.title).toolbar{Button("حفظ"){
        do{try draft.validate();let key=store.academicCourseKey(course.id);store.updateAcademic{$0.courses[key]=draft}}catch{store.error=error.localizedDescription}
    }.disabled(!loaded)}.onAppear{if !loaded{draft=store.academicProfile(course.id);loaded=true}}}
}
struct AcademicGPAView:View {
    @EnvironmentObject var store:GoalStore
    @State private var previousHours=0.0
    @State private var previousGPA=0.0
    @State private var scale=4.0
    @State private var includeArchives=true
    var eligible:[AcademicCourse]{guard store.academic.terms.isEmpty || store.academic.activeTermID != nil else{return []};return store.academicCourses().map{store.academicProfile($0.id)}.filter{$0.finalGradePoint != nil && $0.credits>0 && $0.gradeScale==scale}}
    var hours:Double{eligible.reduce(0){$0+$1.credits}}
    var points:Double{eligible.reduce(0){$0+($1.finalGradePoint ?? 0)*$1.credits}}
    var archived:(hours:Double,points:Double){
        var hours=0.0,points=0.0
        for term in store.academic.terms where term.closedAt != nil {
            guard let value=term.snapshot?["grades"],case .object(let profiles)=value else{continue}
            for profile in profiles.values {
                let grade=profile.at([.field("finalGradePoint")]),credits=profile.at([.field("credits")]).double
                if grade != .null,credits>0,profile.at([.field("gradeScale")]).double==scale{hours+=credits;points+=credits*grade.double}
            }
        }
        return(hours,points)
    }
    var body:some View{Form{
        Picker("السلم",selection:$scale){Text("4").tag(4.0);Text("5").tag(5.0);Text("100").tag(100.0)}
        Text("يشمل المقررات ذات النتائج النهائية المعتمدة والسلم نفسه فقط.").font(.caption)
        if hours>0{LabeledContent("معدل الفصل",value:(points/hours).formatted())}else{Text("لم تُعتمد نتائج مواد لهذا السلم")}
        Section("تجربة المعدل التراكمي"){
            Toggle("احتساب النتائج النهائية من الفصول المؤرشفة",isOn:$includeArchives)
            if includeArchives {
                LabeledContent("ساعات مؤرشفة بنتائج معتمدة",value:archived.hours.formatted())
                if hours+archived.hours>0{LabeledContent("التراكمي المحسوب",value:((points+archived.points)/(hours+archived.hours)).formatted())}
            }else{
                TextField("الساعات السابقة",value:$previousHours,format:.number).keyboardType(.decimalPad)
                TextField("المعدل السابق على السلم نفسه",value:$previousGPA,format:.number).keyboardType(.decimalPad)
                if previousHours>=0,(0...scale).contains(previousGPA),hours+previousHours>0{LabeledContent("التراكمي المحسوب",value:((points+previousGPA*previousHours)/(hours+previousHours)).formatted())}
            }
        }
    }.navigationTitle("المعدل")}
}
struct AcademicTopicsView:View {
    @EnvironmentObject var store:GoalStore
    let courseID:String
    var lectureID=""
    @State private var title=""
    @State private var minutes=30
    var topics:[AcademicTopic]{store.academic.topics.filter{$0.courseID==courseID}}
    var body:some View{Form{
        Section("إضافة موضوع"){TextField("الموضوع أو الفصل",text:$title);Stepper("وقت متوقع: \(minutes) دقيقة",value:$minutes,in:10...600,step:10);Button("إضافة"){let t=AcademicTopic(courseID:courseID,title:title,lectureID:lectureID,estimatedMinutes:minutes);store.updateAcademic{$0.topics.append(t)};title=""}.disabled(title.trimmingCharacters(in:.whitespaces).isEmpty)}
        Section("الفهم والمراجعة"){ForEach(topics){t in VStack(alignment:.leading){Text(t.title).font(.headline);Stepper("الفهم: \(t.confidence) من 5",value:Binding(get:{store.academic.topics.first{$0.id==t.id}?.confidence ?? 0},set:{v in store.updateAcademic{state in if let i=state.topics.firstIndex(where:{$0.id==t.id}){state.topics[i].confidence=v}}}),in:0...5);Button(t.reviewedAt==nil ? "سجل مراجعة":"آخر مراجعة: "+Dates.day(t.reviewedAt!)){store.updateAcademic{state in if let i=state.topics.firstIndex(where:{$0.id==t.id}){state.topics[i].reviewedAt=Date()}}}}}.onDelete{indices in let ids=Set(indices.map{topics[$0].id});store.updateAcademic{$0.topics.removeAll{ids.contains($0.id)}}}}
    }.navigationTitle("مواضيع المادة")}
}
struct AcademicExamPlannerView:View {
    @EnvironmentObject var store:GoalStore
    var courseID:String?=nil
    @State private var selectedCourse=""
    @State private var selectedTopics=Set<String>()
    @State private var selectedExamID=""
    @State private var examDate=Date().addingTimeInterval(604800)
    @State private var daily=60
    @State private var preview:[AcademicStudyBlock]=[]
    var body:some View{Form{
        NavigationLink("الاختبارات المسجلة وإضافة اختبار"){StudyPlannerView(courseId:courseID)}
        Section("خطة قابلة للمراجعة قبل اعتمادها"){
            Picker("المادة",selection:$selectedCourse){Text("اختر المادة").tag("");ForEach(store.academicCourses()){Text($0.title).tag($0.id)}}
            Picker("الاختبار",selection:$selectedExamID){Text("موعد أخطط له يدويًا").tag("");ForEach(store.preferenceJSON("studyPlanner").at([.field("exams")]).elements.filter{$0.at([.field("course")]).string==selectedCourse},id:\.self){exam in Text(exam.at([.field("title")]).string).tag(exam.at([.field("id")]).string)}}
            DatePicker("موعد الاختبار",selection:$examDate,in:Date()...)
            Stepper("الوقت اليومي: \(daily) دقيقة",value:$daily,in:10...480,step:10)
            ForEach(store.academic.topics.filter{$0.courseID==selectedCourse}){t in Toggle(t.title,isOn:Binding(get:{selectedTopics.contains(t.id)},set:{if $0{selectedTopics.insert(t.id)}else{selectedTopics.remove(t.id)}}))}
            Button("معاينة الخطة"){
                do{let examID=selectedExamID.isEmpty ? "manual:"+Dates.day(examDate):selectedExamID;preview=try AcademicPlanner.distribute(topics:store.academic.topics.filter{$0.courseID==selectedCourse && selectedTopics.contains($0.id)},from:Date(),exam:examDate,dailyMinutes:daily).map{block in var next=block;next.examID=examID;return next}}catch{preview=[];store.error=error.localizedDescription}
            }.disabled(selectedTopics.isEmpty)
        }
        if !preview.isEmpty{Section("المعاينة"){ForEach(preview){b in LabeledContent(b.title,value:"\(Dates.day(b.day)) · \(b.minutes) دقيقة")};Button("اعتماد وإعادة توزيع الجلسات غير المنجزة"){let blocks=preview,examID=preview.first?.examID ?? "";store.updateAcademic{state in state.studyBlocks.removeAll{$0.courseID==selectedCourse && $0.examID==examID && !$0.done};state.studyBlocks.append(contentsOf:blocks)};preview=[]}}}
        Section("جلسات المذاكرة"){
            ForEach(store.academic.studyBlocks.filter{courseID==nil || $0.courseID==courseID}.sorted{$0.day<$1.day}){b in Toggle("\(b.title) · \(Dates.day(b.day)) · \(b.minutes) دقيقة",isOn:Binding(get:{store.academic.studyBlocks.first{$0.id==b.id}?.done ?? false},set:{v in store.updateAcademic{state in if let i=state.studyBlocks.firstIndex(where:{$0.id==b.id}){state.studyBlocks[i].done=v}}}))}
        }
    }.navigationTitle("المذاكرة والاختبارات").onAppear{if selectedCourse.isEmpty{selectedCourse=courseID ?? store.academicCourses().first?.id ?? ""}}.onChange(of:daily){_,_ in preview=[]}.onChange(of:examDate){_,_ in preview=[]}.onChange(of:selectedTopics){_,_ in preview=[]}.onChange(of:selectedCourse){_,_ in selectedTopics=[];selectedExamID="";preview=[]}.onChange(of:selectedExamID){_,id in if let exam=store.preferenceJSON("studyPlanner").at([.field("exams")]).elements.first(where:{$0.at([.field("id")]).string==id}),let date=DomainEngine.instant(exam.at([.field("date")]).string){examDate=date};preview=[]}}
}
struct AcademicAttendanceView:View {
    @EnvironmentObject var store:GoalStore
    let courseID:String
    @State private var from=Date().addingTimeInterval(-2592000)
    @State private var through=Date()
    var lectures:[Record]{var result=[Record](),day=DomainEngine.calendar.startOfDay(for:from),count=0;while day<=through && count<370{result+=DomainEngine.occurrences(on:day,document:store.document).filter{$0.text("courseId")==courseID && $0.end<=Date()};day=DomainEngine.calendar.date(byAdding:.day,value:1,to:day)!;count+=1};return result}
    var body:some View{List{
        DatePicker("من",selection:$from,in:...Date(),displayedComponents:.date);DatePicker("إلى",selection:$through,in:from...Date(),displayedComponents:.date)
        let rows=lectures,absent=rows.filter{$0.attendance(at:Date())=="absent"}.count
        if !rows.isEmpty{let rate=Double(absent)/Double(rows.count)*100;LabeledContent("غياب بلا عذر",value:rate.formatted()+"٪");Text(rate>=store.academicProfile(courseID).absenceLimit ? "بلغت السقف الذي حددته للمادة":"ضمن السقف الذي حددته").foregroundStyle(rate>=store.academicProfile(courseID).absenceLimit ? CyberTheme.danger:Color.secondary)}
        ForEach(rows){r in NavigationLink{LecturePreparationView(lecture:r)}label:{LabeledContent(r.dateKey+" · "+r.text("startTime"),value:attendanceLabel(r.attendance(at:Date())))}}
    }.navigationTitle("سجل الحضور")}
}
struct AcademicFilesView:View {
    @EnvironmentObject var store:GoalStore
    let ownerID:String
    @State private var importing=false
    @State private var share:URL?
    var files:[AcademicAttachment]{store.academic.attachments.filter{$0.ownerID==ownerID}}
    var body:some View{List{
        Button("إرفاق ملف"){importing=true}
        Text("حتى 10 ميجابايت للملف، و20 ميجابايت إجمالًا. تشمل النسخة الاحتياطية المرفقات؛ اختر التشفير عند تصديرها.").font(.caption).foregroundStyle(.secondary)
        ForEach(files){file in Button(file.filename){store.perform{let dir=URL.temporaryDirectory.appending(path:UUID().uuidString);try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true);let url=dir.appending(path:URL(fileURLWithPath:file.filename).lastPathComponent);try file.data.write(to:url,options:[.atomic,.completeFileProtection]);share=url}}}.onDelete{indices in let ids=Set(indices.map{files[$0].id});store.updateAcademic{$0.attachments.removeAll{ids.contains($0.id)}}}
        if let share{ShareLink("فتح أو مشاركة الملف",item:share)}
    }.navigationTitle("الملفات").quickLookPreview($share).fileImporter(isPresented:$importing,allowedContentTypes:[.data]){result in
        store.perform{let url=try result.get(),access=url.startAccessingSecurityScopedResource();defer{if access{url.stopAccessingSecurityScopedResource()}};let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0;guard size<=10_000_000 else{throw PortError.invalid("الملف أكبر من 10 ميجابايت")};let data=try Data(contentsOf:url);guard store.academic.attachments.reduce(0,{$0+$1.data.count})+data.count<=20_000_000 else{throw PortError.invalid("المرفقات تجاوزت 20 ميجابايت")};store.updateAcademic{$0.attachments.append(.init(ownerID:ownerID,filename:url.lastPathComponent,data:data))}}
    }}
}

