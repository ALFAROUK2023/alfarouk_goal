import SwiftUI

struct ArchivedSemesterDetail:View {
    let value:JSONValue
    var body:some View {
        List {
            Section("الفترة") {
                LabeledContent("من",value:value.at([.field("start")]).string)
                LabeledContent("إلى",value:value.at([.field("end")]).string)
            }
            ForEach(Array(value.at([.field("courses")]).elements.enumerated()),id:\.offset){_,course in
                Section(course.at([.field("title")]).string) {
                    let grade=course.at([.field("grade")]).string
                    if !grade.isEmpty && !grade.hasPrefix("["){Text(grade)}
                    LabeledContent("التكاليف المكتملة",value:"\(course.at([.field("assignments")]).integer)")
                    LabeledContent("المشاريع المكتملة",value:"\(course.at([.field("projects")]).integer)")
                    ForEach(Array(course.at([.field("lectures")]).elements.enumerated()),id:\.offset){_,lecture in
                        VStack(alignment:.leading){Text(lecture.at([.field("title")]).string);Text(lecture.at([.field("date")]).string+" · "+attendanceLabel(lecture.at([.field("status")]).string)).font(.caption);let excuse=lecture.at([.field("excuse")]).string;if !excuse.isEmpty{Text(excuse).font(.caption).foregroundStyle(.secondary)}}
                    }
                }
            }
        }.navigationTitle(value.at([.field("title")]).string)
    }
}
