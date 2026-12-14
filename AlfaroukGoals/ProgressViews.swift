import SwiftUI
import Charts

struct DayScore: Identifiable { let date:Date; let score:Double;var id:Date {date} }
struct ProgressViewScreen: View {
    @EnvironmentObject var store: GoalStore
    @State private var report:URL?
    var week:[DayScore] { (0..<7).reversed().map { offset in
        let d=Calendar.current.date(byAdding:.day,value:-offset,to:Date()) ?? Date()
        return DayScore(date:d,score:ProgressScore(store.rows("tasks").filter {$0.text("scheduledDate")==Dates.day(d)}).percentage)
    } }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:24) {
                Text("أسبوعك بالأرقام").font(.title.bold())
                HStack {
                    Metric(title:"رصيد النقاط",value:"\(store.rows("reward_ledger").filter{!$0.flag("isReversed")}.reduce(0){$0+$1.number("pointsAwarded")})",symbol:"star")
                    Metric(title:"أيام الاستمرار",value:"\(Analytics.streak(snapshots:store.rows("daily_snapshots")))",symbol:"flame")
                }
                ForEach(Analytics.weeklyInsights(document:store.document),id:\.self){Text($0).padding().background(.quaternary,in:RoundedRectangle(cornerRadius:16))}
                NavigationLink("الإنجازات"){RecordListView(table:"achievements",title:"الإنجازات")}
                NavigationLink("تقارير الجامعة والقرآن"){ModuleReportsView()}
                Chart(week) { item in BarMark(x:.value("اليوم",item.date,unit:.day),y:.value("الإنجاز",item.score)).foregroundStyle(.primary).cornerRadius(5) }.chartYScale(domain:0...100).frame(height:230)
                HStack { Metric(title:"المهام المكتملة",value:"\(store.rows("tasks").filter(\.complete).count)",symbol:"checkmark.circle");Metric(title:"المقررات",value:"\(store.rows("courses").count)",symbol:"graduationcap") }
                Button("تجهيز تقرير الأسبوع PDF") {
                    store.perform {
                        let start=Dates.day(Calendar.current.date(byAdding:.day,value:-6,to:Date()) ?? Date())
                        report=try ReportService.weekly(tasks:store.rows("tasks").filter {$0.text("scheduledDate")>=start && $0.text("scheduledDate")<=Dates.day()})
                    }
                }
                if let report {ShareLink("مشاركة التقرير",item:report)}
                NavigationLink("مقارنة الفترات") { PeriodComparisonView() }
                NavigationLink("سجل النشاط المستورد") { RecordListView(table:"activity_logs",title:"سجل النشاط") }
            }.padding()
        }.navigationTitle("التقدم")
    }
}
struct ComparisonView: View {
    @EnvironmentObject var store:GoalStore
    @State private var first=Calendar.current.date(byAdding:.day,value:-1,to:Date()) ?? Date()
    @State private var second=Date()
    func score(_ d:Date) -> ProgressScore { ProgressScore(store.rows("tasks").filter {$0.text("scheduledDate")==Dates.day(d)}) }
    var body: some View {
        Form {
            DatePicker("اليوم الأول",selection:$first,displayedComponents:.date)
            DatePicker("اليوم الثاني",selection:$second,displayedComponents:.date)
            LabeledContent("إنجاز اليوم الأول",value:"\(Int(score(first).percentage))٪")
            LabeledContent("إنجاز اليوم الثاني",value:"\(Int(score(second).percentage))٪")
            LabeledContent("الفرق بالنقاط المئوية",value:String(format:"%+.1f",score(second).percentage-score(first).percentage))
        }.navigationTitle("المقارنة")
    }
}
