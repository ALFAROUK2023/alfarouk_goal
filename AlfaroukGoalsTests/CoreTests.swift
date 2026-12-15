import XCTest
@testable import AlfaroukGoals

final class CoreTests:XCTestCase {
    func testNextLearningStepSkipsBlockedPath() {
        let subject:JSONValue = .object(["title":.string("Required"),"lessons":.array([])])
        let blocked:JSONValue = .object(["id":.string("first"),"prerequisiteIds":.array([.string("second")]),"subjects":.array([subject])])
        let ready:JSONValue = .object(["id":.string("second"),"subjects":.array([subject])])
        let specialization:JSONValue = .object(["paths":.array([blocked,ready])])
        XCTAssertEqual(LearningEngine.next(in:specialization,root:.null),[.field("paths"),.index(1),.field("subjects"),.index(0)])
    }
    func testWeightedProgressExcludesCancelledIncludesSkipped() {
        func row(_ status:String,_ weight:Double)->Record {Record(fields:["status":.string(status),"weight":.number(weight)])}
        let score=ProgressScore([row("completed",3),row("skipped",1),row("cancelled",100)])
        XCTAssertEqual(score.percentage,75);XCTAssertEqual(score.planned,2)
    }
    func testEmptyScore() {XCTAssertEqual(ProgressScore([]).percentage,0)}
    func testRawUnknownFieldsRoundTrip() throws {
        let value:JSONValue = .object(["legacy":.array([.null,.bool(true),.number(3),.string("عربي")])])
        XCTAssertEqual(try JSONDecoder().decode(JSONValue.self,from:JSONEncoder().encode(value)),value)
    }
    @MainActor func testPersistenceAndImportRollback() throws {
        let dir=URL.temporaryDirectory.appending(path:UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:dir)}
        let file=dir.appending(path:"state.json");let store=GoalStore(file:file)
        let record=Record(fields:["id":.string("one"),"title":.string("اختبار"),"weight":.number(2)])
        try store.upsert(record,table:"tasks");try store.toggle(record,table:"tasks")
        XCTAssertTrue(GoalStore(file:file).rows("tasks")[0].complete)
        XCTAssertThrowsError(try store.importBackup(Data("{}".utf8)))
        XCTAssertEqual(store.rows("tasks").count,1)
        try store.importBackup(JSONEncoder().encode(GoalStore.empty()))
        XCTAssertTrue(store.rows("tasks").isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath:dir.appending(path:"before-import.json").path))
    }
    func testEncryptedBackupRoundTripAndWrongPassword() throws {
        let data=Data("Arabic data".utf8)
        let encrypted=try BackupCrypto.encrypt(data,password:"test-password")
        XCTAssertEqual(try BackupCrypto.decrypt(encrypted,password:"test-password"),data)
        XCTAssertThrowsError(try BackupCrypto.decrypt(encrypted,password:"wrong"))
    }

    func task(_ id:String="t",day:String="2026-12-14",mode:String="none",weight:Double=2)->Record {
        Record(fields:["id":.string(id),"title":.string("Task"),"scheduledDate":.string(day),"recurrenceType":.string(mode),"status":.string("scheduled"),"weight":.number(weight),"points":.number(20)])
    }
    func testRecurrenceIncludesFridayAnchorThenSundayToThursday() {
        let row=task(day:"2026-12-11",mode:"weekdays")
        XCTAssertEqual(DomainEngine.dates(row,through:Dates.parse("2026-12-18")),["2026-12-11","2026-12-13","2026-12-14","2026-12-15","2026-12-16","2026-12-17"])
    }
    func testWeeklyRecurrenceAndReplayAreIdempotent() {
        let row=task(mode:"weekly")
        XCTAssertEqual(DomainEngine.dates(row,through:Dates.parse("2026-12-28")),["2026-12-14","2026-12-21","2026-12-28"])
        var d:[String:JSONValue]=["tasks":.array([.object(row.fields)])]
        d=DomainEngine.normalize(d,on:Dates.parse("2026-12-14"))
        let once=DomainEngine.records(d,"tasks").map(\.id)
        XCTAssertEqual(once,DomainEngine.records(DomainEngine.normalize(d,on:Dates.parse("2026-12-14")),"tasks").map(\.id))
    }
    func testCancelledDenominatorAndInvalidWeightFallback() {
        var row=task(weight:0);row.fields["status"] = .string("completed")
        XCTAssertEqual(ProgressScore([row,task("b",weight:3)]).percentage,25)
    }
    func testMidnightConflictAndTouchingIntervals() {
        var a=task("a",day:"2026-12-14");a.fields["startTime"] = .string("23:30");a.fields["durationMinutes"] = .number(90)
        var b=task("b",day:"2026-12-15");b.fields["startTime"] = .string("00:15");b.fields["durationMinutes"] = .number(30)
        XCTAssertEqual(DomainEngine.conflicts(b,with:[a]).count,1)
        b.fields["startTime"] = .string("01:00");XCTAssertTrue(DomainEngine.conflicts(b,with:[a]).isEmpty)
    }
    func testLectureAttendanceWindow() {
        var lecture=task();lecture.fields["startTime"] = .string("09:00");lecture.fields["durationMinutes"] = .number(60)
        XCTAssertEqual(lecture.attendance(at:DomainEngine.combine("2026-12-14",time:"08:59")),"upcoming")
        XCTAssertEqual(lecture.attendance(at:DomainEngine.combine("2026-12-14",time:"09:00")),"open")
        XCTAssertEqual(lecture.attendance(at:DomainEngine.combine("2026-12-14",time:"10:00")),"absent")
        lecture.fields["absenceExcuse"] = .string("Excuse")
        XCTAssertEqual(lecture.attendance(at:DomainEngine.combine("2026-12-14",time:"10:00")),"excused")
    }
    func testLinkedCompletionUpdatesSourceAndAvoidsDuplicateRewards() throws {
        var assignment=task("a");assignment.fields["deadline"] = .string("2026-12-14T12:00:00Z")
        var d:[String:JSONValue]=["assignments":.array([.object(assignment.fields)]),"tasks":.array([])]
        let now=Dates.parse("2026-12-14")
        d=DomainEngine.normalize(d,on:now)
        let projection=try XCTUnwrap(DomainEngine.records(d,"tasks").first)
        d=try DomainEngine.complete(d,record:projection,table:"tasks",done:true,now:now)
        XCTAssertTrue(DomainEngine.records(d,"assignments")[0].complete)
        d=try DomainEngine.complete(d,record:projection,table:"tasks",done:true,now:now)
        XCTAssertEqual(DomainEngine.records(d,"reward_ledger").filter{!$0.flag("isReversed")}.count,1)
    }
    func testBackupMergeUsesTablePrimaryKeys() {
        let a:JSONValue = .object(["key":.string("themeMode"),"value":.string("dark")])
        let b:JSONValue = .object(["key":.string("themeMode"),"value":.string("light")])
        let merged=BackupTransfer.merge(current:["app_settings":.array([a])],incoming:["app_settings":.array([b])])
        XCTAssertEqual(merged["app_settings"]?.elements.count,1)
        XCTAssertEqual(merged["app_settings"]?.elements.first?.at([.field("value")]).string,"light")
    }
    func testQuranAgingAndOverlappingCoverage() {
        let r=Record(fields:["id":.string("q"),"type":.string("memorization"),"scheduledDate":.string("2026-11-01"),"isCompleted":.number(1),"result":.string("متقن"),"fromPage":.number(1),"toPage":.number(1)])
        let part=QuranPart(from:1,to:7,record:r,surah:1)
        XCTAssertEqual(part.rating(at:Dates.parse("2026-11-15")),"متقن")
        XCTAssertEqual(part.rating(at:Dates.parse("2026-11-16")),"يحتاج مراجعة")
        XCTAssertEqual(part.rating(at:Dates.parse("2026-11-26")),"منسي")
        let summary=QuranSummary(records:[r,r],verses:[QuranVerse(surah:1,ayah:1,page:1,text:"test")],now:Dates.parse("2026-11-02"))
        XCTAssertEqual(summary.memorizedPages.count,1)
        XCTAssertEqual(summary.memory[1]?.count,1)
    }
    func testOptionalOnlyPathAndEmptyRequiredMaterial() {
        let empty:JSONValue = .object(["subjects":.array([]),"practices":.array([])])
        XCTAssertFalse(LearningEngine.path(empty,root:.null).done)
        let optional:JSONValue = .object(["subjects":.array([.object(["optional":.bool(true)])])])
        XCTAssertTrue(LearningEngine.path(optional,root:.null).done)
        XCTAssertFalse(LearningEngine.subject(.object([:]),root:.null).done)
    }
    func testGradeSheetAndSaturdayWeek() {
        let sheet=GradeSheet(evaluations:[[.string("test"),.number(15),.number(20),.number(30)]],finalWeight:40,target:85)
        XCTAssertEqual(sheet.earned,22.5)
        XCTAssertEqual(sheet.requiredFinal,156.25)
        XCTAssertEqual(Dates.day(Analytics.weekStart(Dates.parse("2026-12-14"))),"2026-12-12")
    }
    func testKnownIndependentEncryptedVector() throws {
        let fixture=Data(#"{"format":"alfarouk-backup-aes256-gcm-v1","salt":"AAECAwQFBgcICQoLDA0ODw==","nonce":"AAECAwQFBgcICQoL","tag":"XXtKaYqdofifbOecZA6TJA==","data":"+7Z8cV8uLDh/3xrL1KwJ7uYSwrspC6TYcnsa6tNb51YMu2pbWoImc17oTytVRbonV8WmS7hjT8s3"}"#.utf8)
        let decoded=try BackupCrypto.decrypt(fixture,password:"known-vector-password")
        XCTAssertEqual(String(decoding:decoded,as:UTF8.self),#"{"appId":"com.alfarouk.goals","version":"2.0","tasks":[]}"#)
    }

    func testAndroidQuranSnakeCaseRoundTrip() {
        let original:[String:JSONValue]=["id":.string("q"),"from_page":.number(12),"scheduled_date":.string("2026-12-14"),"session_result":.string("متقن"),"is_completed":.number(1)]
        var row=StorageSchema.read(original,table:"quran_records")
        XCTAssertEqual(row.number("fromPage"),12);XCTAssertTrue(row.complete)
        row.fields["fromPage"] = .number(13)
        let stored=StorageSchema.write(row,table:"quran_records")
        XCTAssertEqual(stored["from_page"],.number(13));XCTAssertNil(stored["fromPage"])
    }

    func testAcademicUnrecordedFinalIsNotCountedAsZero() throws {
        let entries=[AcademicAssessment(title:"Midterm",weight:20,maximum:20,earned:10),AcademicAssessment(title:"Final",weight:80,maximum:100,earned:nil)]
        let summary=try AcademicGradeSummary.calculate(entries,target:90)
        XCTAssertEqual(summary.earned,10);XCTAssertEqual(summary.gradedWeight,20)
        XCTAssertEqual(summary.remainingWeight,80);XCTAssertEqual(summary.requiredOnRemaining,100)
    }
    func testAcademicGradesRejectInvalidWeightsAndScores() {
        XCTAssertThrowsError(try AcademicGradeSummary.calculate([.init(title:"A",weight:70,maximum:100),.init(title:"B",weight:40,maximum:100)],target:85))
        XCTAssertThrowsError(try AcademicGradeSummary.calculate([.init(title:"A",weight:20,maximum:10,earned:11)],target:85))
        XCTAssertThrowsError(try AcademicGradeSummary.calculate([.init(title:"A",weight:20,maximum:0)],target:85))
    }
    func testAcademicStudyPlanRespectsDailyBudgetAndExamBoundary() throws {
        let start=Dates.parse("2026-01-01"),exam=Dates.parse("2026-01-04")
        let topics=[AcademicTopic(courseID:"c",title:"Strong",confidence:4,estimatedMinutes:40),AcademicTopic(courseID:"c",title:"Weak",confidence:0,estimatedMinutes:70)]
        let blocks=try AcademicPlanner.distribute(topics:topics,from:start,exam:exam,dailyMinutes:60)
        XCTAssertEqual(blocks.first?.title,"Weak")
        XCTAssertEqual(blocks.reduce(0){$0+$1.minutes},110)
        for group in Dictionary(grouping:blocks,by:{Dates.day($0.day)}).values{XCTAssertLessThanOrEqual(group.reduce(0){$0+$1.minutes},60)}
        XCTAssertTrue(blocks.allSatisfy{$0.day<exam})
    }
    func testAcademicOverloadedPlanFailsBeforeAnyCommit() {
        XCTAssertThrowsError(try AcademicPlanner.distribute(topics:[.init(courseID:"c",title:"Large",estimatedMinutes:600)],from:Dates.parse("2026-01-01"),exam:Dates.parse("2026-01-02"),dailyMinutes:30))
    }
    func testAcademicPreparationDoesNotMarkAttendanceAndKeySurvivesMaterialization() {
        var prep=LecturePreparation();prep.previewed=true;prep.materialsReady=true
        XCTAssertEqual(prep.preparationFraction,0.5)
        let virtual=Record(fields:["id":.string("occ_s"),"scheduleId":.string("s"),"scheduledDate":.string("2026-01-01"),"isCompleted":.number(0)])
        var stored=virtual;stored.fields["id"] = .string("attendance_s")
        XCTAssertEqual(GoalStore.lectureKey(virtual),GoalStore.lectureKey(stored))
        XCTAssertFalse(virtual.flag("isCompleted"))
    }
    @MainActor func testAcademicArchiveFreezesRealGradesAndPersistsPreparation() throws {
        let directory=URL.temporaryDirectory.appending(path:UUID().uuidString);defer{try? FileManager.default.removeItem(at:directory)}
        let file=directory.appending(path:"state.json"),store=GoalStore(file:file)
        var course=EntityDefaults.record(table:"courses");course.fields["id"] = .string("c");course.fields["title"] = .string("Course")
        try store.upsert(course,table:"courses")
        let term=AcademicTerm(title:"Term",start:Date().addingTimeInterval(-2592000),end:Date().addingTimeInterval(-86400),courseIDs:["c"])
        var profile=AcademicCourse();profile.finalGradePoint=3;profile.assessments=[.init(title:"Final",weight:100,maximum:100,earned:75)]
        store.updateAcademic{$0.terms=[term];$0.activeTermID=term.id;$0.courses[term.id+":c"]=profile;var prep=LecturePreparation();prep.previewed=true;$0.lectures["s:day"]=prep}
        XCTAssertNil(store.error)
        store.archiveAcademicTerm(term.id);XCTAssertNil(store.error)
        let snapshot=try XCTUnwrap(store.academic.terms.first?.snapshot)
        store.updateAcademic{$0.courses[term.id+":c"]?.finalGradePoint=4}
        XCTAssertEqual(store.academic.terms.first?.snapshot,snapshot)
        XCTAssertEqual(snapshot["grades"]?.at([.field("c"),.field("finalGradePoint")]),.number(3))
        XCTAssertTrue(try GoalStore(file:file).readAcademic().lectures["s:day"]?.previewed == true)
    }
    @MainActor func testAcademicCorruptPreferencesAreNotSilentlyOverwritten() throws {
        let directory=URL.temporaryDirectory.appending(path:UUID().uuidString);defer{try? FileManager.default.removeItem(at:directory)}
        let store=GoalStore(file:directory.appending(path:"state.json"))
        try store.writePreference("academicSystemV1",value:"broken")
        store.updateAcademic{$0.activeTermID="new"}
        XCTAssertNotNil(store.error)
        XCTAssertEqual(DomainEngine.preference(store.document,key:"academicSystemV1"),"broken")
    }

    @MainActor func testHubSessionDraftSurvivesReloadWithoutFinishing() throws {
        let directory=URL.temporaryDirectory.appending(path:UUID().uuidString);defer{try? FileManager.default.removeItem(at:directory)}
        let file=directory.appending(path:"state.json"),store=GoalStore(file:file)
        let activity=HubActivity(id:"removed",title:"Focus",kind:.learning,reference:"removed",minutes:25,done:false,priority:40,reason:"")
        store.startHubSession(activity)
        store.saveHubSessionDraft(notes:"Evidence",nextStep:"Practice next")
        store.pauseHubSession()
        let restored=GoalStore(file:file)
        XCTAssertEqual(restored.lifeHub.active?.notes,"Evidence")
        XCTAssertEqual(restored.lifeHub.active?.nextStep,"Practice next")
        XCTAssertNil(restored.lifeHub.active?.runningSince)
        XCTAssertTrue(restored.lifeHub.sessions.isEmpty)
    }
    @MainActor func testHubCorruptWorkspaceIsPreservedOnWrite() throws {
        let directory=URL.temporaryDirectory.appending(path:UUID().uuidString);defer{try? FileManager.default.removeItem(at:directory)}
        let store=GoalStore(file:directory.appending(path:"state.json"))
        try store.writePreference("learningWorkspaceV1",value:"broken")
        store.updateLearningWorkspace{$0.goals.append(.init(title:"Goal",journeyIDs:["items:c"]))}
        XCTAssertNotNil(store.error)
        XCTAssertEqual(DomainEngine.preference(store.document,key:"learningWorkspaceV1"),"broken")
    }
    func testQuranPlanStopsAtItsExactEndAndRejectsInvalidRanges() {
        var plan=QuranPlan(title:"Test",kind:"memorization",first:2,last:6,cursor:5,quantity:3,weekdays:[1])
        XCTAssertEqual(QuranPracticeEngine.range(plan,count:10),5..<7)
        plan.cursor=7;XCTAssertNil(QuranPracticeEngine.range(plan,count:10))
        plan.cursor=2;plan.quantity=0;XCTAssertNil(QuranPracticeEngine.range(plan,count:10))
    }
    func testQuranWeakRecallReturnsSoonerThanStrongRecall() {
        let now=Dates.parse("2026-12-15")
        XCTAssertEqual(Dates.day(QuranPracticeEngine.nextReview(rating:1,now:now)),"2026-12-16")
        XCTAssertEqual(Dates.day(QuranPracticeEngine.nextReview(rating:5,now:now)),"2027-01-14")
    }
    func testQuranRecitationDoesNotBecomeMemorizationOrRevision() {
        let verse=QuranVerse(surah:1,ayah:1,page:1,text:"test")
        let record=Record(fields:["id":.string("r"),"type":.string("recitation"),"isCompleted":.number(1),"scheduledDate":.string("2026-01-01"),"fromPage":.number(1),"toPage":.number(1),"pageCount":.number(1)])
        let summary=QuranSummary(records:[record],verses:[verse])
        XCTAssertTrue(summary.memory.isEmpty);XCTAssertTrue(summary.revision.isEmpty);XCTAssertEqual(summary.revisionVolume,0)
    }
    @MainActor func testQuranDailySourceIsIdempotentAndAdvancesViaHomeTask() throws {
        let directory=URL.temporaryDirectory.appending(path:UUID().uuidString);defer{try? FileManager.default.removeItem(at:directory)}
        let store=GoalStore(file:directory.appending(path:"state.json"))
        let plan=QuranPlan(title:"Plan",kind:"memorization",first:0,last:6,cursor:0,quantity:2,weekdays:Array(1...7))
        store.updateQuran{$0.plans=[plan]}
        store.prepareQuranToday();store.prepareQuranToday()
        XCTAssertNil(store.error);XCTAssertEqual(store.rows("quran_records").count,1)
        let record=try XCTUnwrap(store.rows("quran_records").first)
        let task=try XCTUnwrap(store.rows("tasks").first{$0.text("sourceId")==record.id})
        try store.commit(DomainEngine.complete(store.document,record:task,table:"tasks",done:true))
        XCTAssertEqual(store.quranWorkspace.plans[0].cursor,2)
        store.finishQuranPractice(record)
        XCTAssertEqual(store.quranWorkspace.plans[0].cursor,2)
        store.prepareQuranToday();XCTAssertEqual(store.rows("quran_records").count,1)
    }
    @MainActor func testCompletedPreparationDoesNotScheduleAnotherReminder() throws {
        var document=GoalStore.empty(),state=AcademicState(),prep=LecturePreparation()
        prep.previewed=true;prep.prerequisitesReviewed=true;prep.questionsPrepared=true;prep.materialsReady=true;prep.reviewed=true
        prep.preparationReminder=Date().addingTimeInterval(3600);prep.nextReview=Date().addingTimeInterval(7200)
        state.lectures["schedule:2026-12-15"]=prep
        try HubPreferences.write(state,key:"academicSystemV1",document:&document)
        let reminders=NotificationCoordinator.plan(document:document,now:Date())
        XCTAssertFalse(reminders.contains{$0.id.hasPrefix("academic-preparation:") || $0.id.hasPrefix("academic-review:")})
    }
    @MainActor func testBackupRoundTripPreservesAllConnectedWorkspaces() throws {
        var document=GoalStore.empty()
        var academic=AcademicState();academic.topics=[.init(courseID:"c",title:"Topic")]
        var learning=LearningWorkspace();learning.goals=[.init(title:"Goal",journeyIDs:["items:c"])]
        var quran=QuranWorkspace();quran.lastPage=55;quran.verses["1:1"]=QuranVersePractice()
        var hub=LifeHubState();hub.slots=[.init(activityID:"learning:id",day:Dates.day(),minutes:25)]
        try HubPreferences.write(academic,key:"academicSystemV1",document:&document)
        try HubPreferences.write(learning,key:"learningWorkspaceV1",document:&document)
        try HubPreferences.write(quran,key:"quranWorkspaceV1",document:&document)
        try HubPreferences.write(hub,key:"lifeHubV1",document:&document)
        let restored=try GoalStore.decode(JSONEncoder().encode(BackupTransfer.sanitized(document)))
        for key in ["academicSystemV1","learningWorkspaceV1","quranWorkspaceV1","lifeHubV1"] {
            XCTAssertEqual(DomainEngine.preference(restored,key:key),DomainEngine.preference(document,key:key))
        }
    }
    @MainActor func testCurrentSemesterScheduleDoesNotProjectAnotherCoursesLecture() throws {
        let day=Dates.parse("2026-12-15")
        var document=GoalStore.empty(),state=AcademicState()
        let term=AcademicTerm(title:"Current",start:Dates.parse("2026-12-01"),end:Dates.parse("2026-12-31"),courseIDs:["current"])
        state.terms=[term];state.activeTermID=term.id
        try HubPreferences.write(state,key:"academicSystemV1",document:&document)
        let schedules=["current","old"].map{course in Record(fields:["id":.string(course),"courseId":.string(course),"title":.string(course),"createdAt":.string("2026-01-01"),"dayOfWeek":.number(Double(DomainEngine.weekday(day))),"startTime":.string("08:00"),"durationMinutes":.number(90)])}
        DomainEngine.set(schedules,table:"lecture_schedules",in:&document)
        XCTAssertEqual(DomainEngine.occurrences(on:day,document:document).map{$0.text("courseId")},["current"])
    }
    func testQuranUndoRewindsAcrossLaterCompletionsAndReactivatesFinishedPlan() {
        let verses=(1...6).map{QuranVerse(surah:1,ayah:$0,page:1,text:"")}
        var plan=QuranPlan(title:"Test",kind:"memorization",first:0,last:5,cursor:6,quantity:2,weekdays:[1],active:false)
        func record(_ id:String,_ first:Int,_ last:Int,_ done:Bool)->Record{Record(fields:["id":.string("plan_"+plan.id+"_"+id),"surahNumber":.number(1),"endSurahNumber":.number(1),"fromAyah":.number(Double(first)),"toAyah":.number(Double(last)),"isCompleted":.number(done ? 1:0)])}
        var records=[record("a",1,2,true),record("b",3,4,false),record("c",5,6,true)]
        QuranPracticeEngine.reconcile(&plan,records:records,verses:verses)
        XCTAssertEqual(plan.cursor,2);XCTAssertTrue(plan.active)
        records[1]=record("b",3,4,true)
        QuranPracticeEngine.reconcile(&plan,records:records,verses:verses)
        XCTAssertEqual(plan.cursor,6);XCTAssertFalse(plan.active)
        records[0]=record("a",1,2,false)
        QuranPracticeEngine.reconcile(&plan,records:records,verses:verses)
        XCTAssertEqual(plan.cursor,0);XCTAssertTrue(plan.active)
        plan.active=false
        QuranPracticeEngine.reconcile(&plan,records:records,verses:verses)
        XCTAssertFalse(plan.active)
    }
    func hubLearningRoot(_ lessons:[JSONValue])->JSONValue {
        .object(["version":.number(2),"assignments":.array([]),"specializations":.array([]),"items":.array([.object(["id":.string("course"),"title":.string("Course"),"kind":.string("course"),"lessons":.array(lessons)])])])
    }
    func testHubLearningIdentitySurvivesReordering() throws {
        let a:JSONValue = .object(["id":.string("a"),"title":.string("A")])
        let b:JSONValue = .object(["id":.string("b"),"title":.string("B")])
        let unit=try XCTUnwrap(LearningCatalog.units(hubLearningRoot([a,b])).first)
        let reordered=hubLearningRoot([b,a])
        let path=try XCTUnwrap(unit.location.resolve(in:reordered))
        XCTAssertEqual(reordered.at(path).at([.field("id")]),.string("a"))
        XCTAssertEqual(LearningCatalog.units(reordered).last?.id,unit.id)
    }
    func testHubSharedCourseHasOneIdentityAcrossSpecialization() throws {
        var root=hubLearningRoot([.object(["id":.string("lesson"),"title":.string("Lesson")])])
        let subject:JSONValue = .object(["id":.string("subject"),"courseId":.string("course")])
        let spec:JSONValue = .object(["id":.string("spec"),"title":.string("Spec"),"paths":.array([.object(["id":.string("path"),"subjects":.array([subject])])])])
        root=root.replacing([.field("specializations")],with:.array([spec]))
        let units=LearningCatalog.units(root)
        XCTAssertEqual(units.count,1)
        XCTAssertEqual(Set(units[0].journeyIDs),Set(["items:course","specializations:spec"]))
    }
    func testHubPlanCannotDuplicateActivitiesOrExceedBudget() {
        let a=HubActivity(id:"a",title:"A",kind:.learning,reference:"a",minutes:45,done:false,priority:90,reason:"")
        let b=HubActivity(id:"b",title:"B",kind:.learning,reference:"b",minutes:30,done:false,priority:60,reason:"")
        let fixed=HubActivity(id:"fixed",title:"Lecture",kind:.task,reference:"x",minutes:90,done:false,fixed:true,priority:100,reason:"")
        let plan=HubPlanProposal.build([a,a,b,fixed],day:"2026-01-01",budget:60,energy:"normal")
        XCTAssertEqual(plan.slots.map(\.activityID),["a"])
        XCTAssertLessThanOrEqual(plan.slots.reduce(0){$0+$1.minutes},60)
        XCTAssertEqual(plan.deferred.map(\.id),["b"])
    }
    func testHubPausedFocusDoesNotAccumulateBackgroundTime() {
        let start=Date(timeIntervalSince1970:1000)
        var session=HubFocusSession(activityID:"a",title:"A",minutes:25,runningSince:start)
        session.accumulatedSeconds=session.seconds(now:start.addingTimeInterval(20));session.runningSince=nil
        XCTAssertEqual(session.seconds(now:start.addingTimeInterval(1000)),20)
    }
    func testHubReviewCardIntervalsAreExplicitAndRepeatable() {
        var card=LearningCard(unitID:"u",question:"Q",answer:"A")
        let day=Dates.parse("2026-01-01")
        card.rate(easy:true,now:day);XCTAssertEqual(Dates.day(card.due),"2026-01-02")
        card.rate(easy:true,now:card.due);XCTAssertEqual(Dates.day(card.due),"2026-01-05")
        card.rate(easy:false,now:card.due);XCTAssertEqual(Dates.day(card.due),"2026-01-06")
        XCTAssertEqual(card.stage,0);XCTAssertEqual(card.attempts,3)
    }
    @MainActor func testHubFocusCompletionUpdatesOriginalLessonAndStoresSessionOnce() throws {
        let directory=URL.temporaryDirectory.appending(path:UUID().uuidString);defer{try? FileManager.default.removeItem(at:directory)}
        let store=GoalStore(file:directory.appending(path:"state.json"))
        let root=hubLearningRoot([.object(["id":.string("lesson"),"title":.string("Lesson")])])
        try store.writePreference("independentLearning",value:String(decoding:JSONEncoder().encode(root),as:UTF8.self))
        let unit=try XCTUnwrap(store.learningUnits.first),activity=try XCTUnwrap(store.hubActivity(unit.id))
        store.startHubSession(activity);store.finishHubSession(notes:"Learned",nextStep:"Practice",complete:true)
        XCTAssertNil(store.error);XCTAssertTrue(store.learningUnits[0].read)
        XCTAssertEqual(store.lifeHub.sessions.count,1)
        XCTAssertEqual(store.learningWorkspace.units[unit.id]?.takeaway,"Learned")
        XCTAssertFalse((store.learningWorkspace.units[unit.id] ?? LearningPracticeState()).mastered(read:true))
        store.finishHubSession(notes:"Again",nextStep:"",complete:true)
        XCTAssertEqual(store.lifeHub.sessions.count,1)
    }
    @MainActor func testHubDeletedLessonCannotCompleteTheReplacementAtItsOldIndex() throws {
        let directory=URL.temporaryDirectory.appending(path:UUID().uuidString);defer{try? FileManager.default.removeItem(at:directory)}
        let store=GoalStore(file:directory.appending(path:"state.json"))
        let a:JSONValue = .object(["id":.string("a"),"title":.string("A")]),b:JSONValue = .object(["id":.string("b"),"title":.string("B")])
        try store.writePreference("independentLearning",value:String(decoding:JSONEncoder().encode(hubLearningRoot([a,b])),as:UTF8.self))
        store.startHubSession(try XCTUnwrap(store.hubActivity(store.learningUnits[0].id)))
        try store.writePreference("independentLearning",value:String(decoding:JSONEncoder().encode(hubLearningRoot([b])),as:UTF8.self))
        store.finishHubSession(notes:"",nextStep:"",complete:true)
        XCTAssertNotNil(store.error);XCTAssertFalse(store.learningUnits[0].read)
        XCTAssertNotNil(store.lifeHub.active)
        store.finishHubSession(notes:"Source removed",nextStep:"",complete:false)
        XCTAssertNil(store.lifeHub.active);XCTAssertEqual(store.lifeHub.sessions.count,1)
    }
    @MainActor func testHubAcademicStudyCompletionDoesNotCreateDuplicateTasks() throws {
        let directory=URL.temporaryDirectory.appending(path:UUID().uuidString);defer{try? FileManager.default.removeItem(at:directory)}
        let store=GoalStore(file:directory.appending(path:"state.json"))
        let block=AcademicStudyBlock(courseID:"c",topicID:"t",title:"Study",day:Date(),minutes:30)
        store.updateAcademic{$0.studyBlocks=[block]}
        let activities=store.hubActivities().filter{$0.reference==block.id}
        XCTAssertEqual(activities.count,1)
        store.startHubSession(try XCTUnwrap(activities.first));store.finishHubSession(notes:"Done",nextStep:"",complete:true)
        XCTAssertTrue(store.academic.studyBlocks[0].done)
        XCTAssertTrue(store.rows("tasks").isEmpty)
        XCTAssertEqual(store.lifeHub.sessions[0].activityID,"academic-study:"+block.id)
    }
}
