import Foundation

enum AchievementCatalog {
    static let entries:[(String,String,String,String)]=[
        ("first_task","الخطوة الأولى","إنجاز أول مهمة بنجاح وتدشين النظام","flag"),
        ("perfect_day","اليوم الكامل","تحقيق نسبة إنجاز 100% ليوم مخطط بالكامل","star"),
        ("streak_5","انضباط متواصل","الاستمرار في إنجاز المهام لمدة 5 أيام متتالية","fire"),
        ("streak_7","أسبوع من الفولاذ","إتمام أسبوع كامل من الالتزام والإنجاز اليومي","shield"),
        ("academic_star","نجم الجامعة","إكمال 5 محاضرات أو واجبات أكاديمية بنجاح","school"),
        ("gym_warrior","محارب النادي","الالتزام بـ 3 حصص تدريبية في أسبوع واحد","fitness"),
        ("weekly_champion","بطل الأسبوع","تحقيق معدل إنجاز أسبوعي يتجاوز 80%","trophy")
    ]
    static func apply(_ input:[String:JSONValue],now:Date)->[String:JSONValue] {
        var document=input
        var records=DomainEngine.records(document,"achievements")
        if records.isEmpty{records=entries.map{Record(fields:["id":.string($0.0),"titleAr":.string($0.1),"descriptionAr":.string($0.2),"iconKey":.string($0.3),"isUnlocked":.number(0),"unlockedAt":.null])}}
        let tasks=DomainEngine.records(document,"tasks"),snapshots=DomainEngine.records(document,"daily_snapshots")
        let streak=Analytics.streak(snapshots:snapshots,now:now)
        var unlock=Set<String>()
        if tasks.contains(where:{$0.complete}){unlock.insert("first_task")}
        if snapshots.contains(where:{$0.number("plannedTasksCount")>0 && $0.number("progressPercentage")>=100}){unlock.insert("perfect_day")}
        if streak>=5{unlock.insert("streak_5")};if streak>=7{unlock.insert("streak_7")}
        for i in records.indices where unlock.contains(records[i].id) && !records[i].flag("isUnlocked"){
            records[i].fields["isUnlocked"] = .number(1);records[i].fields["unlockedAt"] = .string(DomainEngine.iso(now))
        }
        DomainEngine.set(records,table:"achievements",in:&document);return document
    }
}
