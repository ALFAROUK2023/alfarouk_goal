import SwiftUI

struct LegacyUniversityView: View {
    @EnvironmentObject var store: GoalStore
    var body: some View {
        List {
            Section { Text("مساحتك الأكاديمية").font(.title2.bold());Text("المقررات والمحاضرات والتكاليف والمشاريع").foregroundStyle(.secondary) }
            Section("الفصل الدراسي") {
                destination("المقررات","courses","books.vertical")
                destination("المحاضرات والحضور","lectures","person.crop.rectangle")
                destination("التكاليف","assignments","doc.text")
                destination("المشاريع","projects","folder")
                destination("الجدول الأسبوعي","lecture_schedules","calendar")
                NavigationLink("محاضرات اليوم والحضور") {LectureDayView()}
                NavigationLink("الاختبارات والدرجات") {StudyPlannerView()}
                NavigationLink("أرشيف الفصول") {SemesterArchiveView()}
            }
        }.navigationTitle("الجامعة")
    }
    private func destination(_ title:String,_ table:String,_ icon:String) -> some View {
        NavigationLink { RecordListView(table:table,title:title) } label: { HStack { Label(title,systemImage:icon);Spacer();Text("\(store.rows(table).count)").foregroundStyle(.secondary) } }
    }
}
