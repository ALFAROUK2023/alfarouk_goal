import SwiftUI

struct HubDashboardView:View {
    @EnvironmentObject var store:GoalStore
    @State private var day=Date()
    @State private var preview:HubPlanProposal?
    @State private var showSession=false
    @State private var adding=false
    var key:String{Dates.day(day)}
    var activities:[HubActivity]{store.hubActivities(on:day)}
    var planned:[HubActivity]{let ids=Set(store.lifeHub.slots.filter{$0.day==key}.map(\.activityID));return activities.filter{$0.fixed || ids.contains($0.id)}}
    var body:some View {
        ScrollView{VStack(alignment:.leading,spacing:18){
            CyberPanel(title:"LIFE COMMAND // يومك مترابط"){
                DatePicker("اليوم",selection:$day,displayedComponents:.date)
                HStack{Metric(title:"أنجزت من خطتك",value:"\(planned.filter(\.done).count) / \(planned.count)",symbol:"checkmark.seal");Metric(title:"جلسات محفوظة اليوم",value:"\(store.lifeHub.sessions.filter{Dates.day($0.finishedAt ?? .distantPast)==key}.count)",symbol:"timer")}
                Text("الجامعة والتعليم والقرآن والمهام من مصادرها نفسها.").font(.caption).foregroundStyle(.secondary)
            }
            if let session=store.lifeHub.active{CyberPanel(title:"جلسة محفوظة") {Text(session.title);Button("استئناف الجلسة"){showSession=true}}}
            if store.lifeHub.active==nil,let next=activities.filter({activity in
                !activity.done && (!activity.fixed || ((activity.due ?? .distantFuture)<=Date() && (activity.due ?? .distantPast).addingTimeInterval(Double(activity.minutes)*60)>Date()))
            }).first {
                CyberPanel(title:"خطوتك الآن"){
                    Text(next.title).font(.title3.bold());Text(next.reason).foregroundStyle(.secondary)
                    NavigationLink("افتح النشاط وابدأ"){HubActivityDestination(activityID:next.id)}.buttonStyle(.borderedProminent)
                }
            }
            CyberPanel(title:"خطة بوقتك وطاقتك"){
                Stepper("وقتي خارج المواعيد الثابتة: \(store.lifeHub.budgets[key] ?? 90) دقيقة",value:Binding(get:{store.lifeHub.budgets[key] ?? 90},set:{v in store.updateLifeHub{$0.budgets[key]=v};preview=nil}),in:10...720,step:10)
                Picker("طاقتي",selection:Binding(get:{store.lifeHub.energy[key] ?? "normal"},set:{v in store.updateLifeHub{$0.energy[key]=v};preview=nil})){Text("منخفضة").tag("low");Text("متوسطة").tag("normal");Text("مرتفعة").tag("high")}
                Button("اعرض اقتراح الخطة") {preview=HubPlanProposal.build(activities,day:key,budget:store.lifeHub.budgets[key] ?? 90,energy:store.lifeHub.energy[key] ?? "normal")}
                if let preview {
                    ForEach(preview.slots){slot in if let activity=activities.first(where:{$0.id==slot.activityID}){LabeledContent(activity.title,value:"\(slot.minutes) دقيقة")}}
                    if !preview.deferred.isEmpty{Text("لم تُدرج \(preview.deferred.count) أنشطة لعدم كفاية الوقت. لم تتغير مواعيدها.").font(.caption)}
                    Button("اعتماد هذه الخطة"){let slots=preview.slots;store.updateLifeHub{$0.slots.removeAll{$0.day==key};$0.slots.append(contentsOf:slots)};self.preview=nil}
                }
            }
            CyberPanel(title:"الجدول الموحد"){
                ForEach(planned.sorted{($0.due ?? .distantFuture)<($1.due ?? .distantFuture)}){a in HubActivityRow(activity:a)}
                if planned.isEmpty{Text("اعتمد خطتك أو أضف مهمة لبدء اليوم").foregroundStyle(.secondary)}
            }
            CyberPanel(title:"تحتاج انتباهك"){
                ForEach(Array(activities.filter{!$0.done}.prefix(12))){a in HubActivityRow(activity:a)}
            }
            NavigationLink("إغلاق اليوم ومراجعة الأسبوع"){HubReflectionView(day:day)}
            NavigationLink("ملف إنجازي وجلساتي"){LearningPortfolioView()}
            NavigationLink("كل المهام والجدول"){RecordListView(table:"tasks",title:"المهام والجدول")}
        }.padding()}.navigationTitle("أهداف الفاروق").navigationBarTitleDisplayMode(.inline)
        .toolbar{ToolbarItemGroup(placement:.topBarTrailing){Button{adding=true}label:{Image(systemName:"plus")}.accessibilityIdentifier("add-task");NavigationLink{SettingsView()}label:{Image(systemName:"gearshape")}}}
        .sheet(isPresented:$adding){NavigationStack{RecordEditor(table:"tasks",initialDate:key)}}
        .sheet(isPresented:$showSession){NavigationStack{HubSessionView()}}
        .onChange(of:day){_,date in preview=nil;store.perform{try store.commit(DomainEngine.normalize(store.document,on:Date(),projectionDate:date))}}
        .onAppear{store.perform{
            _ = try HubPreferences.decode(QuranWorkspace.self,key:"quranWorkspaceV1",document:store.document,fallback:{QuranWorkspace()})
            _ = try store.readAcademic();_ = try store.readLearningRoot()
            _ = try HubPreferences.decode(LifeHubState.self,key:"lifeHubV1",document:store.document,fallback:{LifeHubState()})
            _ = try HubPreferences.decode(LearningWorkspace.self,key:"learningWorkspaceV1",document:store.document,fallback:{LearningWorkspace()})
        };store.prepareQuranToday()}
    }
}
struct HubActivityRow:View {
    let activity:HubActivity
    var body:some View{NavigationLink{HubActivityDestination(activityID:activity.id)}label:{HStack{Image(systemName:activity.done ? "checkmark.circle.fill":"circle");VStack(alignment:.leading){Text(activity.title);Text(activity.reason).font(.caption).foregroundStyle(.secondary)};Spacer();Text("\(activity.minutes) د").font(.caption)}}.buttonStyle(.plain)}
}
struct HubActivityDestination:View {
    @EnvironmentObject var store:GoalStore
    let activityID:String
    @State private var focus=false
    var body:some View {
        Group{if let a=store.hubActivity(activityID){destination(a).toolbar{Button("ابدأ جلسة"){store.startHubSession(a);focus=store.lifeHub.active?.activityID==a.id}}}else{ContentUnavailableView("النشاط لم يعد موجودًا",systemImage:"link")}}
        .sheet(isPresented:$focus){NavigationStack{HubSessionView()}}
    }
    @ViewBuilder func destination(_ a:HubActivity)->some View {
        switch a.kind {
        case .task:if let r=store.rows("tasks").first(where:{$0.id==a.reference}){if r.text("sourceType").hasPrefix("quran_"){QuranPracticeView(recordID:r.text("sourceId"))}else{LinkedRecordWorkspace(record:r,table:"tasks")}}
        case .quranReview:QuranVerseRoute(verseID:a.reference)
        case .preparation,.lectureReview:if let r=store.resolveLecture(a.reference){LecturePreparationView(lecture:r)}
        case .academicStudy:if let block=store.academic.studyBlocks.first(where:{$0.id==a.reference}){AcademicExamPlannerView(courseID:block.courseID)}
        case .learning:LearningStudioView(unitID:a.reference)
        case .card:LearningCardReviewView(cardID:a.reference)
        }
    }
}
struct HubSessionView:View {
    @EnvironmentObject var store:GoalStore
    @Environment(\.dismiss) var dismiss
    @State private var notes=""
    @State private var next=""
    @State private var complete=false
    var body:some View{Group{if let session=store.lifeHub.active{Form{
        Section{Text(session.title).font(.headline);TimelineView(.periodic(from:.now,by:1)){context in Text("\(session.seconds(now:context.date)/60):\(String(format:"%02d",session.seconds(now:context.date)%60))").font(.system(size:42,design:.monospaced))};Text("الهدف \(session.minutes) دقيقة — الوقت لا يثبت الإتقان")
            Button(session.runningSince==nil ? "استئناف":"إيقاف مؤقت"){if session.runningSince==nil{store.resumeHubSession()}else{store.pauseHubSession()}}
        }
        TextField("ماذا أنجزت أو تعلمت؟",text:$notes,axis:.vertical)
        TextField("ما خطوتك التالية؟",text:$next,axis:.vertical)
        if let activity=store.hubActivity(session.activityID),activity.kind != .preparation && activity.kind != .card && activity.kind != .quranReview {
            Toggle(activity.kind == .learning ? "اطلعت على محتوى الدرس":"أكملت النشاط في مصدره",isOn:$complete)
        }
        Button("حفظ وإنهاء الجلسة"){store.finishHubSession(notes:notes,nextStep:next,complete:complete);if store.lifeHub.active==nil{dismiss()}}
    }.onAppear{notes=session.notes;next=session.nextStep}
    .onChange(of:notes){_,value in store.saveHubSessionDraft(notes:value,nextStep:next)}
    .onChange(of:next){_,value in store.saveHubSessionDraft(notes:notes,nextStep:value)}
    }else{ContentUnavailableView("لا توجد جلسة جارية",systemImage:"timer")}}.navigationTitle("جلستي").toolbar{Button("إغلاق"){dismiss()}}}
}
struct HubReflectionView:View {
    @EnvironmentObject var store:GoalStore
    let day:Date
    @State private var draft=HubDayReview()
    var key:String{Dates.day(day)}
    var body:some View{Form{
        Section("إغلاق اليوم"){TextField("ماذا تعلمت أو أنجزت؟",text:$draft.learned,axis:.vertical);TextField("ما الذي عطلك؟",text:$draft.obstacle,axis:.vertical);TextField("أولوية الغد",text:$draft.tomorrow,axis:.vertical);Button("حفظ المراجعة"){store.updateLifeHub{$0.reflections[key]=draft}}}
        Section("آخر سبعة أيام"){
            ForEach(0..<7,id:\.self){offset in
                let date=DomainEngine.calendar.date(byAdding:.day,value:-offset,to:day) ?? day
                let sessions=store.lifeHub.sessions.filter{Dates.day($0.finishedAt ?? .distantPast)==Dates.day(date)}
                LabeledContent(Dates.day(date),value:"\(sessions.count) جلسات · \(sessions.reduce(0){$0+$1.accumulatedSeconds}/60) دقيقة")
            }
        }
    }.navigationTitle("مراجعة يومك").onAppear{draft=store.lifeHub.reflections[key] ?? HubDayReview()}}
}
