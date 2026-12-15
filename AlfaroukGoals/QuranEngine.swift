import Foundation

struct QuranVerse:Identifiable {
    let surah:Int;let ayah:Int;let page:Int;let text:String
    var id:String{"\(surah):\(ayah)"}
}
struct QuranPart:Identifiable {
    let from:Int;var to:Int;let record:Record;let surah:Int
    var id:String{"\(record.id):\(surah):\(from)"}
    var date:Date{Dates.parse(String((record.text("completedAt").isEmpty ? record.dateKey:record.text("completedAt")).prefix(10)))}
    func rating(at now:Date)->String {
        let days=DomainEngine.calendar.dateComponents([.day],from:DomainEngine.calendar.startOfDay(for:date),to:DomainEngine.calendar.startOfDay(for:now)).day ?? 0
        if days>=25{return "منسي"}
        let ratings=record.fields["surahRatings"]?.decoded
        let rating=ratings?.at([.field(String(surah))]).string ?? ""
        let result=rating.isEmpty ? record.text("result"):rating
        if days>=15 && result=="متقن"{return "يحتاج مراجعة"}
        return result
    }
}
struct QuranSummary {
    var memory:[Int:[Int:Record]]=[:]
    var revision:[Int:[Int:Record]]=[:]
    var memorizedPages=Set<Int>()
    var revisionVolume=0
    init(records:[Record],verses:[QuranVerse],now:Date=Date()) {
        let completed=records.filter{$0.complete && String(($0.text("completedAt").isEmpty ? $0.dateKey:$0.text("completedAt")).prefix(10))<=Dates.day(now)}.sorted{
            let a=$0.text("completedAt").isEmpty ? $0.dateKey:$0.text("completedAt")
            let b=$1.text("completedAt").isEmpty ? $1.dateKey:$1.text("completedAt")
            return a==b ? $0.text("createdAt")<$1.text("createdAt"):a<b
        }
        for r in completed {
            if r.text("type")=="recitation"{continue}
            let memoryRecord=r.text("type")=="memorization"
            let selected=verses.filter {v in
                let surah=r.number("surahNumber"),endSurah=r.number("endSurahNumber")
                if surah>0 {
                    if endSurah>0{return v.surah>=surah && v.surah<=endSurah && (v.surah != surah || v.ayah>=max(1,r.number("fromAyah"))) && (v.surah != endSurah || v.ayah<=(r.number("toAyah")>0 ? r.number("toAyah"):286))}
                    return v.surah==surah && v.ayah>=max(1,r.number("fromAyah")) && v.ayah<=(r.number("toAyah")>0 ? r.number("toAyah"):286)
                }
                return v.page>=max(1,r.number("fromPage")) && v.page<=min(604,r.number("toPage"))
            }
            if !memoryRecord{revisionVolume+=r.number("pageCount")}
            for v in selected {
                if memoryRecord{memory[v.surah,default:[:]][v.ayah]=r;memorizedPages.insert(v.page)}
                else{
                    revision[v.surah,default:[:]][v.ayah]=r
                    if r.flag("confirmsMemorization") && memory[v.surah]?[v.ayah] != nil{memory[v.surah]?[v.ayah]=r}
                }
            }
        }
    }
    func parts(surah:Int,memorization:Bool)->[QuranPart] {
        let entries=(memorization ? memory:revision)[surah] ?? [:]
        var result=[QuranPart]()
        for ayah in entries.keys.sorted(){
            guard let r=entries[ayah] else{continue}
            if let last=result.last,last.to+1==ayah,last.record.id==r.id{result[result.count-1].to=ayah}
            else{result.append(QuranPart(from:ayah,to:ayah,record:r,surah:surah))}
        }
        return result
    }
    func rating(surah:Int,memorization:Bool,now:Date=Date())->String {
        let values=parts(surah:surah,memorization:memorization).map{$0.rating(at:now)}
        for label in ["منسي","ضعيف","يحتاج مراجعة"] where values.contains(label){return label}
        return values.isEmpty || values.contains("") ? "لم يُقيّم":"متقن"
    }
}
enum QuranResources {
    static func verses()throws->[QuranVerse] {
        guard let url=Bundle.main.url(forResource:"verses",withExtension:"json",subdirectory:"ContentAssets") else{throw PortError.invalid("المصحف غير موجود")}
        let rows=try JSONDecoder().decode([[JSONValue]].self,from:Data(contentsOf:url))
        return try rows.map{r in guard r.count==4 else{throw PortError.invalid("بيانات مصحف غير صالحة")};return QuranVerse(surah:r[0].integer,ayah:r[1].integer,page:r[2].integer,text:r[3].string)}
    }
}
