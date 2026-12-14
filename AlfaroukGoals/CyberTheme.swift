import SwiftUI

enum CyberTheme {
    static func color(_ hex:UInt32)->Color{Color(red:Double((hex>>16)&255)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255)}
    static let darkBackground=color(0x050608),darkSurface=color(0x090B0F),darkBorder=color(0x1C222C)
    static let lightBackground=color(0xF5F7FA),lightSurface=Color.white,lightBorder=color(0xD8DFE8)
    static let success=color(0x00E676),warning=color(0xFF9100),danger=color(0xFF334B)
}
struct CyberPanel<Content:View>:View {
    @Environment(\.colorScheme) private var scheme
    var title:String?=nil
    @ViewBuilder let content:()->Content
    var body:some View {
        VStack(alignment:.leading,spacing:16){if let title{Text(title).font(.custom("IBMPlexSansArabic-Medium",size:13)).foregroundStyle(.secondary)};content()}
            .frame(maxWidth:.infinity,alignment:.leading).padding(18)
            .background(scheme == .dark ? CyberTheme.darkSurface:CyberTheme.lightSurface,in:RoundedRectangle(cornerRadius:8))
            .overlay(RoundedRectangle(cornerRadius:8).stroke(scheme == .dark ? CyberTheme.darkBorder:CyberTheme.lightBorder))
            .overlay(CornerMarks().stroke(.secondary,lineWidth:1).padding(6))
    }
}
struct CornerMarks:Shape {
    func path(in rect:CGRect)->Path {
        var path=Path();let length:CGFloat=9
        for (x,y,dx,dy) in [(rect.minX,rect.minY,CGFloat(1),CGFloat(1)),(rect.maxX,rect.minY,-1,1),(rect.minX,rect.maxY,1,-1),(rect.maxX,rect.maxY,-1,-1)] {
            path.move(to:CGPoint(x:x+dx*length,y:y));path.addLine(to:CGPoint(x:x,y:y));path.addLine(to:CGPoint(x:x,y:y+dy*length))
        };return path
    }
}
struct TacticalBar:View {
    @Binding var selection:Int
    @Environment(\.colorScheme) var scheme
    let titles=["الرئيسية","التعليم","الجامعة","القرآن","التقدم"]
    let codes=["CMD","EDU","ACA","QRN","INT"]
    let icons=["scope","books.vertical","graduationcap","book","chart.xyaxis.line"]
    var body:some View {
        HStack(spacing:0){ForEach(0..<5){i in Button{selection=i}label:{
            VStack(spacing:3){Rectangle().fill(selection==i ? Color.primary:Color.clear).frame(height:2).padding(.horizontal,20);Image(systemName:icons[i]).font(.system(size:18));Text(titles[i]).font(.custom("IBMPlexSansArabic-Medium",size:10));Text(codes[i]).font(.system(size:7,design:.monospaced))}.frame(maxWidth:.infinity).foregroundStyle(selection==i ? .primary:.secondary)
        }.accessibilityIdentifier("tab-\(i)")}}
        .frame(height:64).background(scheme == .dark ? CyberTheme.darkSurface:CyberTheme.lightSurface)
        .overlay(alignment:.top){Rectangle().fill(scheme == .dark ? CyberTheme.darkBorder:CyberTheme.lightBorder).frame(height:1)}
    }
}
struct CyberDashboardView:View {
    @EnvironmentObject var store:GoalStore
    @State private var day=Date()
    @State private var adding=false
    var tasks:[Record]{store.rows("tasks").filter{$0.dateKey==Dates.day(day) && !$0.text("sourceType").hasPrefix("club")}}
    var score:ProgressScore{ProgressScore(tasks)}
    var points:Int{store.rows("reward_ledger").filter{!$0.flag("isReversed")}.reduce(0){$0+$1.number("pointsAwarded")}}
    var body:some View {
        ScrollView{
            VStack(alignment:.leading,spacing:18){
                CyberPanel(title:"DAILY COMMAND // لوحة القيادة"){
                    HStack(spacing:20){
                        ZStack{Circle().stroke(.quaternary,lineWidth:9);Circle().trim(from:0,to:score.percentage/100).stroke(Color.primary,style:StrokeStyle(lineWidth:9,lineCap:.round)).rotationEffect(.degrees(-90));VStack{Text("\(Int(score.percentage))٪").font(.system(size:32,weight:.bold,design:.rounded));Text("نسبة الإنجاز").font(.caption).foregroundStyle(.secondary)}}.frame(width:108,height:108)
                        VStack(alignment:.leading,spacing:12){Text("رتبة: منضبط // مستوى \(points/300+1)").font(.headline);ProgressView(value:Double(points%300),total:300).tint(.primary);Text("المتبقي للمستوى التالي: \(300-points%300) XP").font(.caption).foregroundStyle(.secondary);Text("سلسلة: \(Analytics.streak(snapshots:store.rows("daily_snapshots"))) أيام").font(.caption).foregroundStyle(CyberTheme.warning)}
                    }
                }
                HStack{Metric(title:"مهام اليوم",value:"\(tasks.count)",symbol:"checklist");Metric(title:"محاضرات اليوم",value:"\(DomainEngine.occurrences(on:day,document:store.document).count)",symbol:"graduationcap");Metric(title:"نقاط الإنجاز",value:"\(points)",symbol:"star")}
                CyberPanel(title:"HISTORICAL CALENDAR // التقويم"){
                    DatePicker("اليوم",selection:$day,displayedComponents:.date).datePickerStyle(.graphical)
                }
                let active=tasks.first{$0.dynamicStatus(at:Date())=="inProgress"}
                if let active{CyberPanel(title:"CURRENT ACTIVITY // النشاط الحالي"){TaskRow(record:active,table:"tasks")}}
                let next=tasks.filter{!$0.complete && !$0.text("startTime").isEmpty && $0.start>Date()}.sorted{$0.start<$1.start}.first
                if let next{CyberPanel(title:"NEXT ACTIVITY // النشاط التالي"){TaskRow(record:next,table:"tasks")}}
                CyberPanel(title:"QUICK OPERATIONS // العمليات السريعة"){
                    HStack{Button("إضافة مهمة"){adding=true}.buttonStyle(.borderedProminent).accessibilityIdentifier("add-task");NavigationLink("الجدول الأسبوعي"){LectureDayView()}.buttonStyle(.bordered)}
                    HStack{NavigationLink("تخطيط اليوم"){DayPlannerView(day:day)};Spacer();NavigationLink("مركز التنبيهات"){ReminderCenterView()}}
                }
                CyberPanel(title:"ACADEMIC TRACK // الجامعة والمسار الأكاديمي"){
                    NavigationLink("التكاليف"){RecordListView(table:"assignments",title:"التكاليف")}
                    NavigationLink("المشاريع"){RecordListView(table:"projects",title:"المشاريع")}
                }
                CyberPanel(title:"TASKS // المهام"){
                    if tasks.isEmpty{Text("لا توجد مهام مجدولة لهذا اليوم.").foregroundStyle(.secondary)}
                    ForEach(tasks){TaskRow(record:$0,table:"tasks")}
                    NavigationLink("عرض جميع المهام"){RecordListView(table:"tasks",title:"المهام")}
                }
            }.padding(16)
        }.navigationTitle("أهداف الفاروق").navigationBarTitleDisplayMode(.inline)
        .toolbar{NavigationLink{SettingsView()}label:{Image(systemName:"gearshape")}}
        .sheet(isPresented:$adding){NavigationStack{RecordEditor(table:"tasks",initialDate:Dates.day(day))}}
        .onChange(of:day){_,value in store.perform{try store.commit(DomainEngine.normalize(store.document,on:Date(),projectionDate:value))}}
    }
}
struct DayPlannerView:View {
    @EnvironmentObject var store:GoalStore
    let day:Date
    @State private var start=Date()
    @State private var preview:[Record]=[]
    @State private var confirm=false
    var body:some View{Form{
        DatePicker("بداية الوقت المتاح",selection:$start,displayedComponents:.hourAndMinute)
        Button("معاينة توزيع المهام"){
            let date=Dates.day(day),components=DomainEngine.calendar.dateComponents([.hour,.minute],from:start)
            var cursor=DomainEngine.combine(date,time:String(format:"%02d:%02d",components.hour ?? 8,components.minute ?? 0))
            let fixed=store.rows("tasks").filter{$0.dateKey==date && !$0.text("startTime").isEmpty}
            preview=[]
            let flexible=store.rows("tasks").filter{$0.dateKey==date && $0.text("startTime").isEmpty && !$0.complete && !$0.isLinked}.sorted{$0.number("weight")>$1.number("weight")}
            for var task in flexible{
                var attempts=0
                while attempts<144{
                    let parts=DomainEngine.calendar.dateComponents([.hour,.minute],from:cursor)
                    task.fields["startTime"] = .string(String(format:"%02d:%02d",parts.hour ?? 0,parts.minute ?? 0))
                    if DomainEngine.conflicts(task,with:fixed+preview).isEmpty{break}
                    cursor=cursor.addingTimeInterval(300);attempts+=1
                }
                if attempts<144 && Dates.day(cursor)==date{preview.append(task);cursor=task.end.addingTimeInterval(300)}
            }
        }
        ForEach(preview){r in LabeledContent(r.title,value:r.text("startTime"))}
        if !preview.isEmpty{Button("اعتماد الخطة"){confirm=true}}
    }.navigationTitle("تخطيط اليوم").confirmationDialog("اعتماد أوقات المهام المعروضة؟",isPresented:$confirm,titleVisibility:.visible){Button("اعتماد"){store.perform{var next=store.document;for r in preview{DomainEngine.put(r,table:"tasks",in:&next)};try store.commit(next)};preview=[]}}}
}
