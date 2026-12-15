import SwiftUI

enum LearningStep: Hashable { case field(String), index(Int) }

extension JSONValue {
    func at(_ path: [LearningStep]) -> JSONValue {
        guard let step=path.first else{return self}
        let tail=Array(path.dropFirst())
        switch (self,step) {
        case (.object(let object),.field(let key)):return (object[key] ?? .null).at(tail)
        case (.array(let array),.index(let i)) where array.indices.contains(i):return array[i].at(tail)
        default:return .null
        }
    }
    func replacing(_ path:[LearningStep],with value:JSONValue) -> JSONValue {
        guard let step=path.first else{return value}
        let tail=Array(path.dropFirst())
        switch step {
        case .field(let key):
            var object:[String:JSONValue]=[:]
            if case .object(let existing)=self {object=existing}
            object[key]=(object[key] ?? .null).replacing(tail,with:value)
            return .object(object)
        case .index(let i):
            guard case .array(var array)=self,array.indices.contains(i) else{return self}
            array[i]=array[i].replacing(tail,with:value);return .array(array)
        }
    }
    var elements:[JSONValue] {if case .array(let v)=self{return v};return []}
}

extension GoalStore {
    func readLearningRoot()throws->JSONValue {
        let raw=DomainEngine.preference(document,key:"independentLearning")
        if raw.isEmpty{return .object(["version":.number(2),"items":.array([]),"assignments":.array([]),"specializations":.array([])])}
        let value=try JSONDecoder().decode(JSONValue.self,from:Data(raw.utf8))
        guard [1,2].contains(value.at([.field("version")]).integer) else{throw PortError.invalid("نسخة بيانات التعليم غير مدعومة")}
        guard case .array=value.at([.field("items")]),case .array=value.at([.field("assignments")]) else{throw PortError.invalid("بيانات التعليم ناقصة؛ لم تُغيّر النسخة المحفوظة")}
        return value
    }
    var learning:JSONValue {
        let raw=rows("app_settings").first{$0.text("key")=="independentLearning"}?.text("value") ?? ""
        return (try? JSONDecoder().decode(JSONValue.self,from:Data(raw.utf8))) ?? .object(["version":.number(2),"items":.array([]),"assignments":.array([]),"specializations":.array([])])
    }
    func writeLearning(_ path:[LearningStep],value:JSONValue) {
        perform {
            let next=try readLearningRoot().replacing(path,with:value)
            let data=try JSONEncoder().encode(next)
            try writePreference("independentLearning",value:String(decoding:data,as:UTF8.self))
        }
    }
}

struct LegacyNativeLearningView:View {
    var body:some View {
        List {
            Section {Text("استثمر في نفسك").font(.title2.bold())}
            NavigationLink("الكورسات واللغات والتعلّم") {LearningCollection(path:[.field("items")],title:"التعلّم",kind:"items")}
            NavigationLink("التكاليف التعليمية") {LearningCollection(path:[.field("assignments")],title:"التكاليف",kind:"assignments")}
            NavigationLink("التخصصات والمسارات") {LearningCollection(path:[.field("specializations")],title:"التخصصات",kind:"specializations")}
        }.navigationTitle("التعلّم")
    }
}

struct LearningCollection:View {
    @EnvironmentObject var store:GoalStore
    let path:[LearningStep];let title:String;let kind:String
    @State private var adding=false
    @State private var name=""
    var items:[JSONValue] {store.learning.at(path).elements}
    var body:some View {
        List {
            if items.isEmpty {ContentUnavailableView("لا توجد عناصر",systemImage:"books.vertical")}
            ForEach(Array(items.enumerated()),id:\.offset) { index,item in
                NavigationLink {
                    LearningDetail(path:path+[.index(index)],kind:kind)
                }label:{
                    HStack {
                        VStack(alignment:.leading) {
                            Text(item.at([.field("title")]).string)
                            let progress=LearningEngine.progress(item,kind:kind,root:store.learning)
                            if progress.total>0 {Text("\(progress.completed) / \(progress.total)").font(.caption).foregroundStyle(.secondary)}
                        }
                        Spacer()
                        if !item.at([.field("completedAt")]).string.isEmpty {Image(systemName:"checkmark.circle.fill")}
                    }
                }
            }.onDelete {indices in
                let remaining=items.enumerated().filter{!indices.contains($0.offset)}.map(\.element)
                store.writeLearning(path,value:.array(remaining))
            }
        }.navigationTitle(title).toolbar{Button{adding=true}label:{Image(systemName:"plus")}}
        .alert("إضافة عنصر",isPresented:$adding) {
            TextField("العنوان",text:$name)
            Button("إضافة") {
                let trimmed=name.trimmingCharacters(in:.whitespacesAndNewlines)
                guard !trimmed.isEmpty else{return}
                var object:[String:JSONValue]=["id":.string(UUID().uuidString),"title":.string(trimmed),"createdAt":.string(ISO8601DateFormatter().string(from:Date())),"kind":.string("course"),"source":.string(""),"link":.string(""),"notes":.string(""),"lessons":.array([]),"levels":.array([]),"itemId":.string(""),"requiredForCompletion":.bool(true)]
                for child in children(kind) {object[child.key] = .array([])}
                store.writeLearning(path,value:.array(items+[.object(object)]));name=""
            }
            Button("إلغاء",role:.cancel){name=""}
        }
    }
}

