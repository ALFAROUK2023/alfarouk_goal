import Foundation

@MainActor extension GoalStore {
    var learningWorkspace:LearningWorkspace{(try? HubPreferences.decode(LearningWorkspace.self,key:"learningWorkspaceV1",document:document,fallback:{LearningWorkspace()})) ?? LearningWorkspace()}
    var lifeHub:LifeHubState{(try? HubPreferences.decode(LifeHubState.self,key:"lifeHubV1",document:document,fallback:{LifeHubState()})) ?? LifeHubState()}
    func updateLearningWorkspace(_ mutate:(inout LearningWorkspace)throws->Void){perform{var state=try HubPreferences.decode(LearningWorkspace.self,key:"learningWorkspaceV1",document:document,fallback:{LearningWorkspace()});try mutate(&state);var next=document;try HubPreferences.write(state,key:"learningWorkspaceV1",document:&next);try commit(next)}}
    func updateLifeHub(_ mutate:(inout LifeHubState)throws->Void){perform{var state=try HubPreferences.decode(LifeHubState.self,key:"lifeHubV1",document:document,fallback:{LifeHubState()});try mutate(&state);var next=document;try HubPreferences.write(state,key:"lifeHubV1",document:&next);try commit(next)}}
    var learningUnits:[LearningUnit]{LearningCatalog.units(learning)}
    func saveLearningNotes(_ id:String,notes:String,takeaway:String,nextAction:String){perform{
        let root=try readLearningRoot()
        guard let unit=LearningCatalog.units(root).first(where:{$0.id==id}),let path=unit.location.resolve(in:root) else{throw PortError.invalid("الدرس غير موجود")}
        var next=document
        var workspace=try HubPreferences.decode(LearningWorkspace.self,key:"learningWorkspaceV1",document:next,fallback:{LearningWorkspace()})
        var progress=workspace.units[id] ?? LearningPracticeState();progress.takeaway=takeaway;progress.nextAction=nextAction;workspace.units[id]=progress
        try HubPreferences.write(root.replacing(path+[.field("notes")],with:.string(notes)),key:"independentLearning",document:&next)
        try HubPreferences.write(workspace,key:"learningWorkspaceV1",document:&next);try commit(next)
    }}
    func setLearningRead(_ id:String,read:Bool){perform{
        let root=try readLearningRoot()
        guard let unit=LearningCatalog.units(root).first(where:{$0.id==id}),let path=unit.location.resolve(in:root) else{throw PortError.invalid("الدرس لم يعد موجودًا")}
        guard !read || unit.blockers.isEmpty else{throw PortError.invalid("أكمل المتطلبات أولًا: "+unit.blockers.joined(separator:"، "))}
        let nextLearning=root.replacing(path+[.field("completedAt")],with:read ? (unit.read ? unit.value.at([.field("completedAt")]):.string(DomainEngine.iso(Date()))):.null)
        var next=document;try HubPreferences.write(nextLearning,key:"independentLearning",document:&next);try commit(next)
    }}
    func hubActivities(on date:Date=Date())->[HubActivity] {
        let day=Dates.day(date),now=Date()
        var activities=[HubActivity]()
        for r in rows("tasks") where (r.dateKey==day || (!r.complete && r.dateKey<day)) && !r.text("sourceType").hasPrefix("club") && !["cancelled","skipped"].contains(r.text("status")) {
            let lecture=r.text("sourceType")=="university_lecture"
            let overdue=r.dateKey<day
            activities.append(.init(id:"task:"+r.id,title:r.title,kind:.task,reference:r.id,due:r.text("startTime").isEmpty ? nil:r.start,minutes:max(5,r.number("durationMinutes")),done:r.complete,fixed:!r.text("startTime").isEmpty && !overdue,priority:overdue ? 90:(lecture ? 100:(r.text("priority")=="high" ? 85:60)),reason:overdue ? "متأخرة عن موعدها الأصلي":(lecture ? "موعد محاضرة ثابت":"مهمة مجدولة في يومك")))
        }
        for lecture in DomainEngine.occurrences(on:date,document:document) {
            guard lecture.start>now else{continue}
            let key=Self.lectureKey(lecture),prep=academic.lectures[key] ?? LecturePreparation()
            activities.append(.init(id:"preparation:"+key,title:"تحضير: "+lecture.title,kind:.preparation,reference:key,due:lecture.start,minutes:20,done:prep.preparationFraction>=1,fixed:false,priority:95,reason:"موعد المحاضرة والتحضير غير مكتمل"))
        }
        for (key,prep) in academic.lectures {
            if let due=prep.nextReview,Dates.day(due)<=day,!prep.reviewed {activities.append(.init(id:"lecture-review:"+key,title:"مراجعة محاضرة",kind:.lectureReview,reference:key,due:due,minutes:20,done:false,priority:80,reason:"موعد مراجعة حددته في الجامعة"))}
        }
        for block in academic.studyBlocks where Dates.day(block.day)==day || (!block.done && Dates.day(block.day)<day) {
            activities.append(.init(id:"academic-study:"+block.id,title:block.title,kind:.academicStudy,reference:block.id,due:block.day,minutes:block.minutes,done:block.done,priority:85,reason:"جلسة من خطة مذاكرة الاختبار"))
        }
        for (id,practice) in quranWorkspace.verses where (practice.due ?? .distantFuture)<=date {
            activities.append(.init(id:"quran-review:"+id,title:"تثبيت آية "+id,kind:.quranReview,reference:id,due:practice.due,minutes:5,done:false,priority:80,reason:"مراجعة بحسب تقييم التسميع"))
        }
        var offered=Set<String>()
        for unit in learningUnits where unit.blockers.isEmpty {
            let state=learningWorkspace.units[unit.id] ?? LearningPracticeState()
            let due=state.reviewAt
            let scheduled=lifeHub.slots.contains{$0.day==day && $0.activityID==unit.id}
            let review=due != nil && Dates.day(due!)<=day
            let goal=learningWorkspace.goals.first{!Set($0.journeyIDs).isDisjoint(with:unit.journeyIDs)}
            if scheduled || review || (!unit.read && offered.insert(unit.journeyID).inserted) {
                activities.append(.init(id:unit.id,title:unit.title,kind:.learning,reference:unit.id,due:due ?? goal?.targetDate,minutes:state.minutes,done:review ? false:unit.read,priority:review ? 80:(goal == nil ? 40:55),reason:review ? "مراجعة تعليمية مستحقة":(goal.map{"خطوة نحو هدفك: "+$0.title} ?? "الخطوة التالية في "+unit.journeyTitle)))
            }
        }
        for card in learningWorkspace.cards where Dates.day(card.due)<=day {
            activities.append(.init(id:"card:"+card.id,title:card.question,kind:.card,reference:card.id,due:card.due,minutes:5,done:false,priority:75,reason:"سؤال مراجعة مستحق"))
        }
        var seen=Set<String>()
        return activities.filter{seen.insert($0.id).inserted}.sorted{a,b in
            if a.fixed != b.fixed{return a.fixed}
            if a.priority != b.priority{return a.priority>b.priority}
            return (a.due ?? now.addingTimeInterval(31536000))<(b.due ?? now.addingTimeInterval(31536000))
        }
    }
    func hubActivity(_ id:String)->HubActivity? {
        if let current=hubActivities().first(where:{$0.id==id}){return current}
        if let unit=learningUnits.first(where:{$0.id==id}){let s=learningWorkspace.units[id] ?? LearningPracticeState();return .init(id:id,title:unit.title,kind:.learning,reference:id,due:s.reviewAt,minutes:s.minutes,done:unit.read,priority:40,reason:unit.journeyTitle)}
        if id.hasPrefix("task:"),let r=rows("tasks").first(where:{$0.id==String(id.dropFirst(5))}){return .init(id:id,title:r.title,kind:.task,reference:r.id,due:r.start,minutes:max(5,r.number("durationMinutes")),done:r.complete,fixed:!r.text("startTime").isEmpty,priority:60,reason:"مهمة محفوظة")}
        if id.hasPrefix("academic-study:"),let b=academic.studyBlocks.first(where:{$0.id==String(id.dropFirst(15))}){return .init(id:id,title:b.title,kind:.academicStudy,reference:b.id,due:b.day,minutes:b.minutes,done:b.done,priority:80,reason:"خطة المذاكرة")}
        if id.hasPrefix("preparation:"),let lecture=resolveLecture(String(id.dropFirst(12))){return .init(id:id,title:"تحضير: "+lecture.title,kind:.preparation,reference:Self.lectureKey(lecture),due:lecture.start,minutes:20,done:(academic.lectures[Self.lectureKey(lecture)] ?? LecturePreparation()).preparationFraction>=1,priority:90,reason:"تحضير محفوظ")}
        if id.hasPrefix("card:"),let card=learningWorkspace.cards.first(where:{$0.id==String(id.dropFirst(5))}){return .init(id:id,title:card.question,kind:.card,reference:card.id,due:card.due,minutes:5,done:false,priority:75,reason:"بطاقة محفوظة")}
        if id.hasPrefix("lecture-review:"),let lecture=resolveLecture(String(id.dropFirst(15))){let key=Self.lectureKey(lecture);return .init(id:id,title:"مراجعة: "+lecture.title,kind:.lectureReview,reference:key,due:academic.lectures[key]?.nextReview,minutes:20,done:academic.lectures[key]?.reviewed ?? false,priority:75,reason:"مراجعة محاضرة")}
        if id.hasPrefix("quran-review:"),quranWorkspace.verses[String(id.dropFirst(13))] != nil {
            let key=String(id.dropFirst(13)),practice=quranWorkspace.verses[key]
            return .init(id:id,title:"تثبيت آية "+key,kind:.quranReview,reference:key,due:practice?.due,minutes:5,done:practice?.lastTest != nil && (practice?.due ?? .distantPast)>Date(),priority:80,reason:"تسميع ومراجعة")
        }
        return nil
    }
    func resolveLecture(_ key:String)->Record? {
        if let record=rows("lectures").first(where:{Self.lectureKey($0)==key}){return record}
        guard let date=key.split(separator:":").last else{return nil}
        return DomainEngine.occurrences(on:Dates.parse(String(date)),document:document).first{Self.lectureKey($0)==key}
    }
    func startHubSession(_ activity:HubActivity){updateLifeHub{state in
        guard state.active==nil else{throw PortError.invalid("لديك جلسة محفوظة؛ استأنفها أو أنهها أولًا")}
        state.active = .init(activityID:activity.id,title:activity.title,minutes:max(5,activity.minutes),runningSince:Date())
    }}
    func pauseHubSession(){updateLifeHub{state in guard var session=state.active else{return};session.accumulatedSeconds=session.seconds();session.runningSince=nil;state.active=session}}
    func resumeHubSession(){updateLifeHub{state in guard state.active?.runningSince==nil else{return};state.active?.runningSince=Date()}}
    func saveHubSessionDraft(notes:String,nextStep:String){updateLifeHub{state in
        guard state.active != nil else{return}
        state.active?.notes=notes;state.active?.nextStep=nextStep
    }}
    func finishHubSession(notes:String,nextStep:String,complete:Bool){perform{
        var next=document
        var hub=try HubPreferences.decode(LifeHubState.self,key:"lifeHubV1",document:next,fallback:{LifeHubState()})
        guard var session=hub.active else{throw PortError.invalid("لا توجد جلسة جارية")}
        if complete {
            guard let activity=hubActivity(session.activityID) else{throw PortError.invalid("مصدر النشاط لم يعد موجودًا؛ احفظ الجلسة دون تغيير الإنجاز")}
            switch activity.kind {
            case .task:
                guard let task=rows("tasks").first(where:{$0.id==activity.reference}) else{throw PortError.invalid("المهمة غير موجودة")}
                if !task.complete{next=try DomainEngine.complete(next,record:task,table:"tasks",done:true)}
            case .academicStudy:
                var academic=try readAcademic()
                guard let i=academic.studyBlocks.firstIndex(where:{$0.id==activity.reference}) else{throw PortError.invalid("جلسة المذاكرة لم تعد موجودة")}
                academic.studyBlocks[i].done=true
                try HubPreferences.write(academic,key:"academicSystemV1",document:&next)
            case .learning:
                let root=try readLearningRoot()
                guard let unit=LearningCatalog.units(root).first(where:{$0.id==activity.reference}),unit.blockers.isEmpty,let path=unit.location.resolve(in:root) else{throw PortError.invalid("الدرس محذوف أو متطلباته غير مكتملة")}
                let updated=root.replacing(path+[.field("completedAt")],with:unit.read ? unit.value.at([.field("completedAt")]):.string(DomainEngine.iso(Date())))
                try HubPreferences.write(updated,key:"independentLearning",document:&next)
                var workspace=try HubPreferences.decode(LearningWorkspace.self,key:"learningWorkspaceV1",document:next,fallback:{LearningWorkspace()})
                if let due=workspace.units[unit.id]?.reviewAt,due<=Date(){workspace.units[unit.id]?.reviewAt=nil}
                try HubPreferences.write(workspace,key:"learningWorkspaceV1",document:&next)
            case .lectureReview:
                var academic=try readAcademic()
                guard academic.lectures[activity.reference] != nil else{throw PortError.invalid("سجل مراجعة المحاضرة لم يعد موجودًا")}
                academic.lectures[activity.reference]?.reviewed=true;academic.lectures[activity.reference]?.nextReview=nil
                try HubPreferences.write(academic,key:"academicSystemV1",document:&next)
            case .preparation,.card,.quranReview:throw PortError.invalid("حدّث قائمة التحضير أو قيّم السؤال من مصدره؛ المؤقت وحده لا يثبت إكمالهما")
            }
        }
        session.accumulatedSeconds=session.seconds();session.runningSince=nil;session.finishedAt=Date();session.notes=notes;session.nextStep=nextStep
        if session.activityID.hasPrefix("learning:") && (!notes.isEmpty || !nextStep.isEmpty) {
            var workspace=try HubPreferences.decode(LearningWorkspace.self,key:"learningWorkspaceV1",document:next,fallback:{LearningWorkspace()})
            var progress=workspace.units[session.activityID] ?? LearningPracticeState()
            if !notes.isEmpty{progress.takeaway=[progress.takeaway,notes].filter{!$0.isEmpty}.joined(separator:"\n\n")}
            if !nextStep.isEmpty{progress.nextAction=nextStep}
            workspace.units[session.activityID]=progress;try HubPreferences.write(workspace,key:"learningWorkspaceV1",document:&next)
        }
        if !hub.sessions.contains(where:{$0.id==session.id}){hub.sessions.append(session)}
        hub.active=nil;try HubPreferences.write(hub,key:"lifeHubV1",document:&next);try commit(next)
    }}
}
