import Foundation
import SwiftUI

struct UnitProgress {
    var completed:Int;var total:Int
    var done:Bool{total>0 && completed==total}
    var fraction:Double{total==0 ? 0:Double(completed)/Double(total)}
    static func +(lhs:Self,rhs:Self)->Self{.init(completed:lhs.completed+rhs.completed,total:lhs.total+rhs.total)}
}
enum LearningEngine {
    static func progress(_ value:JSONValue,kind:String,root:JSONValue)->UnitProgress {
        if kind=="specializations"{return specialization(value,root:root)}
        if kind=="paths"{return path(value,root:root)}
        if kind=="subjects"{return subject(value,root:root)}
        if kind=="items" && value.at([.field("kind")]).string=="language" {
            let levels=value.at([.field("levels")]).elements
            return .init(completed:levels.filter{level in level.at([.field("previouslyKnown")]).flag || (!level.at([.field("lessons")]).elements.isEmpty && level.at([.field("lessons")]).elements.allSatisfy{!$0.at([.field("completedAt")]).string.isEmpty})}.count,total:levels.count)
        }
        let result=learningProgress(value)
        return .init(completed:result.done,total:result.total)
    }
    static func subject(_ value:JSONValue,root:JSONValue)->UnitProgress {
        let course=value.at([.field("courseId")]).string
        let lessons=course.isEmpty ? value.at([.field("lessons")]).elements:(root.at([.field("items")]).elements.first{$0.at([.field("id")]).string==course}?.at([.field("lessons")]).elements ?? [])
        let total=max(1,lessons.count)
        return .init(completed:value.at([.field("previouslyKnown")]).flag ? total:lessons.filter{!$0.at([.field("completedAt")]).string.isEmpty}.count,total:total)
    }
    static func path(_ value:JSONValue,root:JSONValue)->UnitProgress {
        let subjects=value.at([.field("subjects")]).elements
        let practices=value.at([.field("practices")]).elements
        let study=subjects.filter{!$0.at([.field("optional")]).flag}.reduce(UnitProgress(completed:0,total:0)){$0+subject($1,root:root)}
        let required=practices.filter{$0.at([.field("requiredForCompletion")]) != .bool(false)}
        let result=study+UnitProgress(completed:required.filter{!$0.at([.field("completedAt")]).string.isEmpty}.count,total:required.count)
        return result.total==0 ? .init(completed:subjects.isEmpty && practices.isEmpty ? 0:1,total:1):result
    }
    static func specialization(_ value:JSONValue,root:JSONValue)->UnitProgress {
        value.at([.field("paths")]).elements.reduce(UnitProgress(completed:0,total:0)){$0+path($1,root:root)}
    }
    static func blockers(item:JSONValue,siblings:[JSONValue],kind:String,root:JSONValue)->[String] {
        let ids=item.at([.field("prerequisiteIds")]).elements.map(\.string)
        return siblings.filter{ids.contains($0.at([.field("id")]).string) && !(kind=="paths" ? path($0,root:root):subject($0,root:root)).done}.map{$0.at([.field("title")]).string}
    }
    static func next(in specialization:JSONValue,root:JSONValue)->[LearningStep]? {
        let paths=specialization.at([.field("paths")]).elements
        for (pathIndex,item) in paths.enumerated() {
            if !blockers(item:item,siblings:paths,kind:"paths",root:root).isEmpty{continue}
            let subjects=item.at([.field("subjects")]).elements
            for (index,material) in subjects.enumerated() {
                if !material.at([.field("optional")]).flag && !subject(material,root:root).done && blockers(item:material,siblings:subjects,kind:"subjects",root:root).isEmpty {
                    return [.field("paths"),.index(pathIndex),.field("subjects"),.index(index)]
                }
            }
            for (index,practice) in item.at([.field("practices")]).elements.enumerated() {
                let required=practice.at([.field("requiredForCompletion")]) != .bool(false)
                let subjectID=practice.at([.field("subjectId")]).string
                let ready=subjectID.isEmpty || subjects.contains{$0.at([.field("id")]).string==subjectID && subject($0,root:root).done}
                if required && ready && practice.at([.field("completedAt")]).string.isEmpty {
                    return [.field("paths"),.index(pathIndex),.field("practices"),.index(index)]
                }
            }
        }
        return nil
    }
}
struct LearningOptions:View {
    @EnvironmentObject var store:GoalStore
    let path:[LearningStep];let kind:String
    var item:JSONValue{store.learning.at(path)}
    func text(_ key:String)->Binding<String>{Binding(get:{item.at([.field(key)]).string},set:{store.writeLearning(path+[.field(key)],value:.string($0))})}
    func flag(_ key:String,initial:Bool=false)->Binding<Bool>{Binding(get:{let value=item.at([.field(key)]);return value == .null ? initial:value.flag},set:{store.writeLearning(path+[.field(key)],value:.bool($0))})}
    func date(_ key:String)->Binding<Date>{Binding(get:{DomainEngine.instant(item.at([.field(key)]).string) ?? Date()},set:{store.writeLearning(path+[.field(key)],value:.string(DomainEngine.iso($0)))})}
    var siblings:[JSONValue]{store.learning.at(Array(path.dropLast())).elements}
    var body:some View {
        Section("خيارات التعلم") {
            TextField("المصدر",text:text("source"))
            TextField("الرابط",text:text("link")).keyboardType(.URL).textInputAutocapitalization(.never)
            if ["subjects","levels"].contains(kind){Toggle("معروف مسبقًا",isOn:flag("previouslyKnown"))}
            if kind=="subjects"{
                Toggle("مادة اختيارية",isOn:flag("optional"))
                Picker("ربط بكورس",selection:text("courseId")){
                    Text("دروس مستقلة").tag("")
                    ForEach(store.learning.at([.field("items")]).elements,id:\.self){course in Text(course.at([.field("title")]).string).tag(course.at([.field("id")]).string)}
                }
            }
            if kind=="practices" {Toggle("مطلوب لإكمال المسار",isOn:flag("requiredForCompletion",initial:true));Toggle("مشروع",isOn:flag("isProject",initial:true))}
            if kind=="assignments"{
                Picker("الكورس أو اللغة",selection:text("itemId")){
                    Text("اختر عنصرًا").tag("");ForEach(store.learning.at([.field("items")]).elements,id:\.self){Text($0.at([.field("title")]).string).tag($0.at([.field("id")]).string)}
                }
                DatePicker("الموعد النهائي",selection:date("deadline"))
            }
            if ["items","assignments","specializations"].contains(kind){DatePicker("التذكير",selection:date("reminderAt"))}
            if kind=="specializations" {
                if let next=LearningEngine.next(in:item,root:store.learning) {
                    NavigationLink("الخطوة التالية: "+item.at(next).at([.field("title")]).string) {
                        LearningDetail(path:path+next,kind:next.contains(.field("practices")) ? "practices":"subjects")
                    }
                }
                TextField("الهدف",text:text("goal"))
                DatePicker("البداية",selection:date("startDate"),displayedComponents:.date)
                DatePicker("التاريخ المستهدف",selection:date("targetDate"),displayedComponents:.date)
                NavigationLink("أوقات الدراسة الأسبوعية"){LearningSlotsView(path:path)}
            }
            if ["paths","subjects"].contains(kind){
                let blocked=LearningEngine.blockers(item:item,siblings:siblings,kind:kind,root:store.learning)
                if !blocked.isEmpty{Text("متطلبات لم تكتمل: "+blocked.joined(separator:"، ")).foregroundStyle(.secondary)}
                ForEach(siblings.filter{$0.at([.field("id")]) != item.at([.field("id")])},id:\.self){sibling in
                    let id=sibling.at([.field("id")]).string
                    Toggle("يتطلب: "+sibling.at([.field("title")]).string,isOn:Binding(get:{item.at([.field("prerequisiteIds")]).elements.contains(.string(id))},set:{included in
                        var ids=item.at([.field("prerequisiteIds")]).elements.filter{$0 != .string(id)}
                        if included{ids.append(.string(id))};store.writeLearning(path+[.field("prerequisiteIds")],value:.array(ids))
                    }))
                }
            }
        }
    }
}
struct LearningSlotsView:View {
    @EnvironmentObject var store:GoalStore
    let path:[LearningStep]
    @State private var weekday=6
    @State private var time=Date()
    var slots:[JSONValue]{store.learning.at(path+[.field("studySlots")]).elements}
    var body:some View{Form{
        ForEach(Array(slots.enumerated()),id:\.offset){_,slot in Text("\(weekdayName(slot.at([.field("weekday")]).integer)) · \(slot.at([.field("hour")]).integer):\(slot.at([.field("minute")]).integer)")}
        .onDelete{indices in store.writeLearning(path+[.field("studySlots")],value:.array(slots.enumerated().filter{!indices.contains($0.offset)}.map(\.element)))}
        Picker("اليوم",selection:$weekday){ForEach([6,7,1,2,3,4,5],id:\.self){Text(weekdayName($0)).tag($0)}}
        DatePicker("الوقت",selection:$time,displayedComponents:.hourAndMinute)
        Button("إضافة موعد"){
            let components=DomainEngine.calendar.dateComponents([.hour,.minute],from:time)
            let item:JSONValue = .object(["id":.string(UUID().uuidString),"weekday":.number(Double(weekday)),"hour":.number(Double(components.hour ?? 0)),"minute":.number(Double(components.minute ?? 0))])
            store.writeLearning(path+[.field("studySlots")],value:.array(slots+[item]))
        }
    }.navigationTitle("دراسة التخصص")}
}