struct LearningDetail:View {
    @EnvironmentObject var store:GoalStore
    let path:[LearningStep];let kind:String
    var item:JSONValue {store.learning.at(path)}
    func text(_ key:String)->Binding<String> {
        Binding(get:{item.at([.field(key)]).string},set:{store.writeLearning(path+[.field(key)],value:.string($0))})
    }
    var body:some View {
        Form {
            Section("التفاصيل") {
                TextField("العنوان",text:text("title"))
                TextField("الملاحظات",text:text("notes"),axis:.vertical)
                if kind=="items" {
                    Picker("النوع",selection:text("kind")) {
                        Text("كورس").tag("course");Text("لغة").tag("language");Text("بودكاست").tag("podcast");Text("تطوير ذاتي").tag("development")
                    }
                }
                if kind=="lessons" {TextField("رابط الدرس",text:text("link")).keyboardType(.URL).textInputAutocapitalization(.never)}
                if ["lessons","practices","assignments"].contains(kind) {
                    Toggle(kind=="lessons" ? "اطلعت على المحتوى":"أنهيت العمل",isOn:Binding(get:{!item.at([.field("completedAt")]).string.isEmpty},set:{done in
                        if let unit=store.learningUnits.first(where:{$0.location.resolve(in:store.learning)==path}){store.setLearningRead(unit.id,read:done)}
                        else{store.writeLearning(path+[.field("completedAt")],value:done ? .string(ISO8601DateFormatter().string(from:Date())):.null)}
                    }))
                }
            }
            let progress=LearningEngine.progress(item,kind:kind,root:store.learning)
            if progress.total>0 {Section("التقدم") {ProgressView(value:Double(progress.completed),total:Double(progress.total));Text("\(progress.completed) من \(progress.total)")}}
            LearningOptions(path:path,kind:kind)
            if let unit=store.learningUnits.first(where:{$0.location.resolve(in:store.learning)==path}){NavigationLink("الفهم والتطبيق والمراجعة والجلسات"){LearningStudioView(unitID:unit.id)}}
            ForEach(children(kind),id:\.key) { child in
                NavigationLink(child.title) {LearningCollection(path:path+[.field(child.key)],title:child.title,kind:child.key)}
            }
        }.navigationTitle(item.at([.field("title")]).string)
    }
}

struct LearningChild {let key:String;let title:String}
func children(_ kind:String)->[LearningChild] {
    switch kind {
    case "items":return [.init(key:"levels",title:"المستويات"),.init(key:"lessons",title:"الدروس")]
    case "levels":return [.init(key:"lessons",title:"الدروس")]
    case "specializations":return [.init(key:"paths",title:"المسارات")]
    case "paths":return [.init(key:"subjects",title:"المواد"),.init(key:"practices",title:"التطبيقات والمشاريع")]
    case "subjects":return [.init(key:"lessons",title:"الدروس")]
    default:return []
    }
}
func learningProgress(_ value:JSONValue)->(done:Int,total:Int) {
    guard case .object(let object)=value else{return (0,0)}
    for key in ["levels","paths","subjects","lessons"] {
        let items=object[key]?.elements ?? []
        if !items.isEmpty {
            return items.reduce((done:0,total:0)) { result,child in
                let p=learningProgress(child);return (result.done+p.done,result.total+p.total)
            }
        }
    }
    return ((object["completedAt"]?.string.isEmpty == false || object["previouslyKnown"]?.flag == true) ? 1:0,1)
}
