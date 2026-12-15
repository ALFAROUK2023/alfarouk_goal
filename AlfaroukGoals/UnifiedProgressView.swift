import SwiftUI

struct UnifiedProgressView:View {
    @EnvironmentObject var store:GoalStore
    @State private var days=7
    var start:String{Dates.day(DomainEngine.calendar.date(byAdding:.day,value:-(days-1),to:Date()) ?? Date())}
    var tasks:[Record]{var seen=Set<String>();return store.rows("tasks").filter{$0.dateKey>=start && $0.dateKey<=Dates.day() && !$0.text("sourceType").hasPrefix("club") && !["cancelled","skipped"].contains($0.text("status")) && seen.insert($0.id).inserted}}
    var sessions:[HubFocusSession]{store.lifeHub.sessions.filter{let day=Dates.day($0.finishedAt ?? .distantPast);return day>=start && day<=Dates.day()}}
    var planned:[HubSlot]{store.lifeHub.slots.filter{$0.day>=start && $0.day<=Dates.day()}}
    var periodLectures:[Record]{
        (0..<days).flatMap{offset -> [Record] in
            let date=DomainEngine.calendar.date(byAdding:.day,value:-offset,to:Date()) ?? Date()
            return DomainEngine.occurrences(on:date,document:store.document).filter{$0.end<=Date()}
        }
    }
    var body:some View{ScrollView{VStack(alignment:.leading,spacing:18){
        CyberPanel(title:"تقدمك من العمل الفعلي"){
            Picker("الفترة",selection:$days){Text("أسبوع").tag(7);Text("شهر").tag(30)}.pickerStyle(.segmented)
            Text("\(start) — \(Dates.day())").font(.caption)
            LabeledContent("المهام المجدولة في الفترة",value:"\(tasks.filter(\.complete).count) / \(tasks.count)")
            LabeledContent("جلسات تركيز محفوظة",value:"\(sessions.count)")
            LabeledContent("وقت التركيز المسجل",value:"\(sessions.reduce(0){$0+$1.accumulatedSeconds}/60) دقيقة")
            Text("المهمة المرتبطة تُحسب مرة واحدة؛ وقت التركيز لا يُضاف كإنجاز ثانٍ.").font(.caption).foregroundStyle(.secondary)
        }
        CyberPanel(title:"خطتك المرنة مقابل التنفيذ"){
            LabeledContent("أنشطة أدرجتها في خططك",value:"\(planned.count)")
            LabeledContent("مصادر مكتملة الآن",value:"\(planned.filter{store.hubActivity($0.activityID)?.done == true}.count)")
            LabeledContent("وقت خططك",value:"\(planned.reduce(0){$0+$1.minutes}) دقيقة")
            Text("الإنجاز يعكس حالة المصدر الحالية، وليس لقطة تاريخية. النشاط المحذوف لا يُحسب مكتملًا.").font(.caption)
        }
        CyberPanel(title:"الجامعة"){
            let lectures=periodLectures
            LabeledContent("حضور مسجل في الفترة",value:"\(lectures.filter{$0.attendance(at:Date())=="attended"}.count)")
            LabeledContent("غياب مسجل",value:"\(lectures.filter{$0.attendance(at:Date())=="absent"}.count)")
            LabeledContent("قوائم تحضير مكتملة · كل الفترات",value:"\(store.academic.lectures.values.filter{$0.preparationFraction>=1}.count)")
            let blocks=store.academic.studyBlocks.filter{Dates.day($0.day)>=start && Dates.day($0.day)<=Dates.day()}
            LabeledContent("خطة المذاكرة في الفترة",value:"\(blocks.filter(\.done).count) / \(blocks.count)")
            NavigationLink("المقررات والدرجات والتفاصيل"){UniversityView()}
        }
        CyberPanel(title:"التعلم · حالتك الحالية"){
            let units=store.learningUnits
            LabeledContent("محتوى أتممته",value:"\(units.filter(\.read).count) / \(units.count)")
            LabeledContent("طبّقته عمليًا",value:"\(units.filter{store.learningWorkspace.units[$0.id]?.applied == true}.count)")
            LabeledContent("استوفى مراحل الإتقان بتقييمك",value:"\(units.filter{(store.learningWorkspace.units[$0.id] ?? LearningPracticeState()).mastered(read:$0.read)}.count)")
            NavigationLink("أهدافي التعليمية"){LearningGoalsView()}
            NavigationLink("أدلة التطبيق"){LearningPortfolioView()}
        }
        CyberPanel(title:"القرآن"){
            let records=store.rows("quran_records").filter{$0.dateKey>=start && $0.dateKey<=Dates.day() && $0.complete}
            LabeledContent("أوراد الحفظ المكتملة في الفترة",value:"\(records.filter{$0.text("type")=="memorization"}.count)")
            LabeledContent("أوراد المراجعة المكتملة",value:"\(records.filter{$0.text("type")=="revision"}.count)")
            LabeledContent("أوراد التلاوة المكتملة",value:"\(records.filter{$0.text("type")=="recitation"}.count)")
            LabeledContent("تسميع مرتفع التقييم · الحالة الحالية",value:"\(store.quranWorkspace.verses.values.filter{$0.rating>=4 && $0.lastTest != nil}.count)")
            Text("هذه أوراد وليست عدد آيات فريدة؛ التفاصيل في سجل القرآن.").font(.caption)
            NavigationLink("الحفظ والمراجعة"){QuranCommandView()}
        }
        CyberPanel(title:"ما يحتاج اهتمامك"){
            let attention=store.hubActivities().filter{!$0.done && ($0.due ?? .distantFuture)<Date()}
            if attention.isEmpty{Text("لا توجد أنشطة متأخرة ذات موعد في القائمة الحالية")}
            ForEach(Array(attention.prefix(15))){a in HubActivityRow(activity:a)}
            Text("تقييمات الثقة الضعيفة في التعلم")
            ForEach(Array(store.learningUnits.filter{let p=store.learningWorkspace.units[$0.id];return p != nil && p!.confidence<3}.prefix(5))){u in NavigationLink(u.title){LearningStudioView(unitID:u.id)}}
        }
        CyberPanel(title:"مراجعتك والخطوة القادمة"){
            NavigationLink("راجع يومك والأسبوع"){HubReflectionView(day:Date())}
            NavigationLink("راجع أولوياتك واعتمد خطة اليوم"){HubDashboardView()}
            NavigationLink("سجل جلساتي وأدلة إنجازي"){LearningPortfolioView()}
            NavigationLink("التقارير والمقارنات السابقة"){ProgressViewScreen()}
        }
    }.padding()}.navigationTitle("التقدم")}
}
