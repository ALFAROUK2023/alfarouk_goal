import SwiftUI

struct QuranVerseRoute:View {
    let verseID:String
    @EnvironmentObject var store:GoalStore
    @State private var verse:QuranVerse?
    var body:some View{Group{if let verse{QuranVersePracticeView(verse:verse)}else{Text("جارٍ فتح الآية")}}.task{store.perform{verse=try QuranResources.verses().first{$0.id==verseID}}}}
}

struct QuranCommandView:View {
    @EnvironmentObject var store:GoalStore
    @State private var verses:[QuranVerse]=[]
    var body:some View{List{
        Section("وردك وخطتك"){
            NavigationLink("المصحف · استكمل موضعك"){MadinahMushafView()}
            NavigationLink("خططي الشخصية"){QuranPlansView()}
            Button("تجهيز ورد اليوم في الرئيسية"){store.prepareQuranToday()}
            ForEach(store.rows("quran_records").filter{!$0.complete && $0.dateKey<=Dates.day()}){record in NavigationLink(record.title){QuranPracticeView(recordID:record.id)}}
        }
        Section("الحفظ والتثبيت"){
            let summary=QuranSummary(records:store.rows("quran_records"),verses:verses)
            LabeledContent("آيات مسجلة محفوظة",value:"\(summary.memory.values.reduce(0){$0+$1.count})")
            LabeledContent("مواضع اختبرتها بتقييم مرتفع",value:"\(store.quranWorkspace.verses.values.filter{$0.rating>=4 && $0.lastTest != nil}.count)")
            Text("الحفظ من سجل الحفظ؛ التثبيت تقييم تسميع مستقل. التلاوة لا تُحسب حفظًا.").font(.caption)
            NavigationLink("التسميع والمراجعات والمتشابهات"){QuranVerseQueueView()}
            NavigationLink("سجل الحفظ السابق"){QuranLogView()}
            NavigationLink("كل الجلسات وتعديلها"){RecordListView(table:"quran_records",title:"جلسات القرآن")}
        }
    }.navigationTitle("القرآن الكريم").task{store.perform{verses=try QuranResources.verses()}}
    }
}
struct QuranPlansView:View {
    @EnvironmentObject var store:GoalStore
    @State private var verses:[QuranVerse]=[]
    @State private var title=""
    @State private var kind="memorization"
    @State private var first=0
    @State private var last=6
    @State private var quantity=3
    @State private var weekdays=Set(1...7)
    var body:some View{Form{
        Section("خطة بالآيات"){
            TextField("اسم الخطة",text:$title)
            Picker("النوع",selection:$kind){Text("حفظ").tag("memorization");Text("مراجعة").tag("revision");Text("تلاوة").tag("recitation")}
            if !verses.isEmpty{
                Picker("من",selection:$first){ForEach(Array(verses.enumerated()),id:\.offset){i,v in Text("\(surahName(v.surah)) : \(v.ayah)").tag(i)}}
                Picker("إلى",selection:$last){ForEach(Array(verses.enumerated()),id:\.offset){i,v in Text("\(surahName(v.surah)) : \(v.ayah)").tag(i)}}
            }
            Stepper("\(quantity) آيات في اليوم",value:$quantity,in:1...100)
            ForEach(1...7,id:\.self){day in Toggle(["الإثنين","الثلاثاء","الأربعاء","الخميس","الجمعة","السبت","الأحد"][day-1],isOn:Binding(get:{weekdays.contains(day)},set:{if $0{weekdays.insert(day)}else{weekdays.remove(day)}}))}
            Button("حفظ الخطة"){
                let plan=QuranPlan(title:title,kind:kind,first:first,last:last,cursor:first,quantity:quantity,weekdays:Array(weekdays))
                store.updateQuran{$0.plans.append(plan)};title=""
            }.disabled(title.trimmingCharacters(in:.whitespaces).isEmpty || first>last || last>=verses.count || weekdays.isEmpty)
        }
        Section("خططي"){
            ForEach(store.quranWorkspace.plans){plan in VStack(alignment:.leading){
                Text(plan.title).font(.headline)
                Text("\(max(0,min(plan.last+1,plan.cursor)-plan.first)) / \(plan.last-plan.first+1) آيات من الخطة")
                Toggle("الخطة نشطة",isOn:Binding(get:{plan.active},set:{value in store.updateQuran{state in if let i=state.plans.firstIndex(where:{$0.id==plan.id}){state.plans[i].active=value}}})).disabled(plan.cursor>plan.last)
            }}
        }
    }.navigationTitle("خطط القرآن").task{store.perform{verses=try QuranResources.verses()}}}
}
struct QuranPracticeView:View {
    @EnvironmentObject var store:GoalStore
    let recordID:String
    @State private var verses:[QuranVerse]=[]
    @State private var focus=false
    var record:Record?{store.rows("quran_records").first{$0.id==recordID}}
    var body:some View{List{if let record{
        Section{Text(record.title).font(.headline)
            Text("\(surahName(record.number("surahNumber"))) : \(record.number("fromAyah")) — \(surahName(max(1,record.number("endSurahNumber")))) : \(record.number("toAyah"))")
            Text(record.text("type")=="recitation" ? "ورد تلاوة؛ لا يؤكد الحفظ":"تسجيل الإكمال مستقل عن تقييم التسميع")
            Button("جلسة تركيز لهذا الورد") {if let a=store.hubActivity("task:quran_"+record.id){store.startHubSession(a);focus=store.lifeHub.active?.activityID==a.id}}
            if !record.complete{Button("أتممت هذا الورد"){store.finishQuranPractice(record)}}else{Label("ورد مكتمل",systemImage:"checkmark.circle")}
            NavigationLink("تفاصيل السجل وتعديله"){EntityWorkspace(initial:record,table:"quran_records")}
            if record.complete{Button("إلغاء إنجاز الورد"){store.perform{try store.toggle(record,table:"quran_records")}}}
        }
        ForEach(verses.filter{v in
            if record.number("surahNumber")<=0{return v.page>=record.number("fromPage") && v.page<=record.number("toPage")}
            let end=max(record.number("surahNumber"),record.number("endSurahNumber"))
            return v.surah>=record.number("surahNumber") && v.surah<=end && (v.surah != record.number("surahNumber") || v.ayah>=record.number("fromAyah")) && (v.surah != end || v.ayah<=record.number("toAyah"))
        }){v in NavigationLink("\(v.surah):\(v.ayah) · "+v.text){QuranVersePracticeView(verse:v)}}
    }else{Text("الورد لم يعد موجودًا")}}.navigationTitle("ورد القرآن").task{store.perform{verses=try QuranResources.verses()}}.sheet(isPresented:$focus){NavigationStack{HubSessionView()}}}
}
struct QuranVersePracticeView:View {
    @EnvironmentObject var store:GoalStore
    let verse:QuranVerse
    @State private var draft=QuranVersePractice()
    @State private var reveal=false
    var body:some View{Form{
        Section("تسميع ذاتي · \(verse.surah):\(verse.ayah)"){
            Button(reveal ? "إخفاء الآية":"إظهار الآية للتحقق"){reveal.toggle()}
            if reveal{Text(verse.text).font(.title2)}
            NavigationLink("التلاوة والتفسير"){VerseDetailView(verse:verse)}
            Picker("تقييمي بعد التسميع",selection:$draft.rating){Text("لم أقيّم").tag(0);ForEach(1...5,id:\.self){Text("\($0) / 5").tag($0)}}
            Button("تسجيل التسميع وتحديد المراجعة"){
                draft.lastTest=Date();draft.due=QuranPracticeEngine.nextReview(rating:draft.rating,now:Date());save()
            }.disabled(!reveal || draft.rating==0)
            if let due=draft.due{LabeledContent("المراجعة القادمة",value:Dates.day(due))}
        }
        Section("مواضعي"){
            TextField("خطأ أكرر الوقوع فيه",text:$draft.mistake,axis:.vertical)
            TextField("متشابه أو موضع يلتبس علي",text:$draft.similar,axis:.vertical)
            TextField("ملاحظة",text:$draft.note,axis:.vertical)
            Toggle("علامة مرجعية",isOn:$draft.bookmarked)
            Button("حفظ الملاحظات والعلامة"){
                let note=draft.note,mistake=draft.mistake,similar=draft.similar,bookmark=draft.bookmarked
                store.updateQuran{state in var value=state.verses[verse.id] ?? QuranVersePractice();value.note=note;value.mistake=mistake;value.similar=similar;value.bookmarked=bookmark;state.verses[verse.id]=value}
            }
        }
    }.navigationTitle("تثبيت الآية").onAppear{draft=store.quranWorkspace.verses[verse.id] ?? QuranVersePractice()}}
    func save(){let value=draft;store.updateQuran{$0.verses[verse.id]=value}}
}
struct QuranVerseQueueView:View {
    @EnvironmentObject var store:GoalStore
    @State private var verses:[QuranVerse]=[]
    @State private var surah=1
    var body:some View{List{
        Section("مراجعة مستحقة"){ForEach(verses.filter{(store.quranWorkspace.verses[$0.id]?.due ?? .distantFuture)<=Date()}){v in NavigationLink("\(surahName(v.surah)) : \(v.ayah)"){QuranVersePracticeView(verse:v)}}}
        Section("علاماتي والأخطاء والمتشابهات"){ForEach(verses.filter{v in let s=store.quranWorkspace.verses[v.id] ?? QuranVersePractice();return s.bookmarked || !s.mistake.isEmpty || !s.similar.isEmpty}){v in NavigationLink("\(surahName(v.surah)) : \(v.ayah)"){QuranVersePracticeView(verse:v)}}}
        Section("اختيار آية للتسميع"){Picker("السورة",selection:$surah){ForEach(1...114,id:\.self){Text(surahName($0)).tag($0)}}
            ForEach(verses.filter{$0.surah==surah}){v in NavigationLink("آية \(v.ayah)"){QuranVersePracticeView(verse:v)}}
        }
    }.navigationTitle("التثبيت والمراجعة").task{store.perform{verses=try QuranResources.verses()}}}
}
