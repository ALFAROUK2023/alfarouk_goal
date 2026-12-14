import Foundation
import CryptoKit
import Security
import SwiftUI

enum PINVault {
    private static let service="com.alfarouk.goals.ios.lock"
    struct Credential:Codable {let salt:String;let hash:Data;var failures:Int;var until:Date?}
    private static func read()throws->Credential? {
        let query:[String:Any]=[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:"pin",kSecReturnData as String:true,kSecMatchLimit as String:kSecMatchLimitOne]
        var result:CFTypeRef?;let status=SecItemCopyMatching(query as CFDictionary,&result)
        if status==errSecItemNotFound{return nil}
        guard status==errSecSuccess,let data=result as? Data else{throw PortError.invalid("تعذر فتح مفتاح القفل")}
        return try JSONDecoder().decode(Credential.self,from:data)
    }
    private static func write(_ value:Credential)throws {
        let data=try JSONEncoder().encode(value)
        let query:[String:Any]=[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:"pin"]
        let status=SecItemUpdate(query as CFDictionary,[kSecValueData as String:data] as CFDictionary)
        if status==errSecItemNotFound {
            var insert=query;insert[kSecValueData as String]=data;insert[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            guard SecItemAdd(insert as CFDictionary,nil)==errSecSuccess else{throw PortError.invalid("تعذر حفظ القفل")}
        }else if status != errSecSuccess{throw PortError.invalid("تعذر تحديث القفل")}
    }
    static var configured:Bool {
        do{return try read() != nil}catch{return true} // Fail closed if Keychain is unavailable.
    }
    static func set(_ pin:String)throws {
        guard (4...12).contains(pin.count),pin.allSatisfy({$0.isASCII && $0.isNumber}) else{throw PortError.invalid("استخدم من 4 إلى 12 رقمًا")}
        var bytes=[UInt8](repeating:0,count:16)
        guard SecRandomCopyBytes(kSecRandomDefault,bytes.count,&bytes)==errSecSuccess else{throw PortError.invalid("تعذر إنشاء ملح آمن")}
        let salt=Data(bytes).base64EncodedString()
        try write(Credential(salt:salt,hash:hash(pin,salt:salt),failures:0,until:nil))
    }
    static func hash(_ pin:String,salt:String)->Data {
        var data=Data((pin+salt).utf8)
        for _ in 0..<1000{data=Data(SHA256.hash(data:data))}
        return data
    }
    static func verify(_ pin:String,now:Date=Date())throws->Bool {
        guard var value=try read() else{return false}
        if let until=value.until,until>now{throw PortError.invalid("محاولات كثيرة؛ انتظر \(Int(ceil(until.timeIntervalSince(now)))) ثانية")}
        let computed=hash(pin,salt:value.salt)
        let equal=computed.count==value.hash.count && zip(computed,value.hash).reduce(UInt8(0)){$0|($1.0 ^ $1.1)}==0
        if equal{value.failures=0;value.until=nil}else{value.failures+=1;if value.failures>=5{value.until=now.addingTimeInterval(30)}}
        try write(value);return equal
    }
    static func remove()throws {
        let query:[String:Any]=[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:"pin"]
        let status=SecItemDelete(query as CFDictionary)
        guard status==errSecSuccess || status==errSecItemNotFound else{throw PortError.invalid("تعذر إزالة القفل")}
    }
}
struct PINSettingsView:View {
    @EnvironmentObject var store:GoalStore
    @AppStorage("pinEnabled") var enabled=false
    @State private var pin=""
    @State private var repeated=""
    @State private var old=""
    var body:some View {
        Form {
            if PINVault.configured{SecureField("الرمز الحالي",text:$old).keyboardType(.numberPad)}
            SecureField("رمز جديد (4–12 رقمًا)",text:$pin).keyboardType(.numberPad)
            SecureField("تأكيد الرمز",text:$repeated).keyboardType(.numberPad)
            Button("حفظ الرمز"){
                store.perform{
                    if PINVault.configured{guard try PINVault.verify(old) else{throw PortError.invalid("الرمز الحالي غير صحيح")}}
                    guard pin==repeated else{throw PortError.invalid("الرمزان غير متطابقين")}
                    try PINVault.set(pin);enabled=true;pin="";repeated="";old=""
                }
            }
            if PINVault.configured{Button("إزالة رمز التطبيق",role:.destructive){store.perform{guard try PINVault.verify(old) else{throw PortError.invalid("الرمز الحالي غير صحيح")};try PINVault.remove();enabled=false;old=""}}}
        }.navigationTitle("رمز التطبيق")
    }
}
