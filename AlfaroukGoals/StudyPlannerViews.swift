import SwiftUI

extension GoalStore {
    func preferenceJSON(_ key:String)->JSONValue {
        .string(DomainEngine.preference(document,key:key)).decoded
    }
    func setPreferenceJSON(_ key:String,value:JSONValue) {
        perform{let data=try JSONEncoder().encode(value);try writePreference(key,value:String(decoding:data,as:UTF8.self))}
    }
}
struct GradeSheet {
    let evaluations:[[JSONValue]];let finalWeight:Double;let target:Double
    var earned:Double {evaluations.reduce(0){sum,row in guard row.count>=4,row[2].double>0 else{return sum};return sum+row[1].double/row[2].double*row[3].double}}
    var requiredFinal:Double? {finalWeight>0 ? max(0,(target-earned)/finalWeight*100):nil}
    var ungraded:Double {max(0,100-finalWeight-evaluations.reduce(0){$0+($1.count>3 ? $1[3].double:0)})}
}
extension JSONValue {var double:Double {if case .number(let n)=self{return n};return Double(string) ?? 0}}

struct StudyPlannerView:View {
    @EnvironmentObject var store:GoalStore
    var courseId:String?=nil
    @State private var adding=false
    @State private var title=""
    @State private var course=""
    @State private var date=Date()
    var data:JSONValue {store.preferenceJSON("studyPlanner")}
    var exams:[JSONValue] {data.at([.field("exams")]).elements.filter{courseId==nil || $0.at([.field("course")]).string==courseId}}
    var body:some View {
        List {
            Section("الدرجات") {
                ForEach(store.rows("courses").filter{courseId==nil || $0.id==courseId}){r in
                    NavigationLink(r.title){GradeEditor(course:r)}
                }
            }
            Section("الاختبارات") {
                ForEach(Array(exams.enumerated()),id:\.offset){_,exam in
                    VStack(alignment:.leading){Text(exam.at([.field("title")]).string);Text(exam.at([.field("date")]).string).font(.caption).foregroundStyle(.secondary)}
                }.onDelete{indices in
                    let removing=indices.map{exams[$0].at([.field("id")]).string}
                    let remaining=data.at([.field("exams")]).elements.filter{!removing.contains($0.at([.field("id")]).string)}
                    store.setPreferenceJSON("studyPlanner",value:data.replacing([.field("exams")],with:.array(remaining)))
                }
                Button("إضافة اختبار"){course=courseId ?? store.rows("courses").first?.id ?? "";adding=true}
            }
        }.navigationTitle("الاختبارات والدرجات")
        .sheet(isPresented:$adding){NavigationStack{Form{
            TextField("عنوان الاختبار",text:$title)
            Picker("المقرر",selection:$course){ForEach(store.rows("courses")){Text($0.title).tag($0.id)}}
            DatePicker("موعد الاختبار",selection:$date)
            Button("حفظ"){
                let id=UUID().uuidString
                let record:JSONValue = .object(["id":.string(id),"title":.string(title),"course":.string(course),"date":.string(DomainEngine.iso(date))])
                store.setPreferenceJSON("studyPlanner",value:data.replacing([.field("exams")],with:.array(data.at([.field("exams")]).elements+[record])))
                for lead in [0,60,1440] {
                    let trigger=date.addingTimeInterval(-Double(lead)*60)
                    if trigger>Date(){Reminders.schedule(id:"exam:\(id):\(lead)",title:"اختبار "+title,date:trigger){message in if let message{store.error=message}}}
                }
                adding=false;title=""
            }.disabled(title.trimmingCharacters(in:.whitespaces).isEmpty || course.isEmpty)
        }.navigationTitle("إضافة اختبار").toolbar{Button("إلغاء"){adding=false}}}}
    }
}
struct GradeEditor:View {
    @EnvironmentObject var store:GoalStore
    let course:Record
    @State private var name=""
    @State private var earned=0.0
    @State private var maximum=100.0
    @State private var weight=10.0
    @State private var trial=80.0
    var root:JSONValue{store.preferenceJSON("studyPlanner")}
    var grades:[JSONValue]{
        let existing=root.at([.field("grades"),.field(course.id)]).elements
        return existing.count>=6 ? existing:[.number(0),.number(0),.number(40),.number(85),.number(0),.number(0)]
    }
    var evaluations:[[JSONValue]]{
        if case .array(let values)=root.at([.field("evaluations"),.field(course.id)]){return values.map(\.elements)}
        if grades[1].double>0{return [[.string("أعمال السنة السابقة"),grades[0],grades[1],grades[1]]]}
        return []
    }
    var sheet:GradeSheet{GradeSheet(evaluations:evaluations,finalWeight:grades[2].double,target:grades[3].double)}
    func grade(_ i:Int)->Binding<Double>{Binding(get:{grades[i].double},set:{v in var values=grades;values[i] = .number(v);store.setPreferenceJSON("studyPlanner",value:root.replacing([.field("grades"),.field(course.id)],with:.array(values)))})}
    var body:some View {
        Form {
            Section("حاسبة الدرجات") {
                LabeledContent("درجتك الحالية",value:String(format:"%.1f / 100",sheet.earned))
                if let required=sheet.requiredFinal{Text(required>100 ? "الدرجة المستهدفة تتجاوز المتاح في النهائي":String(format:"المطلوب في النهائي %.1f٪",required))}
                Stepper("وزن النهائي: \(Int(grades[2].double))٪",value:grade(2),in:0...100)
                Stepper("الهدف: \(Int(grades[3].double))٪",value:grade(3),in:0...100)
                Stepper("الساعات: \(grades[4].double.formatted())",value:grade(4),in:0...30,step:0.5)
                Stepper("النقاط: \(grades[5].double.formatted())",value:grade(5),in:0...5,step:0.1)
            }
            Section("التقييمات") {
                ForEach(Array(evaluations.enumerated()),id:\.offset){_,r in if r.count>=4{LabeledContent(r[0].string,value:"\(r[1].double.formatted()) / \(r[2].double.formatted()) · \(r[3].double.formatted())٪")}}
                .onDelete{indices in
                    let remaining=evaluations.enumerated().filter{!indices.contains($0.offset)}.map{JSONValue.array($0.element)}
                    store.setPreferenceJSON("studyPlanner",value:root.replacing([.field("evaluations"),.field(course.id)],with:.array(remaining)))
                }
                TextField("اسم التقييم",text:$name)
                number("المكتسب",$earned);number("الحد الأعلى",$maximum);number("الوزن من 100",$weight)
                Button("إضافة تقييم"){
                    let rows=evaluations+[ [.string(name),.number(earned),.number(maximum),.number(weight)] ]
                    store.setPreferenceJSON("studyPlanner",value:root.replacing([.field("evaluations"),.field(course.id)],with:.array(rows.map{.array($0)})));name=""
                }.disabled(name.isEmpty || maximum<=0 || earned<0 || earned>maximum || weight<=0 || weight+sheet.finalWeight+evaluations.reduce(0){$0+($1.count>3 ? $1[3].double:0)}>100)
            }
            Section("تجربة درجة النهائي"){Slider(value:$trial,in:0...100,step:1);Text(String(format:"إذا حصلت على %.0f٪، ستكون درجتك %.1f",trial,sheet.earned+trial*sheet.finalWeight/100))}
        }.navigationTitle(course.title)
    }
    func number(_ title:String,_ binding:Binding<Double>)->some View{HStack{Text(title);TextField(title,value:binding,format:.number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)}}
}

