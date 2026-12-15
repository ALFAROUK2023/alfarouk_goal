import SwiftUI
import AVFoundation
import CoreText
import UIKit

@MainActor final class VerseAudio:ObservableObject {
    @Published var playing=false
    @Published var error:String?
    var player:AVPlayer?
    var observer:NSObjectProtocol?
    func play(surah:Int,ayah:Int,reader:String,repeating:Bool) {
        stop()
        let path=String(format:"%03d%03d.mp3",surah,ayah)
        guard let url=URL(string:"https://everyayah.com/data/\(reader)/\(path)") else{return}
        do{try AVAudioSession.sharedInstance().setCategory(.playback);try AVAudioSession.sharedInstance().setActive(true)}catch{self.error=error.localizedDescription;return}
        let item=AVPlayerItem(url:url);player=AVPlayer(playerItem:item)
        observer=NotificationCenter.default.addObserver(forName:.AVPlayerItemDidPlayToEndTime,object:item,queue:.main){[weak self] _ in
            Task{@MainActor in if repeating{self?.player?.seek(to:.zero);self?.player?.play()}else{self?.playing=false}}
        }
        player?.play();playing=true
    }
    func pause(){player?.pause();playing=false}
    func resume(){player?.play();playing=true}
    func stop(){player?.pause();player=nil;playing=false;if let observer{NotificationCenter.default.removeObserver(observer)};observer=nil}
    deinit{if let observer{NotificationCenter.default.removeObserver(observer)}}
}
struct VerseDetailView:View {
    let verse:QuranVerse
    @StateObject private var audio=VerseAudio()
    @State private var reader="Minshawy_Murattal_128kbps"
    @State private var repeating=false
    @State private var tafsir=""
    @State private var error=""
    @State private var loading=false
    var body:some View {
        Form{
            Section{Text(verse.text).font(.custom("KFGQPCHAFSUthmanicScript-Regula",size:28)).lineSpacing(14).textSelection(.enabled)}
            Section("التلاوة"){
                Picker("القارئ",selection:$reader){Text("محمد صديق المنشاوي").tag("Minshawy_Murattal_128kbps");Text("ياسر الدوسري").tag("Yasser_Ad-Dussary_128kbps")}
                Toggle("تكرار الآية",isOn:$repeating)
                Button(audio.playing ? "إيقاف مؤقت":"تشغيل"){
                    if audio.playing{audio.pause()}else if audio.player != nil{audio.resume()}else{audio.play(surah:verse.surah,ayah:verse.ayah,reader:reader,repeating:repeating)}
                }
                Button("إيقاف"){audio.stop()}
                if let error=audio.error{Text(error).foregroundStyle(.red)}
            }
            Section("التفسير الميسر"){
                if loading{ProgressView()}
                if !tafsir.isEmpty{Text(tafsir).textSelection(.enabled)}
                if !error.isEmpty{Text(error).foregroundStyle(.red)}
                Button("تحميل التفسير"){Task{await loadTafsir()}}.disabled(loading)
                Text("التلاوة والتفسير يحتاجان اتصالًا بالإنترنت.").font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle("\(verse.surah):\(verse.ayah)").onDisappear{audio.stop()}
        .onChange(of:reader){_,_ in audio.stop()}.onChange(of:repeating){_,_ in audio.stop()}
    }
    func loadTafsir()async{
        loading=true;defer{loading=false}
        do{
            let url=URL(string:"https://quranenc.com/api/v1/translation/aya/arabic_moyassar/\(verse.surah)/\(verse.ayah)")!
            var request=URLRequest(url:url);request.timeoutInterval=15
            let (data,response)=try await URLSession.shared.data(for:request)
            guard (response as? HTTPURLResponse)?.statusCode==200 else{throw PortError.invalid("تعذر تحميل التفسير")}
            let json=try JSONDecoder().decode(JSONValue.self,from:data)
            let row=json.at([.field("result")])
            guard row.at([.field("sura")]).integer==verse.surah,row.at([.field("aya")]).integer==verse.ayah else{throw PortError.invalid("استجابة آية غير مطابقة")}
            tafsir=row.at([.field("translation")]).string+"\n"+row.at([.field("footnotes")]).string;error=""
        }catch{self.error=error.localizedDescription}
    }
}
struct MadinahMushafView:View {
    @EnvironmentObject var store:GoalStore
    @State private var page=1
    @State private var layout:[[JSONValue]]=[]
    @State private var verses:[QuranVerse]=[]
    @State private var font=""
    @State private var selected:QuranVerse?
    @State private var error=""
    @State private var zoom:CGFloat=1
    var body:some View {
        VStack{
            Stepper("صفحة \(page) / 604",value:$page,in:1...604).padding(.horizontal)
            if !error.isEmpty{Text(error).foregroundStyle(.red)}
            if layout.count>=page && !font.isEmpty {
                GeometryReader{space in
                    VStack(spacing:0){
                        let lines=layout[page-1]
                        ForEach(Array(lines.enumerated()),id:\.offset){_,raw in
                            MadinahLine(row:raw.elements,font:font,firstPage:page<=2,onVerse:{id in selected=verses.first{$0.id==id}}).frame(height:space.size.height/CGFloat(max(1,lines.count)))
                        }
                    }.scaleEffect(zoom).gesture(MagnifyGesture().onChanged{zoom=min(4,max(1,$0.magnification))}.onEnded{_ in zoom=1})
                }.padding(12)
            }else{ProgressView()}
        }.navigationTitle("مصحف المدينة").task{page=max(1,min(604,store.quranWorkspace.lastPage));load()}.onChange(of:page){_,value in loadFont();store.updateQuran{$0.lastPage=value}}
        .sheet(item:$selected){v in NavigationStack{VerseDetailView(verse:v)}}
    }
    func load(){do{
        verses=try QuranResources.verses()
        guard let url=Bundle.main.url(forResource:"layout",withExtension:"json",subdirectory:"ContentAssets") else{throw PortError.invalid("ملف توزيع الصفحات غير موجود")}
        layout=try JSONDecoder().decode([[JSONValue]].self,from:Data(contentsOf:url));loadFont()
    }catch{self.error=error.localizedDescription}}
    func loadFont(){
        guard let url=Bundle.main.url(forResource:"p\(page)",withExtension:"ttf",subdirectory:"ContentAssets/Madinah"),let provider=CGDataProvider(url:url as CFURL),let cg=CGFont(provider),let name=cg.postScriptName else{error="تعذر تحميل خط الصفحة";font="";return}
        CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil);font=name as String;error=""
    }
}
struct MadinahLine:View {
    let row:[JSONValue];let font:String;let firstPage:Bool;let onVerse:(String)->Void
    var body:some View {
        GeometryReader{space in
            if row.count>=2 {
                let mode=row[0].integer
                if mode==2 {Text("سورة "+surahName(row[1].integer)).font(.headline).frame(maxWidth:.infinity,maxHeight:.infinity).overlay(Rectangle().stroke(.secondary.opacity(0.3)))}
                else if mode==3 {Text(row[1].string).font(.custom("KFGQPCHAFSUthmanicScript-Regula",size:21)).frame(maxWidth:.infinity,maxHeight:.infinity)}
                else if mode != 4 {
                    let words=row[1].elements.map(\.elements).filter{$0.count>=2}
                    let uiFont=UIFont(name:font,size:28) ?? UIFont.systemFont(ofSize:28)
                    let width=words.reduce(CGFloat(0)){$0+($1[0].string as NSString).size(withAttributes:[.font:uiFont]).width}
                    let gap=CGFloat(max(0,words.count-1))*3
                    let scale=min((firstPage && mode==1 ? space.size.width*0.82:space.size.width)/max(1,width+gap),space.size.height/31)
                    HStack(spacing:mode==1 ? 3*scale:0){
                        ForEach(Array(words.enumerated()),id:\.offset){index,word in
                            if mode==0 && index>0{Spacer(minLength:0)}
                            Text(word[0].string).font(.custom(font,size:28*scale)).fixedSize().onTapGesture{onVerse(word[1].string)}
                        }
                    }.frame(maxWidth:.infinity,maxHeight:.infinity)
                }
            }
        }
    }
}
func surahName(_ number:Int)->String {QuranNames.values[number] ?? "\(number)"}

struct QuranLogView:View {
    @EnvironmentObject var store:GoalStore
    @State private var verses:[QuranVerse]=[]
    @State private var error=""
    var summary:QuranSummary{QuranSummary(records:store.rows("quran_records"),verses:verses)}
    var body:some View{List{
        Section("ملخص"){LabeledContent("صفحات حفظ مسجلة",value:"\(summary.memorizedPages.count) / 604");LabeledContent("حجم المراجعة",value:"\(summary.revisionVolume) صفحة")}
        if !error.isEmpty{Text(error)}
        ForEach(1...114,id:\.self){number in
            let parts=summary.parts(surah:number,memorization:true)
            if !parts.isEmpty {
                Section(surahName(number)){
                    Text(summary.rating(surah:number,memorization:true))
                    ForEach(parts){part in VStack(alignment:.leading){Text("الآيات \(part.from)–\(part.to) · \(part.rating(at:Date()))");Text(Dates.day(part.date)).font(.caption)}}
                }
            }
        }
    }.navigationTitle("سجل الحفظ والمراجعة").task{do{verses=try QuranResources.verses()}catch{self.error=error.localizedDescription}}}
}
