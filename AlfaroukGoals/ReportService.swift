import Foundation
import UIKit

@MainActor enum ReportService {
    static func weekly(tasks:[Record],title:String="أهداف الفاروق — التقرير الأسبوعي") throws -> URL {
        let size=CGSize(width:595,height:842);let margin:CGFloat=36
        let renderer=UIGraphicsPDFRenderer(bounds:CGRect(origin:.zero,size:size))
        let data=renderer.pdfData { context in
            var y:CGFloat=0
            let style=NSMutableParagraphStyle();style.alignment = .right;style.baseWritingDirection = .rightToLeft
            func draw(_ text:String,large:Bool=false) {
                let attributes:[NSAttributedString.Key:Any] = [.font:UIFont.systemFont(ofSize:large ? 22 : 13),.foregroundColor:UIColor.black,.paragraphStyle:style]
                let width=size.width-2*margin
                let height=(text as NSString).boundingRect(with:CGSize(width:width,height:10000),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:attributes,context:nil).height+14
                if y==0 || y+height>size.height-margin {context.beginPage();y=margin}
                (text as NSString).draw(in:CGRect(x:margin,y:y,width:width,height:height),withAttributes:attributes);y+=height
            }
            draw(title,large:true)
            draw(Dates.day())
            let score=ProgressScore(tasks);draw("مكتملة: \(score.completed) / \(score.planned) · الإنجاز الموزون: \(score.percentage)٪")
            if tasks.isEmpty {draw("لا توجد مهام في هذه الفترة")}
            for r in tasks {draw("\(r.complete ? "✓" : "○") \(r.title) — \(r.dateKey)\n\(r.text("notes"))")
                if r.number("fromPage")>0{draw("الصفحات \(r.number("fromPage"))–\(r.number("toPage")) · \(r.text("result"))")}
                for milestone in r.milestones{draw("— \(milestone.title) · \(milestone.flag("isCompleted") ? "مكتملة":"قيد العمل")")}
            }
        }
        let directory=URL.temporaryDirectory.appending(path:UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let url=directory.appending(path:"alfarouk-weekly.pdf")
        try data.write(to:url,options:[.atomic,.completeFileProtection]);return url
    }
}
