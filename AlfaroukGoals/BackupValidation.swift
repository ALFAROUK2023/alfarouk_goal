import Foundation

enum BackupValidation {
    static func validate(_ row:[String:JSONValue],table:String)throws {
        let record=StorageSchema.read(row,table:table)
        for key in ["scheduledDate","dateStr"] where record.fields[key] != nil && record.fields[key] != .null {
            let value=record.text(key)
            guard value.range(of:"^\\d{4}-\\d{2}-\\d{2}$",options:.regularExpression) != nil,Dates.day(Dates.parse(value))==value else{throw PortError.invalid("تاريخ غير صالح في \(table)")}
        }
        if table=="quran_records" {
            for key in ["fromPage","toPage"] where record.fields[key] != nil {guard (1...604).contains(record.number(key)) else{throw PortError.invalid("نطاق صفحات غير صالح")}}
            if record.fields["fromPage"] != nil && record.fields["toPage"] != nil && record.number("fromPage")>record.number("toPage"){throw PortError.invalid("ترتيب الصفحات غير صالح")}
            for key in ["surahNumber","endSurahNumber"] where record.fields[key] != nil && record.fields[key] != .null{guard (0...114).contains(record.number(key)) else{throw PortError.invalid("رقم سورة غير صالح")}}
            for key in ["fromAyah","toAyah"] where record.fields[key] != nil && record.fields[key] != .null{guard (0...286).contains(record.number(key)) else{throw PortError.invalid("رقم آية غير صالح")}}
        }
        if table=="lecture_schedules" && record.fields["dayOfWeek"] != nil{guard (1...7).contains(record.number("dayOfWeek")) else{throw PortError.invalid("يوم جدول غير صالح")}}
        for key in ["startTime","endTime"] where !record.text(key).isEmpty{
            guard record.text(key).range(of:"^([01][0-9]|2[0-3]):[0-5][0-9]$",options:.regularExpression) != nil else{throw PortError.invalid("وقت غير صالح في \(table)")}
        }
    }
}
