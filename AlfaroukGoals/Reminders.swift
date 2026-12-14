import Foundation
import UserNotifications

enum Reminders {
    @MainActor static func schedule(id:String,title:String,date:Date,completion:@escaping @MainActor (String?)->Void) {
        let center=UNUserNotificationCenter.current()
        center.requestAuthorization(options:[.alert,.sound,.badge]) { granted,error in
            guard granted else {Task { @MainActor in completion(error?.localizedDescription ?? "لم تسمح بالإشعارات؛ المهمة محفوظة") };return}
            let content=UNMutableNotificationContent();content.title=title;content.body="حان موعد نشاطك في أهداف الفاروق";content.sound = .default
            let components=Calendar.current.dateComponents([.year,.month,.day,.hour,.minute],from:date)
            let request=UNNotificationRequest(identifier:"goals:"+id,content:content,trigger:UNCalendarNotificationTrigger(dateMatching:components,repeats:false))
            center.add(request) { error in Task { @MainActor in completion(error?.localizedDescription) } }
        }
    }
}
