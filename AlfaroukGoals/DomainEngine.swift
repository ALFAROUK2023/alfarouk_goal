import Foundation

extension JSONValue {
    var decoded: JSONValue {
        if case .string(let text)=self,let data=text.data(using:.utf8),let value=try? JSONDecoder().decode(JSONValue.self,from:data) {return value}
        return self
    }
    static func encodedString(_ value:JSONValue)->JSONValue {
        guard let data=try? JSONEncoder().encode(value) else{return .string("[]")}
        return .string(String(decoding:data,as:UTF8.self))
    }
}
extension Record {
    var dateKey:String {
        let scheduled=text("scheduledDate")
        return scheduled.isEmpty ? String(text("deadline").prefix(10)):scheduled
    }
    var isLinked:Bool {let source=text("sourceType");return !source.isEmpty && source != "manual"}
    var start:Date {DomainEngine.combine(dateKey,time:text("startTime"))}
    var end:Date {
        if !text("endTime").isEmpty {
            let explicit=DomainEngine.combine(dateKey,time:text("endTime"))
            return explicit<start ? (DomainEngine.calendar.date(byAdding:.day,value:1,to:explicit) ?? explicit.addingTimeInterval(86400)):explicit
        }
        return start.addingTimeInterval(Double(max(0,number("durationMinutes")))*60)
    }
    var milestones:[Record] {(fields["milestones"]?.decoded.elements ?? []).compactMap {if case .object(let f)=$0{return Record(fields:f)};return nil}}
    var effectiveProgress:Double {
        if ["completed","submitted"].contains(text("status")) {return 100}
        if flag("isMilestoneProgressMode") {
            let total=milestones.reduce(0){$0+$1.number("weight")}
            return total<=0 ? 0:Double(milestones.filter{$0.flag("isCompleted")}.reduce(0){$0+$1.number("weight")})/Double(total)*100
        }
        return Double(max(number("manualProgressPercentage"),number("progressPercentage")))
    }
    func attendance(at now:Date)->String {
        if text("notes")=="__CANCELLED__" {return "cancelled"}
        if flag("isCompleted"){return "attended"}
        if now<start{return "upcoming"}
        if now>=end{return text("absenceExcuse").isEmpty ? "absent":"excused"}
        return "open"
    }
    func dynamicStatus(at now:Date)->String {
        let state=text("status")
        if ["completed","cancelled","skipped"].contains(state){return state}
        if text("startTime").isEmpty {return dateKey<Dates.day(now) ? "overdue":"scheduled"}
        if now<start {return Int(start.timeIntervalSince(now)/60)<=5 ? "dueNow":"scheduled"}
        return now<end ? "inProgress":"overdue"
    }
}

