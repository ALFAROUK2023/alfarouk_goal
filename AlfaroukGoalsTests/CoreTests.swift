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
}
