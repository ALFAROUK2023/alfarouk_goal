import SwiftUI

struct AcademicRequirementsSection:View {
    @EnvironmentObject var store:GoalStore
    let record:Record;let table:String
    @State private var title=""
    @State private var submitting=false
    var current:Record{store.rows(table).first{$0.id==record.id} ?? record}
    var items:[JSONValue]{current.fields["iosRequirements"]?.decoded.elements ?? []}
    func save(_ values:[JSONValue]){store.perform{var r=current;r.fields["iosRequirements"] = .encodedString(.array(values));try store.upsert(r,table:table)}}
    var body:some View {
        Section("متطلبات العمل"){
            ForEach(Array(items.enumerated()),id:\.offset){index,item in
                Toggle(item.at([.field("title")]).string,isOn:Binding(get:{item.at([.field("done")]).flag},set:{done in var next=items;next[index]=item.replacing([.field("done")],with:.bool(done));save(next)}))
            }.onDelete{indices in save(items.enumerated().filter{!indices.contains($0.offset)}.map(\.element))}
            HStack{TextField("خطوة أو متطلب",text:$title);Button("إضافة"){guard !title.trimmingCharacters(in:.whitespaces).isEmpty else{return};save(items+[.object(["id":.string(UUID().uuidString),"title":.string(title),"done":.bool(false)])]);title=""}}
            TextField("الوقت المتوقع بالدقائق",value:Binding(get:{current.number("estimatedEffortMinutes")},set:{value in store.perform{guard (0...100000).contains(value) else{throw PortError.invalid("الوقت غير صالح")};var r=current;r.fields["estimatedEffortMinutes"] = .number(Double(value));try store.upsert(r,table:table)}}),format:.number).keyboardType(.numberPad)
        }
        Section("الإنجاز والتسليم"){
            LabeledContent("الحالة",value:statusLabel(current.text("status")))
            Button("إنهاء العمل"){store.perform{try store.toggle(current,table:table)}}.disabled(current.complete)
            Button("تسجيل تسليم العمل"){submitting=true}.disabled(current.text("status")=="submitted")
            if !current.text("iosSubmittedAt").isEmpty{Text("سُجّل التسليم: "+current.text("iosSubmittedAt")).font(.caption)}
        }.confirmationDialog("تأكيد أنك سلّمت العمل فعلًا؟",isPresented:$submitting,titleVisibility:.visible){Button("تم التسليم"){
            store.perform{
                var next=try DomainEngine.complete(store.document,record:current,table:table,done:true)
                guard var r=DomainEngine.records(next,table).first(where:{$0.id==current.id}) else{throw PortError.invalid("العمل غير موجود")}
                r.fields["status"] = .string("submitted");r.fields["iosSubmittedAt"] = .string(DomainEngine.iso(Date()))
                DomainEngine.put(r,table:table,in:&next);try store.commit(next)
            }
        }}
    }
}
