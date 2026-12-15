import Foundation

struct AcademicTerm:Codable,Identifiable {
    var id=UUID().uuidString
    var title:String
    var start:Date
    var end:Date
    var courseIDs:[String]=[]
    var closedAt:Date?
    var snapshot:[String:JSONValue]?
}
struct AcademicAssessment:Codable,Identifiable {
    var id=UUID().uuidString
    var title:String
    var weight:Double
    var maximum:Double
    var earned:Double?
}
struct AcademicCourse:Codable {
    var credits:Double=3
    var target:Double=85
    var absenceLimit:Double=25
    var assessments:[AcademicAssessment]=[]
    var finalGradePoint:Double?
    var gradeScale:Double=4
    func validate()throws {
        guard credits.isFinite,(0...30).contains(credits),absenceLimit.isFinite,(0...100).contains(absenceLimit),[4.0,5.0,100.0].contains(gradeScale) else{throw PortError.invalid("راجع الساعات وسقف الغياب وسلم المعدل")}
        if let point=finalGradePoint{guard point.isFinite,(0...gradeScale).contains(point) else{throw PortError.invalid("النقاط النهائية تتجاوز سلم المعدل المحدد")}}
        _ = try AcademicGradeSummary.calculate(assessments,target:target)
    }
}
struct LecturePreparation:Codable {
    var previewed=false
    var prerequisitesReviewed=false
    var questionsPrepared=false
    var materialsReady=false
    var understood=false
    var studied=false
    var reviewed=false
    var confidence=0
    var questions=""
    var summary=""
    var nextReview:Date?
    var preparationReminder:Date?
    var preparationFraction:Double {
        Double([previewed,prerequisitesReviewed,questionsPrepared,materialsReady].filter{$0}.count)/4
    }
}
struct AcademicTopic:Codable,Identifiable {
    var id=UUID().uuidString
    var courseID:String
    var title:String
    var lectureID:String=""
    var confidence=0
    var estimatedMinutes=30
    var reviewedAt:Date?
}
struct AcademicStudyBlock:Codable,Identifiable {
    var id=UUID().uuidString
    var courseID:String
    var examID:String=""
    var topicID:String
    var title:String
    var day:Date
    var minutes:Int
    var done=false
}
struct AcademicAttachment:Codable,Identifiable {
    var id=UUID().uuidString
    var ownerID:String
    var filename:String
    var data:Data
}
struct AcademicState:Codable {
    var version=1
    var activeTermID:String?
    var terms:[AcademicTerm]=[]
    var courses:[String:AcademicCourse]=[:]
    var lectures:[String:LecturePreparation]=[:]
    var topics:[AcademicTopic]=[]
    var studyBlocks:[AcademicStudyBlock]=[]
    var attachments:[AcademicAttachment]=[]
}
struct AcademicGradeSummary {
    var earned:Double
    var gradedWeight:Double
    var remainingWeight:Double
    var unallocatedWeight:Double
    var requiredOnRemaining:Double?
    static func calculate(_ entries:[AcademicAssessment],target:Double)throws->Self {
        guard target.isFinite,(0...100).contains(target) else{throw PortError.invalid("الهدف يجب أن يكون بين صفر و100")}
        var earned=0.0,graded=0.0,total=0.0
        for entry in entries {
            guard entry.weight.isFinite,entry.maximum.isFinite,entry.weight>0,entry.maximum>0 else{throw PortError.invalid("وزن التقييم وحده الأعلى يجب أن يكونا موجبين")}
            total+=entry.weight
            if let value=entry.earned {
                guard value.isFinite,value>=0,value<=entry.maximum else{throw PortError.invalid("الدرجة تتجاوز الحد الأعلى للتقييم")}
                earned+=value/entry.maximum*entry.weight;graded+=entry.weight
            }
        }
        guard total<=100.00001 else{throw PortError.invalid("مجموع أوزان التقييمات يتجاوز 100٪")}
        let remaining=max(0,100-graded)
        return .init(earned:earned,gradedWeight:graded,remainingWeight:remaining,unallocatedWeight:max(0,100-total),requiredOnRemaining:remaining>0 ? max(0,(target-earned)/remaining*100):nil)
    }
}
enum AcademicPlanner {
    static func distribute(topics:[AcademicTopic],from:Date,exam:Date,dailyMinutes:Int)throws->[AcademicStudyBlock] {
        guard dailyMinutes>=10,exam>from else{throw PortError.invalid("اختر اختبارًا مستقبليًا ووقتًا يوميًا لا يقل عن عشر دقائق")}
        let cal=DomainEngine.calendar
        var day=cal.startOfDay(for:from),available=dailyMinutes,result=[AcademicStudyBlock]()
        let deadline=cal.startOfDay(for:exam)
        for topic in topics.sorted(by:{$0.confidence==$1.confidence ? $0.title<$1.title:$0.confidence<$1.confidence}) {
            var remaining=max(10,topic.estimatedMinutes)
            while remaining>0 {
                guard day<deadline else{throw PortError.invalid("الوقت المتاح لا يكفي؛ زد المدة اليومية أو قلّل المواضيع قبل اعتماد الخطة")}
                let minutes=min(remaining,available)
                result.append(.init(courseID:topic.courseID,topicID:topic.id,title:topic.title,day:day,minutes:minutes))
                remaining-=minutes;available-=minutes
                if available==0 {day=cal.date(byAdding:.day,value:1,to:day)!;available=dailyMinutes}
            }
        }
        return result
    }
}
@MainActor extension GoalStore {
    func readAcademic()throws->AcademicState {
        let raw=DomainEngine.preference(document,key:"academicSystemV1")
        guard !raw.isEmpty else{return AcademicState()}
        let state=try JSONDecoder().decode(AcademicState.self,from:Data(raw.utf8))
        guard state.version==1 else{throw PortError.invalid("نسخة النظام الجامعي غير مدعومة")}
        return state
    }
    var academic:AcademicState {(try? readAcademic()) ?? AcademicState()}
    func updateAcademic(_ mutate:(inout AcademicState)throws->Void) {
        perform {
            var next=try readAcademic();try mutate(&next)
            let data=try JSONEncoder().encode(next)
            var document=self.document
            var preferences=rows("app_settings").map(\.fields)
            var updates=["academicSystemV1":String(decoding:data,as:UTF8.self)]
            if let term=next.terms.first(where:{$0.id==next.activeTermID && $0.closedAt==nil}) {
                updates["semesterStartDate"]=Dates.day(term.start);updates["semesterEndDate"]=Dates.day(term.end);updates["isSemesterBound"]="1"
            }
            for (key,value) in updates {
                if let i=preferences.firstIndex(where:{$0["key"]?.string==key}){preferences[i]["value"] = .string(value)}
                else{preferences.append(["key":.string(key),"value":.string(value)])}
            }
            document["app_settings"] = .array(preferences.map{.object($0)});try commit(document)
        }
    }
    func academicCourseKey(_ courseID:String,termID:String?=nil)->String {
        guard let term=termID ?? academic.activeTermID else{return courseID}
        return term+":"+courseID
    }
    func academicProfile(_ courseID:String,termID:String?=nil)->AcademicCourse {
        if let profile=academic.courses[academicCourseKey(courseID,termID:termID)] ?? academic.courses[courseID]{return profile}
        var profile=AcademicCourse()
        let study=preferenceJSON("studyPlanner")
        let legacy=study.at([.field("grades"),.field(courseID)]).elements
        if legacy.count>=6 {profile.credits=legacy[4].double;profile.target=legacy[3].double}
        profile.assessments=study.at([.field("evaluations"),.field(courseID)]).elements.compactMap {value in
            let row=value.elements;guard row.count>=4 else{return nil}
            return AcademicAssessment(title:row[0].string,weight:row[3].double,maximum:row[2].double,earned:row[1].double)
        }
        if profile.assessments.isEmpty,legacy.count>=2,legacy[1].double>0 {
            profile.assessments=[.init(title:"أعمال السنة المستوردة",weight:legacy[1].double,maximum:legacy[1].double,earned:legacy[0].double)]
        }
        return profile
    }
    nonisolated static func lectureKey(_ lecture:Record)->String {
        let source=lecture.text("scheduleId").isEmpty ? lecture.id:lecture.text("scheduleId")
        return source+":"+lecture.dateKey
    }
    func academicCourses()->[Record] {
        let all=rows("courses").filter{!$0.flag("isArchived")}
        guard let term=academic.terms.first(where:{$0.id==academic.activeTermID}) else{return all}
        return all.filter{term.courseIDs.contains($0.id)}
    }
    func academicDateBelongs(_ day:String)->Bool {
        guard let term=academic.terms.first(where:{$0.id==academic.activeTermID}) else{return true}
        return day>=Dates.day(term.start) && day<=Dates.day(term.end)
    }
    func archiveAcademicTerm(_ id:String) {
        updateAcademic {state in
            guard let index=state.terms.firstIndex(where:{$0.id==id}),state.terms[index].closedAt==nil else{throw PortError.invalid("الفصل غير موجود أو مؤرشف")}
            let term=state.terms[index],ids=Set(term.courseIDs)
            guard term.end>=term.start,(DomainEngine.calendar.dateComponents([.day],from:term.start,to:term.end).day ?? 0)<=740 else{throw PortError.invalid("فترة الفصل غير صالحة أو تتجاوز عامين")}
            var snapshot=[String:JSONValue]()
            for table in ["courses","lectures","lecture_schedules","assignments","projects"] {
                let selected=rows(table).filter{r in
                    ids.contains(table=="courses" ? r.id:r.text("courseId")) &&
                    (["courses","lecture_schedules"].contains(table) || (r.dateKey>=Dates.day(term.start) && r.dateKey<=Dates.day(term.end)))
                }
                snapshot[table] = .array(selected.map{.object($0.fields)})
            }
            let encoder=JSONEncoder()
            var day=DomainEngine.calendar.startOfDay(for:term.start),lectures=[Record]()
            let until=min(term.end,Date())
            while day<=until {
                lectures+=DomainEngine.occurrences(on:day,document:document).filter{ids.contains($0.text("courseId")) && $0.end<=Date()}
                day=DomainEngine.calendar.date(byAdding:.day,value:1,to:day)!
            }
            snapshot["lectures"] = .array(lectures.map{.object($0.fields)})
            let profiles=Dictionary(uniqueKeysWithValues:ids.map{($0,academicProfile($0,termID:term.id))})
            snapshot["grades"] = try JSONDecoder().decode(JSONValue.self,from:encoder.encode(profiles))
            snapshot["preparation"] = try JSONDecoder().decode(JSONValue.self,from:encoder.encode(state.lectures))
            snapshot["topics"] = try JSONDecoder().decode(JSONValue.self,from:encoder.encode(state.topics.filter{ids.contains($0.courseID)}))
            snapshot["studyBlocks"] = try JSONDecoder().decode(JSONValue.self,from:encoder.encode(state.studyBlocks.filter{ids.contains($0.courseID) && $0.day>=term.start && $0.day<=term.end}))
            snapshot["capturedAt"] = .string(DomainEngine.iso(Date()))
            state.terms[index].snapshot=snapshot;state.terms[index].closedAt=Date()
            if state.activeTermID==id{state.activeTermID=nil}
        }
    }
}
