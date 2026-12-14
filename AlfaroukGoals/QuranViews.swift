import SwiftUI

struct Verse: Decodable, Identifiable {
    let id: Int; let sura: Int; let aya: Int; let text: String; let page: Int
}
struct QuranView: View {
    var body: some View {
        List {
            Section { Text("وَرَتِّلِ الْقُرْآنَ تَرْتِيلًا").font(.title2).padding(.vertical) }
            NavigationLink { MadinahMushafView() } label: { Label("المصحف الشريف",systemImage:"book.pages") }
            NavigationLink("سجل الحفظ ودورات المراجعة"){QuranLogView()}
            NavigationLink { RecordListView(table:"quran_records",title:"الحفظ والمراجعة") } label: { Label("جلسات الحفظ والمراجعة",systemImage:"checkmark.seal") }
        }.navigationTitle("القرآن الكريم")
    }
}
struct MushafView: View {
    @State private var verses: [[String:JSONValue]] = []
    @State private var page = 1
    @State private var search = ""
    @State private var failure = ""
    var shown: [[String:JSONValue]] { verses.filter { row in
        if !search.isEmpty { return (row["text"]?.string ?? "").contains(search) }
        return row["page"]?.integer == page
    } }
    var body: some View {
        VStack {
            Stepper("صفحة \(page) من 604",value:$page,in:1...604).padding()
            if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
            ScrollView {
                LazyVStack(alignment:.leading,spacing:24) {
                    ForEach(Array(shown.enumerated()),id:\.offset) { _, row in
                        Text((row["text"]?.string ?? "")+" ﴿\(row["aya"]?.integer ?? 0)﴾")
                            .font(.custom("KFGQPCHAFSUthmanicScript-Regula",size:28)).lineSpacing(16).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
                    }
                }.padding(24)
            }
        }.navigationTitle("المصحف").searchable(text:$search,prompt:"بحث في نص الآيات")
        .task {
            do {
                guard let url=Bundle.main.url(forResource:"verses",withExtension:"json",subdirectory:"ContentAssets") else {throw PortError.invalid("ملف المصحف غير موجود")}
                let rows=try JSONDecoder().decode([[JSONValue]].self,from:Data(contentsOf:url))
                verses=try rows.map { row in
                    guard row.count == 4 else {throw PortError.invalid("صيغة آية غير صالحة")}
                    return ["sura":row[0],"aya":row[1],"page":row[2],"text":row[3]]
                }
            } catch {failure=error.localizedDescription}
        }
    }
}
