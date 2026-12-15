import Foundation

struct QuranPlan:Codable,Identifiable {
    var id=UUID().uuidString
    var title:String
    var kind:String
    var first:Int
    var last:Int
    var cursor:Int
    var quantity:Int
    var weekdays:[Int]
    var active=true
}
struct QuranVersePractice:Codable {
    var note=""
    var mistake=""
    var similar=""
    var rating=0
    var due:Date?
    var lastTest:Date?
    var bookmarked=false
}
struct QuranWorkspace:Codable {
    var version=1
    var plans:[QuranPlan]=[]
    var verses:[String:QuranVersePractice]=[:]
    var lastPage=1
}
enum QuranPracticeEngine {
    static func reconcile(_ plan:inout QuranPlan,records:[Record],verses:[QuranVerse]) {
        let wasFinished=plan.cursor>plan.last
        let completed=records.filter{$0.complete && $0.id.hasPrefix("plan_"+plan.id+"_")}.compactMap{record -> ClosedRange<Int>? in
            guard let first=verses.firstIndex(where:{$0.surah==record.number("surahNumber") && $0.ayah==record.number("fromAyah")}),let last=verses.firstIndex(where:{$0.surah==record.number("endSurahNumber") && $0.ayah==record.number("toAyah")}),first<=last else{return nil}
            return first...last
        }
        var cursor=plan.first
        while cursor<=plan.last,let end=completed.filter({$0.contains(cursor)}).map(\.upperBound).max(){cursor=min(plan.last+1,end+1)}
        plan.cursor=cursor
        plan.active=cursor<=plan.last && (plan.active || wasFinished)
    }
    static func nextReview(rating:Int,now:Date)->Date {
        let days=[1,1,3,7,14,30][max(0,min(5,rating))]
        return DomainEngine.calendar.date(byAdding:.day,value:days,to:now) ?? now
    }
    static func range(_ plan:QuranPlan,count:Int)->Range<Int>? {
        guard plan.first>=0,plan.last<count,plan.first<=plan.last,plan.cursor>=plan.first,plan.cursor<=plan.last,plan.quantity>0 else{return nil}
        return plan.cursor..<min(plan.last+1,plan.cursor+plan.quantity)
    }
}
@MainActor extension GoalStore {
    var quranWorkspace:QuranWorkspace{(try? HubPreferences.decode(QuranWorkspace.self,key:"quranWorkspaceV1",document:document,fallback:{QuranWorkspace()})) ?? QuranWorkspace()}
    func updateQuran(_ change:(inout QuranWorkspace)throws->Void){perform{
        var state=try HubPreferences.decode(QuranWorkspace.self,key:"quranWorkspaceV1",document:document,fallback:{QuranWorkspace()})
        try change(&state);var next=document;try HubPreferences.write(state,key:"quranWorkspaceV1",document:&next);try commit(next)
    }}
    func prepareQuranToday(){perform{
        let state=try HubPreferences.decode(QuranWorkspace.self,key:"quranWorkspaceV1",document:document,fallback:{QuranWorkspace()})
        guard state.plans.contains(where:{$0.active && $0.weekdays.contains(DomainEngine.weekday(Date()))}) else{return}
        let verses=try QuranResources.verses();var next=document
        for plan in state.plans where plan.active && plan.weekdays.contains(DomainEngine.weekday(Date())) {
            let id="plan_"+plan.id+"_"+Dates.day()
            if rows("quran_records").contains(where:{$0.id.hasPrefix("plan_"+plan.id+"_") && !$0.complete}){continue}
            guard !rows("quran_records").contains(where:{$0.id==id}),let range=QuranPracticeEngine.range(plan,count:verses.count) else{continue}
            let first=verses[range.lowerBound],last=verses[range.upperBound-1]
            let fields:[String:JSONValue]=["id":.string(id),"title":.string(plan.title),"type":.string(plan.kind),"scheduledDate":.string(Dates.day()),"createdAt":.string(DomainEngine.iso(Date())),"surahNumber":.number(Double(first.surah)),"endSurahNumber":.number(Double(last.surah)),"fromAyah":.number(Double(first.ayah)),"toAyah":.number(Double(last.ayah)),"fromPage":.number(Double(first.page)),"toPage":.number(Double(last.page)),"pageCount":.number(Double(last.page-first.page+1)),"isCompleted":.number(0),"status":.string("scheduled"),"notes":.string("خطة القرآن: "+plan.id)]
            DomainEngine.put(Record(fields:fields),table:"quran_records",in:&next)
        }
        if next != document{try commit(DomainEngine.normalize(next))}
    }}
    func finishQuranPractice(_ record:Record){perform{
        guard let current=rows("quran_records").first(where:{$0.id==record.id}),!current.complete else{return}
        try commit(DomainEngine.complete(document,record:current,table:"quran_records",done:true))
    }}
}
