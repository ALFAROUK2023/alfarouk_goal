import Foundation
import CryptoKit
import CommonCrypto
import Security

enum BackupCrypto {
    static let format="alfarouk-backup-aes256-gcm-v1"
    struct Envelope:Codable {let format:String;let salt:String;let nonce:String;let tag:String;let data:String}
    static func derive(password:String,salt:Data) throws -> SymmetricKey {
        let bytes=Array(password.utf8);var key=[UInt8](repeating:0,count:32)
        let status=salt.withUnsafeBytes { raw in
            bytes.withUnsafeBytes { passwordRaw in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),passwordRaw.baseAddress?.assumingMemoryBound(to:CChar.self),bytes.count,raw.baseAddress?.assumingMemoryBound(to:UInt8.self),salt.count,CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),600000,&key,32)
            }
        }
        guard status == kCCSuccess else {throw PortError.invalid("تعذر اشتقاق مفتاح النسخة")}
        return SymmetricKey(data:key)
    }
    static func encrypt(_ data:Data,password:String) throws -> Data {
        guard password.count>=8 else {throw PortError.invalid("استخدم كلمة مرور من 8 أحرف على الأقل")}
        var bytes=[UInt8](repeating:0,count:16)
        guard SecRandomCopyBytes(kSecRandomDefault,bytes.count,&bytes)==errSecSuccess else {throw PortError.invalid("تعذر توليد مفتاح عشوائي")}
        let salt=Data(bytes);let box=try AES.GCM.seal(data,using:derive(password:password,salt:salt))
        return try JSONEncoder().encode(Envelope(format:format,salt:salt.base64EncodedString(),nonce:Data(box.nonce).base64EncodedString(),tag:box.tag.base64EncodedString(),data:box.ciphertext.base64EncodedString()))
    }
    static func decrypt(_ input:Data,password:String) throws -> Data {
        let e=try JSONDecoder().decode(Envelope.self,from:input)
        guard e.format==format,let salt=Data(base64Encoded:e.salt),salt.count==16,let nonce=Data(base64Encoded:e.nonce),nonce.count==12,let tag=Data(base64Encoded:e.tag),tag.count==16,let data=Data(base64Encoded:e.data) else {throw PortError.invalid("ملف مشفر غير صالح")}
        let box=try AES.GCM.SealedBox(nonce:AES.GCM.Nonce(data:nonce),ciphertext:data,tag:tag)
        do {return try AES.GCM.open(box,using:derive(password:password,salt:salt))}
        catch {throw PortError.invalid("كلمة المرور غير صحيحة أو الملف تالف")}
    }
}
