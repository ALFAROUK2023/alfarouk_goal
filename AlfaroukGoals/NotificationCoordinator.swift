import Foundation
import UserNotifications
import Combine
import SwiftUI

@MainActor final class NotificationCoordinator:NSObject,ObservableObject,UNUserNotificationCenterDelegate {
    static let shared=NotificationCoordinator()
    @Published var destination:String?
    @Published var warning:String?
    private var generation=0
    override init(){super.init();UNUserNotificationCenter.current().delegate=self}
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse,withCompletionHandler completionHandler:@escaping()->Void){
        let destination=response.notification.request.content.userInfo["destination"] as? String
        Task{@MainActor in self.destination=destination};completionHandler()
    }
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification,withCompletionHandler completionHandler:@escaping(UNNotificationPresentationOptions)->Void){completionHandler([.banner,.sound])}
    struct Planned {let id:String;let title:String;let date:Date;let destination:String}
    func refresh(document:[String:JSONValue]) {
        generation+=1;let version=generation
        Task {
            let center=UNUserNotificationCenter.current()
            let settings=await center.notificationSettings()
            guard generation==version else{return}
            let old=await center.pendingNotificationRequests()
            guard generation==version else{return}
            let owned=old.filter{$0.identifier.hasPrefix("goals:")}.map(\.identifier)
            center.removePendingNotificationRequests(withIdentifiers:owned)
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else{return}
            if ["0","false"].contains(DomainEngine.preference(document,key:"notificationsEnabled")){return}
            let planned=Self.plan(document:document,now:Date())
            warning=planned.count>60 ? "تمت جدولة أقرب 60 تنبيهًا. تُحدّث المواعيد عند فتح التطبيق.":nil
            for entry in planned.prefix(60) {
                guard generation==version else{return}
                let content=UNMutableNotificationContent();content.title=entry.title;content.body="أهداف الفاروق";content.sound = .default
                content.userInfo=["destination":entry.destination]
                let trigger=UNCalendarNotificationTrigger(dateMatching:DomainEngine.calendar.dateComponents([.year,.month,.day,.hour,.minute],from:entry.date),repeats:false)
                do{try await center.add(UNNotificationRequest(identifier:"goals:"+entry.id,content:content,trigger:trigger))}catch{warning=error.localizedDescription}
            }
        }
    }
    static func plan(document:[String:JSONValue],now:Date)->[Planned] {
        var result=[Planned]()
        func add(_ id:String,_ title:String,_ date:Date?,_ destination:String){if let date,date>now{result.append(Planned(id:id,title:title,date:date,destination:destination))}}
        for task in DomainEngine.records(document,"tasks") where !task.complete && !["cancelled","skipped"].contains(task.text("status")) {
            let direct=DomainEngine.instant(task.text("iosReminderAt"))
            let lead=task.fields["reminderLeadMinutes"]
            let scheduled = !task.text("startTime").isEmpty && lead != nil && lead != .null ? task.start.addingTimeInterval(-Double(task.number("reminderLeadMinutes"))*60):nil
            add("task:"+task.id,task.title,direct ?? scheduled,"task:"+task.id)
        }
        let raw=JSONValue.string(DomainEngine.preference(document,key:"dailyReminders")).decoded
        for reminder in raw.elements {
            let id=reminder.at([.field("id")]).string,title=reminder.at([.field("title")]).string,destination=reminder.at([.field("destination")]).string
            if let once=DomainEngine.instant(reminder.at([.field("once")]).string){add("daily:"+id,title,once,destination);continue}
            let days=reminder.at([.field("weekdays")]).elements.map(\.integer)
            for offset in 0...7 {
                guard let day=DomainEngine.calendar.date(byAdding:.day,value:offset,to:now),days.contains(DomainEngine.weekday(day)) else{continue}
                let date=DomainEngine.calendar.date(bySettingHour:reminder.at([.field("hour")]).integer,minute:reminder.at([.field("minute")]).integer,second:0,of:day)
                add("daily:\(id):\(offset)",title,date,destination)
            }
        }
        let study=JSONValue.string(DomainEngine.preference(document,key:"studyPlanner")).decoded
        let academicRaw=DomainEngine.preference(document,key:"academicSystemV1")
        if let academic=try? JSONDecoder().decode(AcademicState.self,from:Data(academicRaw.utf8)) {
            for (key,preparation) in academic.lectures {
                if !preparation.reviewed{add("academic-review:"+key,"موعد مراجعة محاضرة",preparation.nextReview,"activity:lecture-review:"+key)}
                if preparation.preparationFraction<1{add("academic-preparation:"+key,"موعد تحضير محاضرة",preparation.preparationReminder,"activity:preparation:"+key)}
            }
        }
        let workspaceRaw=DomainEngine.preference(document,key:"learningWorkspaceV1")
        if let quran=try? HubPreferences.decode(QuranWorkspace.self,key:"quranWorkspaceV1",document:document,fallback:{QuranWorkspace()}) {
            for (id,practice) in quran.verses{add("quran-review:"+id,"موعد تثبيت آية "+id,practice.due,"activity:quran-review:"+id)}
        }
        if let workspace=try? JSONDecoder().decode(LearningWorkspace.self,from:Data(workspaceRaw.utf8)){
            for (id,progress) in workspace.units{add("learning-review:"+id,"مراجعة محتوى تعليمي",progress.reviewAt,"activity:"+id)}
            for card in workspace.cards{add("learning-card:"+card.id,card.question,card.due,"activity:card:"+card.id)}
        }
        for exam in study.at([.field("exams")]).elements {
            guard let date=DomainEngine.instant(exam.at([.field("date")]).string) else{continue}
            for lead in [0,60,1440]{add("exam:\(exam.at([.field("id")]).string):\(lead)","اختبار "+exam.at([.field("title")]).string,date.addingTimeInterval(-Double(lead)*60),"university")}
        }
        let learning=JSONValue.string(DomainEngine.preference(document,key:"independentLearning")).decoded
        for field in ["items","assignments"]{
            for item in learning.at([.field(field)]).elements where item.at([.field("completedAt")]).string.isEmpty{
                add("learn:"+item.at([.field("id")]).string,item.at([.field("title")]).string,DomainEngine.instant(item.at([.field("reminderAt")]).string),"education")
            }
        }
        for spec in learning.at([.field("specializations")]).elements{
            for slot in spec.at([.field("studySlots")]).elements{
                for offset in 0...7{
                    guard let day=DomainEngine.calendar.date(byAdding:.day,value:offset,to:now),DomainEngine.weekday(day)==slot.at([.field("weekday")]).integer else{continue}
                    let date=DomainEngine.calendar.date(bySettingHour:slot.at([.field("hour")]).integer,minute:slot.at([.field("minute")]).integer,second:0,of:day)
                    add("study:\(slot.at([.field("id")]).string):\(offset)","دراسة التخصص · "+spec.at([.field("title")]).string,date,"education")
                }
            }
        }
        for r in DomainEngine.records(document,"quran_records") where r.complete{
            add("quran:"+r.id,"مراجعة القرآن",DomainEngine.instant(r.text("reviewReminderAt")),"quran")
            let date=Dates.parse(String((r.text("completedAt").isEmpty ? r.dateKey:r.text("completedAt")).prefix(10)))
            for day in [15,24,25]{
                if day==15 && r.text("result") != "متقن"{continue}
                let next=DomainEngine.calendar.date(byAdding:.day,value:day,to:date).flatMap{DomainEngine.calendar.date(bySettingHour:19,minute:0,second:0,of:$0)}
                add("cycle:\(r.id):\(day)",day==25 ? "مقطع يحتاج إعادة تثبيت":"حان وقت مراجعة القرآن",next,"quran")
            }
        }
        return result.sorted{$0.date<$1.date}
    }
}
struct ReminderCenterView:View {
    @EnvironmentObject var store:GoalStore
    @State private var title=""
    @State private var destination="tasks"
    @State private var time=Date()
    @State private var days:Set<Int>=[6,7,1,2,3,4,5]
    var reminders:[JSONValue]{store.preferenceJSON("dailyReminders").elements}
    var body:some View {
        Form {
            Section("تذكير متكرر"){
                TextField("العنوان",text:$title)
                Picker("الوجهة",selection:$destination){Text("المهام").tag("tasks");Text("الجامعة").tag("university");Text("التعلم").tag("education");Text("المصحف").tag("mushaf");Text("القرآن").tag("quran")}
                DatePicker("الوقت",selection:$time,displayedComponents:.hourAndMinute)
                ForEach([6,7,1,2,3,4,5],id:\.self){day in Toggle(weekdayName(day),isOn:Binding(get:{days.contains(day)},set:{if $0{days.insert(day)}else{days.remove(day)}}))}
                Button("حفظ"){
                    let components=DomainEngine.calendar.dateComponents([.hour,.minute],from:time)
                    let item:JSONValue = .object(["id":.string(UUID().uuidString),"title":.string(title),"destination":.string(destination),"hour":.number(Double(components.hour ?? 0)),"minute":.number(Double(components.minute ?? 0)),"weekdays":.array(days.sorted().map{.number(Double($0))})])
                    store.setPreferenceJSON("dailyReminders",value:.array(reminders+[item]));title=""
                    UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound,.badge]){_,_ in Task{@MainActor in NotificationCoordinator.shared.refresh(document:store.document)}}
                }.disabled(title.isEmpty || days.isEmpty)
            }
            Section("التذكيرات المحفوظة"){
                ForEach(Array(reminders.enumerated()),id:\.offset){_,item in Text(item.at([.field("title")]).string)}.onDelete{indices in store.setPreferenceJSON("dailyReminders",value:.array(reminders.enumerated().filter{!indices.contains($0.offset)}.map(\.element)))}
            }
        }.navigationTitle("مركز التنبيهات")
    }
}
