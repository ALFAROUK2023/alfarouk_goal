import Foundation

enum RecurrenceEngine {
    static func save(_ template:Record,in input:[String:JSONValue],through:Date)->[String:JSONValue] {
        var document=input
        let series=template.text("recurrenceSeriesId").isEmpty ? template.id:template.text("recurrenceSeriesId")
        let dates=DomainEngine.dates(template,through:through)
        let existing=DomainEngine.records(document,"tasks")
        let members=existing.filter{$0.text("recurrenceSeriesId")==series || $0.id==series}
        var rows=existing.filter{r in
            !(members.contains(where:{$0.id==r.id}) && r.dateKey>=template.dateKey && r.text("status")=="scheduled" && !dates.contains(r.dateKey) && r.id != template.id)
        }
        for date in dates {
            let old=members.first{$0.dateKey==date}
            if let old,old.id != template.id,old.text("status") != "scheduled"{continue}
            var next=template
            next.fields["id"] = .string(old?.id ?? (date==template.dateKey ? template.id:"\(series):\(date)"))
            next.fields["scheduledDate"] = .string(date);next.fields["recurrenceSeriesId"] = .string(series)
            next.fields["status"] = old?.fields["status"] ?? .string("scheduled")
            next.fields["createdAt"] = old?.fields["createdAt"] ?? template.fields["createdAt"]
            next.fields["updatedAt"] = .string(DomainEngine.iso(Date()))
            if let old,old.id != template.id{next.fields["subtasks"] = old.fields["subtasks"]}
            else if date != template.dateKey {
                next.fields["subtasks"] = .encodedString(.array((template.fields["subtasks"]?.decoded.elements ?? []).map{$0.replacing([.field("isCompleted")],with:.bool(false))}))
                next.fields["completedAt"] = .null;next.fields["isCompleted"] = .number(0)
            }
            if let index=rows.firstIndex(where:{$0.id==next.id}){rows[index]=next}else{rows.append(next)}
        }
        DomainEngine.set(rows,table:"tasks",in:&document);return document
    }
}
