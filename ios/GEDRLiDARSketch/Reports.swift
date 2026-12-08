import UIKit
import SwiftUI

enum Reports {
    static let assumptions = "Field verification required. Ceiling = horizontal floor projection. Walls use bounding height. Baseboard excludes openings touching the floor (2 in tolerance). Flood cuts deduct intersecting openings. Room-side wall totals include both sides of shared walls. Edited plans may change adjacency; original 3D capture is retained. Separate scan groups are not aligned. ESX is not supported."
    static func metrics(_ room: Room) -> [(String,Double,String)] {
        let q = Quantities(room)
        return [("Floor",Units.squareFeet(q.floor),"sq ft"),("Ceiling (projected)",Units.squareFeet(q.ceiling),"sq ft"),
                ("Gross wall",Units.squareFeet(q.grossWall),"sq ft"),("Net wall",Units.squareFeet(q.netWall),"sq ft"),
                ("Baseboard",Units.feet(q.baseboard),"linear ft"),("2 ft flood cut",Units.squareFeet(q.flood2),"sq ft"),
                ("4 ft flood cut",Units.squareFeet(q.flood4),"sq ft")]
    }
    static func csvCell(_ text: String) -> String {
        // Prevent spreadsheet formula execution from homeowner/room names.
        let trimmed = text.trimmingCharacters(in:.whitespacesAndNewlines)
        let safe = ["=","+","-","@","\t","\r"].contains(where:{ text.hasPrefix($0) || trimmed.hasPrefix($0) }) ? "'"+text : text
        return "\""+safe.replacingOccurrences(of:"\"",with:"\"\"")+"\""
    }
    static func export(_ project:PropertyProject) throws -> [URL] {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        var csv = [["Homeowner","Address","Scan group","Room","Level","Metric","Value","Unit","Basis","Notes"]]
        for group in project.groups {
            for room in group.rooms {
                let basis = room.edited ? "Edited plan" : "RoomPlan capture"
                for (metric,value,unit) in metrics(room) {
                    csv.append([project.homeowner,project.address,group.id.uuidString,room.name,String(room.story),metric,String(format:"%.3f",locale:Locale(identifier:"en_US_POSIX"),value),unit,basis,room.warnings.joined(separator:"; ")])
                }
                for (index,wall) in room.walls.enumerated() {
                    for opening in wall.openings {
                        for (label,value) in [("width",opening.width),("height",opening.height),("sill",opening.bottom)] {
                            csv.append([project.homeowner,project.address,group.id.uuidString,room.name,String(room.story),"Wall \(index+1) \(opening.kind) \(opening.id) \(label)",String(format:"%.3f",locale:Locale(identifier:"en_US_POSIX"),Units.feet(value)),"ft",basis,""])
                        }
                    }
                }
            }
        }
        csv.append([project.homeowner,project.address,"","","","Assumptions","","","",assumptions])
        let csvURL = dir.appendingPathComponent("GEDR-Measurements.csv")
        try csv.map { $0.map(csvCell).joined(separator:",") }.joined(separator:"\r\n").write(to:csvURL,atomically:true,encoding:.utf8)
        let pdfURL = dir.appendingPathComponent("GEDR-Measurement-Report.pdf")
        let renderer = UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:612,height:792))
        try renderer.writePDF(to:pdfURL) { ctx in
            var y: CGFloat = 0
            func page() {
                ctx.beginPage(); y = 36
                "GEDR | LiDAR Sketch".draw(at:CGPoint(x:36,y:y),withAttributes:[.font:UIFont.boldSystemFont(ofSize:22),.foregroundColor:UIColor(red:0.07,green:0.16,blue:0.28,alpha:1)])
                y += 36
            }
            func text(_ value:String, bold:Bool = false) {
                let attrs: [NSAttributedString.Key:Any] = [.font:bold ? UIFont.boldSystemFont(ofSize:12) : UIFont.systemFont(ofSize:11)]
                let bounds = (value as NSString).boundingRect(with:CGSize(width:540,height:10000),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:attrs,context:nil)
                if y+bounds.height > 746 { page() }
                (value as NSString).draw(in:CGRect(x:36,y:y,width:540,height:bounds.height+3),withAttributes:attrs)
                y += bounds.height+10
            }
            page(); text("PROPERTY MEASUREMENT REPORT",bold:true)
            text(project.homeowner); text(project.address); text("Generated \(Date().formatted())")
            text(assumptions)
            if project.groups.isEmpty { text("No rooms captured.") }
            for (groupIndex,group) in project.groups.enumerated() {
                for room in group.rooms {
                    page(); text("\(room.name) · Level \(room.story) · Scan group \(groupIndex+1)",bold:true)
                    text("\(group.merged ? "Structure merged" : "Individual capture; merge incomplete") · \(room.edited ? "Edited plan" : "Original measured geometry")")
                    PlanDrawing.draw(rooms:[room],in:CGRect(x:36,y:y,width:540,height:270),context:ctx.cgContext); y += 280
                    for (name,value,unit) in metrics(room) { text("\(name): \(String(format:"%.1f",value)) \(unit)") }
                    for warning in room.warnings { text("Review: \(warning)") }
                    for (index,wall) in room.walls.enumerated() {
                        text("Wall \(index+1): \(Units.dimension(wall.length)) × \(Units.dimension(wall.height))",bold:true)
                        for opening in wall.openings { text("\(opening.kind): \(Units.dimension(opening.width)) × \(Units.dimension(opening.height)); sill \(Units.dimension(opening.bottom))") }
                    }
                }
            }
        }
        return [pdfURL,csvURL]
    }
}
struct ShareFiles: UIViewControllerRepresentable {
    var urls:[URL]
    func makeUIViewController(context:Context) -> UIActivityViewController { UIActivityViewController(activityItems:urls,applicationActivities:nil) }
    func updateUIViewController(_ uiViewController:UIActivityViewController,context:Context) {}
}
