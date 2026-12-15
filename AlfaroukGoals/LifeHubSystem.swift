import Foundation

struct LearningLocation:Codable,Hashable {
    enum Part:Codable,Hashable {case field(String),item(String)}
    var parts:[Part]
    var key:String {parts.map{part in
        let prefix:String,value:String
        switch part{case .field(let s):prefix="f:";value=s;case .item(let s):prefix="i:";value=s}
        return prefix+Data(value.utf8).base64EncodedString().replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"+",with:"-")
    }.joined(separator:"/")}
    func resolve(in root:JSONValue)->[LearningStep]? {
        var value=root,path=[LearningStep]()
        for part in parts {switch part {
        case .field(let field):path.append(.field(field));value=value.at([.field(field)])
        case .item(let id):guard let index=value.elements.firstIndex(where:{$0.at([.field("id")]).string==id}) else{return nil};path.append(.index(index));value=value.elements[index]
        }}
        return path
    }
}
struct LearningUnit:Identifiable {
    var location:LearningLocation
    var value:JSONValue
    var journeyID:String
    var journeyTitle:String
    var journeyIDs:[String]=[]
    var kind:String
    var blockers:[String]
    var id:String{"learning:"+location.key}
    var title:String{value.at([.field("title")]).string}
    var read:Bool{!value.at([.field("completedAt")]).string.isEmpty}
}
enum LearningCatalog {
    static func units(_ root:JSONValue)->[LearningUnit] {
        var result=[LearningUnit]()
        var memberships=[String:Set<String>]()
        func walk(_ value:JSONValue,_ location:LearningLocation,_ journey:String,_ title:String,_ kind:String,_ inherited:[String]) {
            if value.at([.field("previouslyKnown")]).flag{return}
            let collections=["levels","lessons","paths","subjects","practices"]
            var hadChildren=false
            for field in collections {
                if kind=="language" && field=="lessons"{continue}
                let children=value.at([.field(field)]).elements
                if !children.isEmpty{hadChildren=true}
                for child in children {
                    let id=child.at([.field("id")]).string;guard !id.isEmpty else{continue}
                    let blockers=inherited+(["paths","subjects"].contains(field) ? LearningEngine.blockers(item:child,siblings:children,kind:field,root:root):[])
                    // Linked materials use the original course's lessons; never create a second identity.
                    if field=="subjects" && !child.at([.field("courseId")]).string.isEmpty{memberships["items:"+child.at([.field("courseId")]).string,default:[]].insert(journey);continue}
                    walk(child,.init(parts:location.parts+[.field(field),.item(id)]),journey,title,field,blockers)
                }
            }
            if !hadChildren && ["lessons","practices","assignments","podcast","development"].contains(kind) {
                result.append(.init(location:location,value:value,journeyID:journey,journeyTitle:title,kind:kind,blockers:inherited))
            }
        }
        for field in ["items","specializations","assignments"] {
            for item in root.at([.field(field)]).elements {
                let id=item.at([.field("id")]).string;guard !id.isEmpty else{continue}
                let kind=field=="items" ? item.at([.field("kind")]).string:field
                let parent=item.at([.field("itemId")]).string
                let course=root.at([.field("items")]).elements.first{$0.at([.field("id")]).string==parent}
                let journey=field=="assignments" && course != nil ? "items:"+parent:field+":"+id
                walk(item,.init(parts:[.field(field),.item(id)]),journey,course?.at([.field("title")]).string ?? item.at([.field("title")]).string,kind,[])
            }
        }
        var seen=Set<String>();return result.filter{seen.insert($0.id).inserted}.map{unit in var next=unit;next.journeyIDs=Array(Set([unit.journeyID]).union(memberships[unit.journeyID] ?? []));return next}
    }
}
struct LearningPracticeState:Codable {
    var understood=false
    var applied=false
    var tested=false
    var confidence=0
    var minutes=25
    var skill="general"
    var takeaway=""
    var nextAction=""
    var reviewAt:Date?
    func mastered(read:Bool)->Bool{read && understood && applied && tested}
}
struct LearningGoal:Codable,Identifiable {
    var id=UUID().uuidString
    var title:String
    var journeyIDs:[String]
    var targetDate:Date?
}
struct LearningCard:Codable,Identifiable {
    var id=UUID().uuidString
    var unitID:String
    var question:String
    var answer:String
    var due=Date()
    var stage=0
    var attempts=0
    mutating func rate(easy:Bool,now:Date=Date()){
        let interval=easy ? [1,3,7,14,30][max(0,min(4,stage))]:1
        attempts+=1;stage=easy ? min(stage+1,4):0
        due=DomainEngine.calendar.date(byAdding:.day,value:interval,to:now) ?? now.addingTimeInterval(86400)
    }
}
struct LearningWorkspace:Codable {
    var version=1
    var units:[String:LearningPracticeState]=[:]
    var goals:[LearningGoal]=[]
    var cards:[LearningCard]=[]
}
enum HubActivityKind:String,Codable {case task,preparation,academicStudy,learning,card,lectureReview,quranReview}
struct HubActivity:Identifiable {
    var id:String
    var title:String
    var kind:HubActivityKind
    var reference:String
    var due:Date?
    var minutes:Int
    var done:Bool
    var fixed:Bool=false
    var priority:Int
    var reason:String
}
struct HubSlot:Codable,Identifiable {
    var activityID:String
    var day:String
    var minutes:Int
    var id:String{day+":"+activityID}
}
struct HubDayReview:Codable {
    var learned=""
    var obstacle=""
    var tomorrow=""
}
struct HubFocusSession:Codable,Identifiable {
    var id=UUID().uuidString
    var activityID:String
    var title:String
    var minutes:Int
    var accumulatedSeconds=0
    var runningSince:Date?
    var finishedAt:Date?
    var notes=""
    var nextStep=""
    func seconds(now:Date=Date())->Int{accumulatedSeconds+max(0,Int(now.timeIntervalSince(runningSince ?? now)))}
}
struct LifeHubState:Codable {
    var version=1
    var budgets:[String:Int]=[:]
    var energy:[String:String]=[:]
    var slots:[HubSlot]=[]
    var reflections:[String:HubDayReview]=[:]
    var active:HubFocusSession?
    var sessions:[HubFocusSession]=[]
}
struct HubPlanProposal {
    var slots:[HubSlot]
    var deferred:[HubActivity]
    static func build(_ activities:[HubActivity],day:String,budget:Int,energy:String)->Self {
        var remaining=max(0,budget),slots=[HubSlot](),deferred=[HubActivity](),seen=Set<String>()
        let candidates=activities.filter{!$0.done && !$0.fixed}.sorted{a,b in
            if a.priority != b.priority{return a.priority>b.priority}
            if energy=="low" && a.minutes != b.minutes{return a.minutes<b.minutes}
            return (a.due ?? .distantFuture)<(b.due ?? .distantFuture)
        }
        for activity in candidates where seen.insert(activity.id).inserted {
            let minutes=max(5,activity.minutes)
            if minutes<=remaining{slots.append(.init(activityID:activity.id,day:day,minutes:minutes));remaining-=minutes}else{deferred.append(activity)}
        }
        return .init(slots:slots,deferred:deferred)
    }
}
enum HubPreferences {
    static func decode<T:Decodable>(_ type:T.Type,key:String,document:[String:JSONValue],fallback:()->T)throws->T {
        let raw=DomainEngine.preference(document,key:key)
        if raw.isEmpty{return fallback()}
        let version=try JSONDecoder().decode(JSONValue.self,from:Data(raw.utf8)).at([.field("version")])
        guard version.integer==1 else{throw PortError.invalid("نسخة بيانات التخطيط أو التعلم غير مدعومة")}
        return try JSONDecoder().decode(type,from:Data(raw.utf8))
    }
    static func write<T:Encodable>(_ value:T,key:String,document:inout [String:JSONValue])throws {
        let raw=String(decoding:try JSONEncoder().encode(value),as:UTF8.self)
        var rows=DomainEngine.records(document,"app_settings").map(\.fields)
        if let index=rows.firstIndex(where:{$0["key"]?.string==key}){rows[index]["value"] = .string(raw)}else{rows.append(["key":.string(key),"value":.string(raw)])}
        document["app_settings"] = .array(rows.map{.object($0)})
    }
}
