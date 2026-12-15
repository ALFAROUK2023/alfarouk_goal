import SwiftUI

struct ImportedAcademicArchiveView:View {
    @EnvironmentObject var store:GoalStore
    var body:some View{List{
        ForEach(Array(store.preferenceJSON("universitySemesterArchive").elements.enumerated()),id:\.offset){_,entry in
            NavigationLink(entry.at([.field("title")]).string){ArchivedSemesterDetail(value:entry)}
        }
    }.navigationTitle("الفصول المستوردة")}
}

struct AcademicTermCoursesView:View {
    @EnvironmentObject var store:GoalStore
    let termID:String
    var body:some View{Form{
        ForEach(store.rows("courses")){course in
            Toggle(course.title,isOn:Binding(get:{store.academic.terms.first{$0.id==termID}?.courseIDs.contains(course.id) ?? false},set:{included in
                store.updateAcademic{state in
                    guard let i=state.terms.firstIndex(where:{$0.id==termID}),state.terms[i].closedAt==nil else{throw PortError.invalid("الفصل مؤرشف")}
                    state.terms[i].courseIDs.removeAll{$0==course.id}
                    if included{state.terms[i].courseIDs.append(course.id)}
                }
            }))
        }
    }.navigationTitle("مقررات الفصل")}
}
