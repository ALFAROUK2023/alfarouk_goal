import Foundation
import SwiftUI

struct PeriodMetrics {
    var total=0;var completed=0;var points=0;var overdue=0;var lectures=0;var assignments=0;var milestones=0
    var rate:Double{total>0 ? Double(completed)/Double(total)*100:0}
    static func compute(document:[String:JSONValue],start:Date,end:Date,category:String="",now:Date=Date())->PeriodMetrics {
        var result=PeriodMetrics()
        func includes(_ date:Date)->Bool{date>=start && date<=end}
        let tasks=DomainEngine.records(document,"tasks").filter{!$0.text("sourceType").hasPrefix("club") && (category.isEmpty || $0.text("category")==category) && includes($0.start)}
        result.total=tasks.filter{$0.text("status") != "cancelled"}.count
        let completed=tasks.filter{r in r.complete && (DomainEngine.instant(r.text("completedAt")) ?? r.start)<=end}
        result.completed=completed.count
        result.points=completed.filter{!$0.text("sourceType").hasPrefix("university_")}.reduce(0){$0+$1.number("points")}
        result.overdue=tasks.filter{$0.dynamicStatus(at:now)=="overdue"}.count
        let lectures=DomainEngine.records(document,"lectures").filter{$0.flag("isCompleted") && includes(DomainEngine.instant($0.text("completedAt")) ?? $0.start)}
        result.lectures=lectures.count;result.points+=lectures.count*25
        let assignments=DomainEngine.records(document,"assignments").filter{$0.complete && includes(DomainEngine.instant($0.text("completedAt")) ?? Dates.parse($0.dateKey))}
        result.assignments=assignments.count;result.points+=assignments.reduce(0){$0+$1.number("points")}
        result.milestones=DomainEngine.records(document,"projects").flatMap{project in project.milestones.filter{$0.flag("isCompleted") && includes(DomainEngine.instant($0.text("completedAt")) ?? Dates.parse(project.dateKey))}}.count
        return result
    }
}
enum Analytics {
    static func weekStart(_ now:Date)->Date {
        DomainEngine.calendar.date(byAdding:.day,value:-(DomainEngine.weekday(now)+1)%7,to:DomainEngine.calendar.startOfDay(for:now)) ?? now
    }
    static func streak(snapshots:[Record],now:Date=Date())->Int {
        let days=Set(snapshots.filter{$0.number("completedTasksCount")>0}.map{$0.text("dateStr")})
        var day=DomainEngine.calendar.startOfDay(for:now)
        if !days.contains(Dates.day(day)){day=DomainEngine.calendar.date(byAdding:.day,value:-1,to:day) ?? day}
        var count=0
        while days.contains(Dates.day(day)) && count<36600{count+=1;day=DomainEngine.calendar.date(byAdding:.day,value:-1,to:day) ?? day.addingTimeInterval(-86400)}
        return count
    }
    static func insight(current:PeriodMetrics,previous:PeriodMetrics,inProgress:Bool)->String {
        let delta=current.rate-previous.rate,tasks=current.completed-previous.completed
        if current.total+previous.total==0 && current.points+previous.points==0 && current.milestones+previous.milestones==0{return "لا توجد بيانات كافية لإجراء مقارنة دقيقة بين الفترتين."}
        if delta>2 || (delta>=0 && tasks>0){return String(format:"تحسّن الأداء. تغيّر معدل الإنجاز بمقدار %.1f نقطة مئوية، وتغيّر رصيد النقاط بمقدار %d.",delta,current.points-previous.points)}
        if delta < -5 && tasks<=0{return inProgress ? "الفترة الحالية ما زالت جارية ولم تنتهِ بعد؛ حافظ على وتيرة العمل لإتمام المهام المتبقية.":"تراجع طفيف في معدل إكمال المهام مقارنة بالفترة السابقة. راجع المهام المتأخرة لتعديل خطتك."}
        return "مستوى الأداء والالتزام مستقر ومتوازن مع الفترة السابقة، حافظ على هذا الانضباط."
    }
    static func weeklyInsights(document:[String:JSONValue],now:Date=Date())->[String] {
        let start=Dates.day(weekStart(now));let end=Dates.day(DomainEngine.calendar.date(byAdding:.day,value:6,to:weekStart(now)) ?? now)
        let tasks=DomainEngine.records(document,"tasks").filter{$0.dateKey>=start && $0.dateKey<=end && $0.text("status") != "cancelled" && !$0.text("sourceType").hasPrefix("club")}
        var result=[String]()
        if !tasks.isEmpty{
            let rate=Int((Double(tasks.filter(\.complete).count)/Double(tasks.count)*100).rounded())
            result.append(rate>=80 ? "أنجزت \(rate)% من مهامك هذا الأسبوع بأداء وانضباط استثنائي.":(rate>=50 ? "أنجزت \(rate)% من مهامك هذا الأسبوع، استمر في رفع وتيرة الإنجاز.":"معدل إنجازك \(rate)% هذا الأسبوع. ركّز على الأولويات الأساسية لتدارك الخطة."))
        }
        let lectures=DomainEngine.records(document,"lectures").filter{$0.dateKey>=start && $0.dateKey<=end}
        if !lectures.isEmpty{result.append("أكملت \(lectures.filter{$0.flag("isCompleted")}.count) من أصل \(lectures.count) محاضرات مخططة هذا الأسبوع.")}
        let overdue=DomainEngine.records(document,"tasks").filter{$0.dynamicStatus(at:now)=="overdue"}.count
        if overdue>0{result.append("لديك \(overdue) مهام متأخرة تحتاج إلى المراجعة وإعادة الجدولة.")}
        let snapshots=DomainEngine.records(document,"daily_snapshots").filter{$0.text("dateStr")>=start && $0.text("dateStr")<=end && $0.number("completedTasksCount")>0}
        if let best=snapshots.max(by:{($0.fields["progressPercentage"]?.double ?? 0) < ($1.fields["progressPercentage"]?.double ?? 0)}){
            result.append("كان يوم \(weekdayName(DomainEngine.weekday(Dates.parse(best.text("dateStr"))))) أفضل أيامك من حيث الإنجاز بنسبة \(best.number("progressPercentage"))%.")
        }
        return result
    }
}
struct PeriodComparisonView:View {
    @EnvironmentObject var store:GoalStore
    @State private var mode=0
    @State private var from=Date()
    @State private var through=Date()
    @State private var previousFrom=Calendar.current.date(byAdding:.day,value:-1,to:Date()) ?? Date()
    @State private var previousThrough=Calendar.current.date(byAdding:.day,value:-1,to:Date()) ?? Date()
    @State private var category=""
    var periods:(Date,Date,Date,Date){
        let now=Date(),today=DomainEngine.calendar.startOfDay(for:Date())
        if mode==0{let previous=DomainEngine.calendar.date(byAdding:.day,value:-1,to:today) ?? today;return(today,now,previous,previous.addingTimeInterval(now.timeIntervalSince(today)))}
        if mode==1{let first=Analytics.weekStart(now);let previous=DomainEngine.calendar.date(byAdding:.day,value:-7,to:first) ?? first;return(first,now,previous,previous.addingTimeInterval(now.timeIntervalSince(first)))}
        if mode==2{
            let first=DomainEngine.calendar.date(from:DomainEngine.calendar.dateComponents([.year,.month],from:now)) ?? today
            let previous=DomainEngine.calendar.date(byAdding:.month,value:-1,to:first) ?? first
            return(first,now,previous,min(first.addingTimeInterval(-0.001),previous.addingTimeInterval(now.timeIntervalSince(first))))
        }
        let end=(DomainEngine.calendar.date(byAdding:.day,value:1,to:DomainEngine.calendar.startOfDay(for:through)) ?? through).addingTimeInterval(-0.001)
        let previousEnd=(DomainEngine.calendar.date(byAdding:.day,value:1,to:DomainEngine.calendar.startOfDay(for:previousThrough)) ?? previousThrough).addingTimeInterval(-0.001)
        return(DomainEngine.calendar.startOfDay(for:from),end,DomainEngine.calendar.startOfDay(for:previousFrom),previousEnd)
    }
    var body:some View {
        let p=periods
        let current=PeriodMetrics.compute(document:store.document,start:p.0,end:p.1,category:category)
        let previous=PeriodMetrics.compute(document:store.document,start:p.2,end:p.3,category:category)
        Form {
            Picker("الفترة",selection:$mode){Text("اليوم").tag(0);Text("الأسبوع").tag(1);Text("الشهر").tag(2);Text("مخصص").tag(3)}
            if mode==3{DatePicker("من",selection:$from,displayedComponents:.date);DatePicker("إلى",selection:$through,in:from...,displayedComponents:.date);DatePicker("الفترة السابقة من",selection:$previousFrom,displayedComponents:.date);DatePicker("الفترة السابقة إلى",selection:$previousThrough,in:previousFrom...,displayedComponents:.date)}
            Picker("المجال",selection:$category){Text("الكل").tag("");ForEach(Array(Set(store.rows("tasks").map{$0.text("category")})).sorted(),id:\.self){Text($0).tag($0)}}
            Section("الحالية / السابقة"){
                LabeledContent("إكمال المهام",value:"\(current.completed) / \(previous.completed)")
                LabeledContent("معدل الإنجاز",value:String(format:"%.1f٪ / %.1f٪",current.rate,previous.rate))
                LabeledContent("النقاط",value:"\(current.points) / \(previous.points)")
                LabeledContent("المحاضرات",value:"\(current.lectures) / \(previous.lectures)")
                LabeledContent("التكاليف",value:"\(current.assignments) / \(previous.assignments)")
                LabeledContent("مراحل المشاريع",value:"\(current.milestones) / \(previous.milestones)")
            }
            Section("الاستنتاج"){Text(Analytics.insight(current:current,previous:previous,inProgress:mode != 3))}
        }.navigationTitle("مقارنة الأداء")
    }
}
