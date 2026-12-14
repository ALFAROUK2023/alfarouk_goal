import Foundation

enum BackupTransfer {
    static let securityKeys:Set<String>=["passcodeHash","passcodeSalt","isPasscodeSet","isBiometricEnabled"]
    static func primaryKey(_ table:String)->String {table=="app_settings" ? "key":(table=="daily_snapshots" ? "dateStr":"id")}
    static func sanitized(_ document:[String:JSONValue])->[String:JSONValue] {
        var next=document
        let settings=DomainEngine.records(next,"app_settings").filter{!securityKeys.contains($0.text("key"))}
        DomainEngine.set(settings,table:"app_settings",in:&next);return next
    }
    static func merge(current:[String:JSONValue],incoming:[String:JSONValue])->[String:JSONValue] {
        var result=current
        for (table,value) in sanitized(incoming) {
            guard case .array(let newRows)=value else{result[table]=value;continue}
            let key=primaryKey(table);var rows=result[table]?.elements ?? []
            for row in newRows {
                let id=row.at([.field(key)]).string
                if let index=rows.firstIndex(where:{$0.at([.field(key)]).string==id}){rows[index]=row}else{rows.append(row)}
            }
            result[table] = .array(rows)
        }
        return result
    }
    static func preview(_ document:[String:JSONValue])->String {
        let labels=[("tasks","المهام"),("courses","المقررات"),("lectures","المحاضرات"),("assignments","التكاليف"),("projects","المشاريع"),("quran_records","جلسات القرآن")]
        return labels.map{"\($0.1): \(document[$0.0]?.elements.count ?? 0)"}.joined(separator:"\n")
    }
}