struct LectureDayView:View {
    @EnvironmentObject var store:GoalStore
    @State private var day=Date()
    var lectures:[Record]{DomainEngine.occurrences(on:day,document:store.document)}
    var body:some View{List{
        DatePicker("اليوم",selection:$day,displayedComponents:.date)
        ForEach(lectures){r in NavigationLink{EntityWorkspace(initial:r,table:"lectures")}label:{VStack(alignment:.leading){Text(r.title);Text("\(r.text("startTime")) · \(attendanceLabel(r.attendance(at:Date())))").font(.caption)}}}
    }.navigationTitle("الحضور والمحاضرات")}
}

struct SemesterArchiveView:View {
    @EnvironmentObject var store:GoalStore
    @State private var from=Date()
    @State private var through=Date()
    @State private var name=""
    @State private var confirm=false
    var archive:[JSONValue]{store.preferenceJSON("universitySemesterArchive").elements}
    var body:some View{List{
        Section("حفظ ملخص فصل"){
            TextField("اسم الفصل",text:$name);DatePicker("من",selection:$from,in:...Date(),displayedComponents:.date);DatePicker("إلى",selection:$through,in:from...Date(),displayedComponents:.date)
            Button("حفظ الفصل"){confirm=true}.disabled(name.trimmingCharacters(in:.whitespaces).isEmpty || from>through || through>Date())
        }
        ForEach(Array(archive.enumerated()),id:\.offset){_,item in NavigationLink(item.at([.field("title")]).string){ScrollView{Text(pretty(item)).font(.body.monospaced()).textSelection(.enabled).padding()}}}
    }.navigationTitle("أرشيف الفصول").confirmationDialog("حفظ ملخص دون حذف البيانات الحالية؟",isPresented:$confirm,titleVisibility:.visible){Button("حفظ",action:save)}}
    func save(){
        let lower=Dates.day(from),upper=Dates.day(through)
        var lectures=[Record]();var day=DomainEngine.calendar.startOfDay(for:from);var count=0
        while Dates.day(day)<=upper && count<3660 {
            lectures+=DomainEngine.occurrences(on:day,document:store.document).filter{$0.end<=Date()}
            day=DomainEngine.calendar.date(byAdding:.day,value:1,to:day) ?? day.addingTimeInterval(86400);count+=1
        }
        let courses=store.rows("courses").map{course->JSONValue in
            let completed:(String)->Int={table in store.rows(table).filter{$0.text("courseId")==course.id && $0.dateKey>=lower && $0.dateKey<=upper && $0.complete}.count}
            return .object(["title":.string(course.title),"assignments":.number(Double(completed("assignments"))),"projects":.number(Double(completed("projects"))),"lectures":.array(lectures.filter{$0.text("courseId")==course.id}.map{r in .object(["title":.string(r.title),"date":.string(r.dateKey),"status":.string(r.attendance(at:Date())),"excuse":.string(r.text("absenceExcuse"))])}),"grade":.string(pretty(store.preferenceJSON("studyPlanner").at([.field("grades"),.field(course.id)])))])
        }
        let id=lower+":"+upper
        let summary:JSONValue = .object(["id":.string(id),"title":.string(name),"start":.string(lower),"end":.string(upper),"courses":.array(courses)])
        store.setPreferenceJSON("universitySemesterArchive",value:.array(archive.filter{$0.at([.field("id")]).string != id}+[summary]));name=""
    }
}
func pretty(_ value:JSONValue)->String{let encoder=JSONEncoder();encoder.outputFormatting=[.prettyPrinted,.sortedKeys];return (try? String(decoding:encoder.encode(value),as:UTF8.self)) ?? ""}
