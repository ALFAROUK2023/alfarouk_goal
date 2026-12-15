import SwiftUI

struct AcademicExamDetailView:View {
    @EnvironmentObject var store:GoalStore
    let examID:String
    @State private var title=""
    @State private var notes=""
    @State private var course=""
    @State private var date=Date()
    @State private var selected=Set<String>()
    @State private var loaded=false
    var body:some View{Form{
        TextField("عنوان الاختبار",text:$title)
        Picker("المادة",selection:$course){ForEach(store.rows("courses")){Text($0.title).tag($0.id)}}
        DatePicker("موعد الاختبار",selection:$date)
        TextField("القاعة والتعليمات",text:$notes,axis:.vertical)
        Section("المواضيع الداخلة في الاختبار"){
            ForEach(store.academic.topics.filter{$0.courseID==course}){topic in Toggle(topic.title,isOn:Binding(get:{selected.contains(topic.id)},set:{if $0{selected.insert(topic.id)}else{selected.remove(topic.id)}}))}
        }
        NavigationLink("ملفات الاختبار"){AcademicFilesView(ownerID:"exam:"+examID)}
        NavigationLink("إنشاء خطة المذاكرة"){AcademicExamPlannerView(courseID:course)}
    }.navigationTitle("تفاصيل الاختبار").toolbar{Button("حفظ"){
        guard !title.trimmingCharacters(in:.whitespaces).isEmpty else{store.error="اكتب عنوان الاختبار";return}
        let root=store.preferenceJSON("studyPlanner");var exams=root.at([.field("exams")]).elements
        guard let i=exams.firstIndex(where:{$0.at([.field("id")]).string==examID}) else{store.error="الاختبار غير موجود";return}
        exams[i]=exams[i].replacing([.field("title")],with:.string(title)).replacing([.field("course")],with:.string(course)).replacing([.field("date")],with:.string(DomainEngine.iso(date))).replacing([.field("notes")],with:.string(notes)).replacing([.field("topicIDs")],with:.array(selected.sorted().map{.string($0)}))
        store.setPreferenceJSON("studyPlanner",value:root.replacing([.field("exams")],with:.array(exams)))
    }.disabled(!loaded)}.onAppear{
        guard !loaded,let exam=store.preferenceJSON("studyPlanner").at([.field("exams")]).elements.first(where:{$0.at([.field("id")]).string==examID}) else{return}
        title=exam.at([.field("title")]).string;course=exam.at([.field("course")]).string;notes=exam.at([.field("notes")]).string
        date=DomainEngine.instant(exam.at([.field("date")]).string) ?? Date();selected=Set(exam.at([.field("topicIDs")]).elements.map(\.string));loaded=true
    }}
}
