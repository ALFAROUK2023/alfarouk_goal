import Foundation

enum StorageSchema {
    static let quran:[String:String]=[
        "fromPage":"from_page","toPage":"to_page","pageCount":"page_count","surahNumber":"surah_number","endSurahNumber":"end_surah_number","surahName":"surah_name","fromAyah":"from_ayah","toAyah":"to_ayah","scheduledDate":"scheduled_date","isCompleted":"is_completed","completedAt":"completed_at","reviewName":"review_name","confirmsMemorization":"confirms_memorization","result":"session_result","surahRatings":"surah_ratings","reviewReminderAt":"review_reminder_at","reminderLeadMinutes":"reminder_lead_minutes","createdAt":"created_at"
    ]
    static func read(_ fields:[String:JSONValue],table:String)->Record {
        var canonical=fields
        if table=="quran_records"{for (key,storage) in quran{if canonical[key]==nil{canonical[key]=fields[storage]}}}
        return Record(fields:canonical)
    }
    static func write(_ record:Record,table:String)->[String:JSONValue] {
        var fields=record.fields
        if table=="quran_records"{
            for (key,storage) in quran{if let value=fields[key]{fields[storage]=value;fields.removeValue(forKey:key)}}
        }
        return fields
    }
}
