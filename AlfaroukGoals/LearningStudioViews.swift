import SwiftUI

struct NativeLearningView:View {
    @EnvironmentObject var store:GoalStore
    var journeys:[(key:String,title:String)] {
        ["items","specializations"].flatMap{field in store.learning.at([.field(field)]).elements.map{(field+":"+$0.at([.field("id")]).string,$0.at([.field("title")]).string)}}
    }
    var body:some View{ScrollView{VStack(alignment:.leading,spacing:18){
        CyberPanel(title:"LEARNING COMMAND // بناء مهاراتك"){
            let units=store.learningUnits
            HStack{Metric(title:"محتوى أتممته",value:"\(units.filter(\.read).count) / \(units.count)",symbol:"book");Metric(title:"إتقان بتقييمك",value:"\(units.filter{(store.learningWorkspace.units[$0.id] ?? LearningPracticeState()).mastered(read:$0.read)}.count)",symbol:"checkmark.seal")}
            Text("الاطلاع والفهم والتطبيق والاختبار حالات مستقلة؛ دقائق الجلسات لا تمنح إتقانًا تلقائيًا.").font(.caption).foregroundStyle(.secondary)
            NavigationLink("أهداف رحلتي"){LearningGoalsView()}
            NavigationLink("المراجعات والأسئلة المستحقة"){LearningReviewQueueView()}
        }
        CyberPanel(title:"YOUR JOURNEYS // رحلاتك"){
            ForEach(journeys,id:\.key){journey in NavigationLink(journey.title){LearningJourneyView(journeyID:journey.key)}}
            NavigationLink("إضافة وإدارة الكورسات واللغات"){LearningCollection(path:[.field("items")],title:"الكورسات واللغات",kind:"items")}
            NavigationLink("التخصصات والمسارات"){LearningCollection(path:[.field("specializations")],title:"التخصصات",kind:"specializations")}
            NavigationLink("التكاليف التعليمية"){LearningCollection(path:[.field("assignments")],title:"تكاليف التعلم",kind:"assignments")}
        }
        CyberPanel(title:"NEXT STEPS // خطوتك التعليمية"){
            let next=store.hubActivities().filter{$0.kind == .learning || $0.kind == .card}
            ForEach(Array(next.prefix(8))){activity in HubActivityRow(activity:activity)}
        }
        NavigationLink("إنجازاتي وتجاربي العملية"){LearningPortfolioView()}
    }.padding()}.navigationTitle("التعليم")}
}
struct LearningJourneyView:View {
    @EnvironmentObject var store:GoalStore
    let journeyID:String
    var units:[LearningUnit]{store.learningUnits.filter{$0.journeyIDs.contains(journeyID)}}
    var location:LearningLocation?{let parts=journeyID.split(separator:":",maxSplits:1).map(String.init);guard parts.count==2 else{return nil};return .init(parts:[.field(parts[0]),.item(parts[1])])}
    var title:String{guard let location,let path=location.resolve(in:store.learning) else{return "رحلتي"};return store.learning.at(path).at([.field("title")]).string}
    var body:some View{List{
        Section("الصورة الكاملة"){
            Text(title).font(.title2.bold())
            LabeledContent("أتممت المحتوى",value:"\(units.filter(\.read).count) / \(units.count)")
            LabeledContent("إتقان بتقييمي",value:"\(units.filter{(store.learningWorkspace.units[$0.id] ?? LearningPracticeState()).mastered(read:$0.read)}.count)")
            if let location,let path=location.resolve(in:store.learning){NavigationLink("المستويات والمصادر وتعديل المحتوى"){LearningDetail(path:path,kind:journeyID.hasPrefix("items:") ? "items":"specializations")}}
            NavigationLink("ملفات الرحلة"){AcademicFilesView(ownerID:"journey:"+journeyID)}
        }
        Section("مهارات اللغة"){
            ForEach([("reading","القراءة"),("listening","الاستماع"),("speaking","التحدث"),("writing","الكتابة")],id:\.0){skill in
                let matching=units.filter{store.learningWorkspace.units[$0.id]?.skill==skill.0}
                LabeledContent(skill.1,value:"\(matching.filter{(store.learningWorkspace.units[$0.id] ?? LearningPracticeState()).mastered(read:$0.read)}.count) / \(matching.count)")
            }
        }
        Section("دروسي وتطبيقاتي"){
            if units.isEmpty{Text("أضف دروسًا أو تطبيقات من إدارة المحتوى")}
            ForEach(units){unit in NavigationLink{LearningStudioView(unitID:unit.id)}label:{VStack(alignment:.leading){Text(unit.title);if !unit.blockers.isEmpty{Text("متطلبات: "+unit.blockers.joined(separator:"، ")).font(.caption).foregroundStyle(.secondary)}else{Text(unit.read ? "اطلعت على المحتوى":"خطوة لم تبدأ").font(.caption)}}}}
        }
    }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)}
}
struct LearningStudioView:View {
    @EnvironmentObject var store:GoalStore
    let unitID:String
    @State private var notes=""
    @State private var takeaway=""
    @State private var action=""
    @State private var question=""
    @State private var answer=""
    @State private var focus=false
    @State private var loaded=false
    var unit:LearningUnit?{store.learningUnits.first{$0.id==unitID}}
    var progress:LearningPracticeState{store.learningWorkspace.units[unitID] ?? LearningPracticeState()}
    func update(_ change:(inout LearningPracticeState)->Void){store.updateLearningWorkspace{state in var value=state.units[unitID] ?? LearningPracticeState();change(&value);state.units[unitID]=value}}
    func flag(_ key:WritableKeyPath<LearningPracticeState,Bool>)->Binding<Bool>{Binding(get:{progress[keyPath:key]},set:{value in update{$0[keyPath:key]=value}})}
    var body:some View{Group{if let unit{Form{
        Section{Text(unit.title).font(.title2.bold());Text(unit.journeyTitle).foregroundStyle(.secondary);if !unit.blockers.isEmpty{Text("متطلبات لم تنتهِ: "+unit.blockers.joined(separator:"، ")).foregroundStyle(CyberTheme.warning)}
            if let url=URL(string:unit.value.at([.field("link")]).string),["https","http"].contains(url.scheme ?? ""){Link("افتح المصدر",destination:url)}
            Button("ابدأ جلستي"){if let activity=store.hubActivity(unitID){store.startHubSession(activity);focus=store.lifeHub.active?.activityID==unitID}}.disabled(!unit.blockers.isEmpty)
        }
        Section("دليل تقدمي"){
            Toggle("اطلعت على المحتوى / أنهيت المتطلب",isOn:Binding(get:{unit.read},set:{store.setLearningRead(unitID,read:$0)}))
            Toggle("فهمت الفكرة وأستطيع شرحها",isOn:flag(\.understood))
            Toggle("طبّقتها عمليًا",isOn:flag(\.applied))
            Toggle("اختبرت نفسي أو راجعت نتيجة التطبيق",isOn:flag(\.tested))
            Stepper("ثقتي: \(progress.confidence) من 5",value:Binding(get:{progress.confidence},set:{v in update{$0.confidence=v}}),in:0...5)
            Text(progress.mastered(read:unit.read) ? "استوفيت مراحل الإتقان بتقييمك الذاتي":"تبقى مراحل لإثبات الاستيعاب والتطبيق").font(.caption)
            Picker("المهارة",selection:Binding(get:{progress.skill},set:{v in update{$0.skill=v}})){Text("عامة").tag("general");Text("قراءة").tag("reading");Text("استماع").tag("listening");Text("تحدث").tag("speaking");Text("كتابة").tag("writing")}
            Stepper("جلسة مقترحة: \(progress.minutes) دقيقة",value:Binding(get:{progress.minutes},set:{v in update{$0.minutes=v}}),in:5...240,step:5)
        }
        Section("معرفتي وتطبيقي"){
            TextField("ملاحظاتي",text:$notes,axis:.vertical).lineLimit(3...8)
            TextField("ما الفكرة التي خرجت بها؟",text:$takeaway,axis:.vertical)
            TextField("ما الإجراء الذي سأطبقه؟",text:$action,axis:.vertical)
            Button("حفظ ملاحظاتي"){store.saveLearningNotes(unitID,notes:notes,takeaway:takeaway,nextAction:action)}
            NavigationLink("ملفاتي وأدلة التطبيق"){AcademicFilesView(ownerID:unitID)}
        }
        Section("المراجعة"){
            Toggle("موعد للمراجعة",isOn:Binding(get:{progress.reviewAt != nil},set:{value in update{$0.reviewAt=value ? Date().addingTimeInterval(86400):nil}}))
            if progress.reviewAt != nil{DatePicker("الموعد",selection:Binding(get:{progress.reviewAt ?? Date()},set:{date in update{$0.reviewAt=date}}))}
            Button("أنجزت هذه المراجعة"){update{$0.reviewAt=nil}}
            TextField("سؤال أختبر نفسي به",text:$question,axis:.vertical)
            TextField("إجابتي المرجعية",text:$answer,axis:.vertical)
            Button("إضافة بطاقة مراجعة"){let card=LearningCard(unitID:unitID,question:question,answer:answer);store.updateLearningWorkspace{$0.cards.append(card)};question="";answer=""}.disabled(question.trimmingCharacters(in:.whitespaces).isEmpty || answer.trimmingCharacters(in:.whitespaces).isEmpty)
            ForEach(store.learningWorkspace.cards.filter{$0.unitID==unitID}){card in NavigationLink(card.question){LearningCardReviewView(cardID:card.id)}}
        }
    }.navigationTitle("مساحة التعلم").onAppear{if !loaded{notes=unit.value.at([.field("notes")]).string;takeaway=progress.takeaway;action=progress.nextAction;loaded=true}}}else{ContentUnavailableView("هذا المحتوى لم يعد موجودًا",systemImage:"book.closed")}}
    .sheet(isPresented:$focus){NavigationStack{HubSessionView()}}
    .onChange(of:progress.takeaway){old,value in if takeaway==old{takeaway=value}}
    .onChange(of:progress.nextAction){old,value in if action==old{action=value}}}
}
struct LearningCardReviewView:View {
    @EnvironmentObject var store:GoalStore
    let cardID:String
    @State private var revealed=false
    var card:LearningCard?{store.learningWorkspace.cards.first{$0.id==cardID}}
    var body:some View{Form{if let card{
        Section("اختبر نفسك"){Text(card.question).font(.title3);Button(revealed ? "إخفاء الإجابة":"إظهار الإجابة"){revealed.toggle()};if revealed{Text(card.answer).textSelection(.enabled)}}
        Section("تقييمي الذاتي"){
            Button("احتجت مراجعة"){rate(easy:false)}.disabled(!revealed)
            Button("تذكّرت الإجابة بسهولة"){rate(easy:true)}.disabled(!revealed)
            LabeledContent("موعد المراجعة",value:Dates.day(card.due))
            if let unit=store.learningUnits.first(where:{$0.id==card.unitID}){NavigationLink("ارجع للدرس"){LearningStudioView(unitID:unit.id)}}
        }
    }else{Text("البطاقة لم تعد موجودة")}}.navigationTitle("بطاقة المراجعة")}
    func rate(easy:Bool){store.updateLearningWorkspace{state in if let i=state.cards.firstIndex(where:{$0.id==cardID}){state.cards[i].rate(easy:easy)}};revealed=false}
}
struct LearningReviewQueueView:View {
    @EnvironmentObject var store:GoalStore
    var body:some View{List{
        Section("المستحق الآن"){ForEach(store.learningWorkspace.cards.filter{$0.due<=Date()}.sorted{$0.due<$1.due}){card in NavigationLink(card.question){LearningCardReviewView(cardID:card.id)}}}
        Section("مراجعة محتوى"){ForEach(store.learningUnits.filter{let date=store.learningWorkspace.units[$0.id]?.reviewAt;return date != nil && date!<=Date()}){u in NavigationLink(u.title){LearningStudioView(unitID:u.id)}}}
    }.navigationTitle("مراجعاتي")}
}
struct LearningGoalsView:View {
    @EnvironmentObject var store:GoalStore
    @State private var title=""
    @State private var selected=Set<String>()
    @State private var hasDeadline=false
    @State private var deadline=Date().addingTimeInterval(2592000)
    var body:some View{Form{
        Section("هدفي القادم"){
            TextField("ما الذي أريد أن أستطيع فعله؟",text:$title)
            ForEach(["items","specializations"],id:\.self){field in ForEach(store.learning.at([.field(field)]).elements,id:\.self){item in
                let key=field+":"+item.at([.field("id")]).string
                Toggle(item.at([.field("title")]).string,isOn:Binding(get:{selected.contains(key)},set:{if $0{selected.insert(key)}else{selected.remove(key)}}))
            }}
            Toggle("موعد مستهدف",isOn:$hasDeadline);if hasDeadline{DatePicker("الهدف في",selection:$deadline,in:Date()...,displayedComponents:.date)}
            Button("حفظ الهدف"){let goal=LearningGoal(title:title,journeyIDs:Array(selected),targetDate:hasDeadline ? deadline:nil);store.updateLearningWorkspace{$0.goals.append(goal)};title="";selected=[]}.disabled(title.trimmingCharacters(in:.whitespaces).isEmpty || selected.isEmpty)
        }
        Section("تقدم أهدافي"){
            ForEach(store.learningWorkspace.goals){goal in
                let units=store.learningUnits.filter{!Set(goal.journeyIDs).isDisjoint(with:$0.journeyIDs)}
                let mastered=units.filter{(store.learningWorkspace.units[$0.id] ?? LearningPracticeState()).mastered(read:$0.read)}.count
                VStack(alignment:.leading){Text(goal.title).font(.headline);Text("\(mastered) / \(units.count) خطوات مستوفية للإتقان الذاتي");if !units.isEmpty{ProgressView(value:Double(mastered),total:Double(units.count))};if let date=goal.targetDate{Text("الموعد المستهدف: "+Dates.day(date)).font(.caption)}}
            }.onDelete{indices in let ids=Set(indices.map{store.learningWorkspace.goals[$0].id});store.updateLearningWorkspace{$0.goals.removeAll{ids.contains($0.id)}}}
        }
    }.navigationTitle("أهداف التعلم")}
}
struct LearningPortfolioView:View {
    @EnvironmentObject var store:GoalStore
    var body:some View{List{
        Section("أدلة تعلمي"){
            ForEach(store.learningUnits.filter{let p=store.learningWorkspace.units[$0.id] ?? LearningPracticeState();return p.applied || !p.takeaway.isEmpty}){unit in NavigationLink{LearningStudioView(unitID:unit.id)}label:{VStack(alignment:.leading){Text(unit.title).font(.headline);Text(store.learningWorkspace.units[unit.id]?.takeaway ?? "").font(.caption)}}}
        }
        Section("سجل الجلسات"){
            ForEach(store.lifeHub.sessions.sorted{($0.finishedAt ?? .distantPast)>($1.finishedAt ?? .distantPast)}){s in VStack(alignment:.leading){Text(s.title).font(.headline);Text("\(s.accumulatedSeconds/60) دقيقة · \(Dates.day(s.finishedAt ?? Date()))").font(.caption);if !s.notes.isEmpty{Text(s.notes)};if !s.nextStep.isEmpty{Text("التالي: "+s.nextStep)}}}
        }
    }.navigationTitle("ملف إنجازي")}
}