enum DomainEngine {
    static var calendar:Calendar {Calendar(identifier:.gregorian)}
    static func weekday(_ date:Date)->Int {(calendar.component(.weekday,from:date)+5)%7+1}
    static func combine(_ day:String,time:String)->Date {
        let parts=time.split(separator:":").compactMap{Int($0)}
        return calendar.date(bySettingHour:parts.first ?? 0,minute:parts.count>1 ? parts[1]:0,second:0,of:Dates.parse(day)) ?? Dates.parse(day)
    }
    static func iso(_ date:Date)->String {ISO8601DateFormatter().string(from:date)}
    static func instant(_ value:String)->Date? {
        if let date=ISO8601DateFormatter().date(from:value){return date}
        let f=ISO8601DateFormatter();f.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        if let date=f.date(from:value){return date}
        let local=DateFormatter();local.locale=Locale(identifier:"en_US_POSIX");local.calendar=calendar
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSS","yyyy-MM-dd'T'HH:mm:ss.SSS","yyyy-MM-dd'T'HH:mm:ss","yyyy-MM-dd"] {
            local.dateFormat=format;if let date=local.date(from:value){return date}
        }
        return nil
    }
    static func records(_ document:[String:JSONValue],_ table:String)->[Record] {
        (document[table]?.elements ?? []).compactMap {if case .object(let f)=$0{return StorageSchema.read(f,table:table)};return nil}
    }
    static func set(_ rows:[Record],table:String,in document:inout [String:JSONValue]) {document[table] = .array(rows.map{.object(StorageSchema.write($0,table:table))})}
    static func put(_ row:Record,table:String,in document:inout [String:JSONValue]) {
        var rows=records(document,table)
        if let i=rows.firstIndex(where:{$0.id==row.id}){rows[i]=row}else{rows.append(row)}
        set(rows,table:table,in:&document)
    }
    static func preference(_ document:[String:JSONValue],key:String)->String {
        records(document,"app_settings").first{$0.text("key")==key}?.text("value") ?? ""
    }
    static func dates(_ template:Record,through:Date)->[String] {
        var day=Dates.parse(template.dateKey);let last=calendar.startOfDay(for:through)
        let first=day;var result=[String]();var offset=0
        let days=template.fields["recurrenceDays"]?.decoded.elements.map(\.integer) ?? []
        while day<=last && offset<3660 {
            let mode=template.text("recurrenceType");let w=weekday(day)
            let included=mode=="daily" || (mode=="weekdays" && w != 5 && w != 6) || (mode=="weekly" && (days.isEmpty ? w==weekday(first):days.contains(w)))
            if included || offset==0{result.append(Dates.day(day))}
            if mode=="none" || mode.isEmpty{break}
            day=calendar.date(byAdding:.day,value:1,to:day) ?? day.addingTimeInterval(86400);offset+=1
        }
        return result
    }
    static func occurrences(on day:Date,document:[String:JSONValue])->[Record] {
        let key=Dates.day(day)
        let academic=try? JSONDecoder().decode(AcademicState.self,from:Data(preference(document,key:"academicSystemV1").utf8))
        let term=academic?.terms.first{$0.id==academic?.activeTermID && $0.closedAt==nil && key>=Dates.day($0.start) && key<=Dates.day($0.end)}
        let allowed=term.map{Set($0.courseIDs)}
        let stored=records(document,"lectures").filter{$0.dateKey==key && (allowed?.contains($0.text("courseId")) ?? true)}
        let bounded=["1","true"].contains(preference(document,key:"isSemesterBound"))
        let lower=preference(document,key:"semesterStartDate"),upper=preference(document,key:"semesterEndDate")
        if bounded && ((!lower.isEmpty && key<String(lower.prefix(10))) || (!upper.isEmpty && key>String(upper.prefix(10)))) {
            return stored.filter{$0.text("notes") != "__CANCELLED__"}
        }
        var result=[Record]()
        for schedule in records(document,"lecture_schedules") where schedule.number("dayOfWeek")==weekday(day) && key>=String(schedule.text("createdAt").prefix(10)) {
            if let allowed,!allowed.contains(schedule.text("courseId")){continue}
            if let match=stored.first(where:{$0.text("scheduleId")==schedule.id || ($0.text("scheduleId").isEmpty && $0.text("courseId")==schedule.text("courseId") && $0.text("startTime")==schedule.text("startTime"))}) {
                if match.text("notes") != "__CANCELLED__"{result.append(match)}
            }else{
                var row=schedule
                row.fields["id"] = .string("occ_\(schedule.id)_\(key)");row.fields["scheduleId"] = .string(schedule.id)
                row.fields["scheduledDate"] = .string(key);row.fields["isCompleted"] = .number(0)
                if let effective=instant(schedule.text("effectiveFrom")),row.start<effective{continue}
                result.append(row)
            }
        }
        for row in stored where row.text("notes") != "__CANCELLED__" && !result.contains(where:{$0.id==row.id}) {result.append(row)}
        return result.sorted{$0.text("startTime")<$1.text("startTime")}
    }
    static func conflicts(_ proposed:Record,with rows:[Record])->[Record] {
        guard !proposed.text("startTime").isEmpty else{return []}
        return rows.filter {r in
            r.id != proposed.id && !["cancelled","skipped"].contains(r.text("status")) && !r.text("startTime").isEmpty && proposed.start<r.end && r.start<proposed.end
        }
    }
    static func normalize(_ input:[String:JSONValue],on day:Date=Date(),projectionDate:Date?=nil)->[String:JSONValue] {
        var document=input
        var tasks=records(document,"tasks")
        // Repeated rows are independent occurrences. Stable series/date keys make replay idempotent.
        let horizon=calendar.date(byAdding:.day,value:30,to:day) ?? day
        let templates=tasks.filter{!$0.text("recurrenceType").isEmpty && $0.text("recurrenceType") != "none" && ($0.text("recurrenceSeriesId").isEmpty || $0.text("recurrenceSeriesId")==$0.id)}
        for template in templates {
            for date in dates(template,through:instant(template.text("iosRepeatThrough")) ?? horizon) where date != template.dateKey {
                let series=template.text("recurrenceSeriesId").isEmpty ? template.id:template.text("recurrenceSeriesId")
                if tasks.contains(where:{$0.text("recurrenceSeriesId")==series && $0.dateKey==date}){continue}
                var row=template;row.fields["id"] = .string("\(series):\(date)")
                row.fields["scheduledDate"] = .string(date);row.fields["recurrenceSeriesId"] = .string(series)
                row.fields["status"] = .string("scheduled");row.fields["completedAt"] = .null;row.fields["isCompleted"] = .number(0)
                let subtasks=row.fields["subtasks"]?.decoded.elements ?? []
                row.fields["subtasks"] = .encodedString(.array(subtasks.map {value in
                    guard case .object(var f)=value else{return value};f["isCompleted"] = .bool(false);return .object(f)
                }))
                tasks.append(row)
            }
        }
        set(tasks,table:"tasks",in:&document)
        // Preserve historical projection dates; materialize today's virtual lecture occurrences.
        let dates=Set(tasks.filter{$0.text("sourceType")=="university_lecture"}.map(\.dateKey)+[Dates.day(projectionDate ?? day)])
        let lectures=dates.sorted().flatMap{occurrences(on:Dates.parse($0),document:document)}
        for table in ["quran_records","assignments","projects","lectures"] {
            let sources=table=="lectures" ? lectures:records(document,table)
            for source in sources {
                let isQuran=table=="quran_records",isLecture=table=="lectures"
                let prefix=isQuran ? "quran":(isLecture ? "lecture":(table=="assignments" ? "assignment":"project"))
                let key=isLecture ? "\(source.text("scheduleId").isEmpty ? source.id:source.text("scheduleId"))_\(source.dateKey)":source.id
                let id="\(prefix)_\(key)"
                let previous=records(document,"tasks").first{$0.id==id}
                let status=isLecture ? source.attendance(at:day):(source.complete || source.effectiveProgress>=100 ? "completed":"scheduled")
                let completed=isLecture ? status=="attended":status=="completed"
                let category=isQuran ? (source.text("type")=="memorization" ? "القرآن (حفظ)":"القرآن (مراجعة)"):"الجامعة"
                let label=isQuran ? (source.text("type")=="memorization" ? "ورد حفظ: ":"ورد مراجعة: "):(isLecture ? "محاضرة: ":(table=="assignments" ? "واجب: ":"مشروع: "))
                var fields=previous?.fields ?? [:]
                fields["id"] = .string(id);fields["title"] = .string(label+source.title);fields["category"] = .string(category)
                fields["scheduledDate"] = .string(source.dateKey);fields["occurrenceDate"] = .string(source.dateKey)
                let weightKey=table=="projects" ? "weightMajorProject":(table=="assignments" ? "weightAssignment":"weightLecture")
                fields["weight"] = .number(isQuran ? 2:Double(Int(preference(document,key:weightKey)) ?? (table=="projects" ? 3:2)))
                let pointsKey=isLecture ? "pointsLecture":(table=="assignments" ? "pointsAssignment":"pointsMajorProject")
                fields["points"] = .number(isQuran ? 25:Double(Int(preference(document,key:pointsKey)) ?? (isLecture ? 20:(table=="assignments" ? 35:50))))
                fields["reminderLeadMinutes"] = source.fields["reminderLeadMinutes"] ?? .null
                fields["status"] = .string(completed ? "completed":(["absent","excused"].contains(status) ? "skipped":"scheduled"))
                fields["completedAt"] = completed ? (source.fields["completedAt"] ?? .string(iso(day))):.null
                fields["sourceId"] = .string(isLecture && !source.text("scheduleId").isEmpty ? source.text("scheduleId"):source.id)
                fields["sourceType"] = .string(isQuran ? "quran_\(source.text("type"))":("university_"+prefix))
                fields["linkedCourseId"] = source.fields["courseId"] ?? .null
                fields["createdAt"] = previous?.fields["createdAt"] ?? source.fields["createdAt"] ?? .string(iso(day))
                fields["updatedAt"] = .string(iso(day))
                if isLecture {
                    fields["linkedLectureId"] = .string(source.id);fields["startTime"] = source.fields["startTime"]
                    fields["durationMinutes"] = source.fields["durationMinutes"]
                }
                put(Record(fields:fields),table:"tasks",in:&document)
            }
        }
        let actualLectureIDs=Set(lectures.map{"lecture_\($0.text("scheduleId").isEmpty ? $0.id:$0.text("scheduleId"))_\($0.dateKey)"})
        let cleaned=records(document,"tasks").filter { task in
            task.text("sourceType") != "university_lecture" || task.complete || actualLectureIDs.contains(task.id)
        }
        set(cleaned,table:"tasks",in:&document)
        let allTasks=records(document,"tasks").filter{!$0.text("sourceType").hasPrefix("club")}
        for key in Set(allTasks.map(\.dateKey)) where !key.isEmpty && key<=Dates.day(day) {
            let score=ProgressScore(allTasks.filter{$0.dateKey==key})
            let rows=records(document,"daily_snapshots").filter{$0.text("dateStr") != key}
            var snapshot:[String:JSONValue]=["dateStr":.string(key),"plannedTasksCount":.number(Double(score.planned)),"completedTasksCount":.number(Double(score.completed)),"progressPercentage":.number(score.percentage),"updatedAt":.string(iso(day))]
            let active=allTasks.filter{$0.dateKey==key && $0.text("status") != "cancelled"}
            snapshot["totalPlannedWeight"] = .number(Double(active.reduce(0){$0+max(1,$1.number("weight"))}))
            snapshot["completedWeight"] = .number(Double(active.filter(\.complete).reduce(0){$0+max(1,$1.number("weight"))}))
            snapshot["totalPointsEarned"] = .number(Double(score.completed*20))
            set(rows+[Record(fields:snapshot)],table:"daily_snapshots",in:&document)
        }
        return AchievementCatalog.apply(document,now:day)
    }
    static func complete(_ input:[String:JSONValue],record:Record,table:String,done:Bool,now:Date=Date())throws->[String:JSONValue] {
        var document=input;var r=record;var actualTable=table
        if table=="tasks",r.isLinked {
            let type=r.text("sourceType")
            actualTable=type.hasPrefix("quran_") ? "quran_records":(type=="university_assignment" ? "assignments":(type=="university_project" ? "projects":"lectures"))
            if type=="university_lecture" {
                guard done,let lecture=occurrences(on:Dates.parse(r.dateKey),document:document).first(where:{"lecture_\($0.text("scheduleId").isEmpty ? $0.id:$0.text("scheduleId"))_\($0.dateKey)"==r.id}) else{throw PortError.invalid("تعذر العثور على المحاضرة")}
                r=lecture
            }else{
                guard let source=records(document,actualTable).first(where:{$0.id==r.text("sourceId")}) else{throw PortError.invalid("مصدر المهمة غير موجود")};r=source
            }
        }
        if actualTable=="lectures" {
            guard done,r.attendance(at:now)=="open" else{throw PortError.invalid("تسجيل الحضور متاح أثناء وقت المحاضرة فقط")}
            if r.id.hasPrefix("occ_"){set(records(document,"lectures").filter{$0.id != r.id},table:"lectures",in:&document);r.fields["id"] = .string("attendance_\(r.text("scheduleId"))_\(r.dateKey)")}
        }
        r.fields["status"] = .string(done ? "completed":(["assignments","projects"].contains(actualTable) ? "notStarted":"scheduled"))
        r.fields["isCompleted"] = .number(done ? 1:0);r.fields["completedAt"] = done ? .string(iso(now)):.null
        if actualTable=="assignments"{r.fields["progressPercentage"] = .number(done ? 100:0)}
        if actualTable=="projects"{
            if !done && r.flag("isMilestoneProgressMode") && !r.milestones.isEmpty && r.milestones.allSatisfy({$0.flag("isCompleted")}){throw PortError.invalid("عدّل المراحل المكتملة أولًا")}
            r.fields["manualProgressPercentage"] = .number(done ? 100:0)
        }
        put(r,table:actualTable,in:&document)
        let rewardKey="ios_reward_\(actualTable)_\(r.id)"
        let rewardType=actualTable=="tasks" ? "task":(actualTable=="lectures" ? "lecture":(actualTable=="assignments" ? "assignment":"project"))
        var ledger=records(document,"reward_ledger")
        let existingActive=ledger.contains{$0.text("sourceId")==r.id && $0.text("sourceType")==rewardType && !$0.flag("isReversed")}
        if !done {
            for i in ledger.indices where ledger[i].text("sourceId")==r.id && ledger[i].text("sourceType")==rewardType {
                ledger[i].fields["isReversed"] = .number(1);ledger[i].fields["reversedAt"] = .string(iso(now))
            }
        }
        ledger.removeAll{$0.id==rewardKey && !existingActive}
        if done && !existingActive {
            ledger.append(Record(fields:["id":.string(rewardKey),"sourceId":.string(r.id),"sourceType":.string(actualTable=="tasks" ? "task":(actualTable=="lectures" ? "lecture":(actualTable=="assignments" ? "assignment":"project"))),"pointsAwarded":.number(Double(max(0,actualTable=="lectures" ? (Int(preference(document,key:"pointsLecture")) ?? 20):r.number("points")))),"createdAt":.string(iso(now)),"isReversed":.number(0)]))
            put(Record(fields:["id":.string(UUID().uuidString),"entityId":.string(r.id),"entityType":.string(actualTable),"action":.string("completed"),"title":.string(r.title),"details":.string("إتمام نشاط"),"points":.number(Double(r.number("points"))),"timestamp":.string(iso(now))]),table:"activity_logs",in:&document)
        }
        set(ledger,table:"reward_ledger",in:&document)
        if actualTable=="quran_records" {
            var state=try HubPreferences.decode(QuranWorkspace.self,key:"quranWorkspaceV1",document:document,fallback:{QuranWorkspace()})
            if let i=state.plans.firstIndex(where:{r.id.hasPrefix("plan_"+$0.id+"_")}) {
                QuranPracticeEngine.reconcile(&state.plans[i],records:records(document,"quran_records"),verses:try QuranResources.verses())
                try HubPreferences.write(state,key:"quranWorkspaceV1",document:&document)
            }
        }
        return normalize(document,on:now)
    }
}
