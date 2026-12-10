import UIKit
import SwiftUI

enum Reports {
    static func contractorRows(_ room:Room) -> [(String,String,String)] {
        guard let d = room.contractor else { return [] }
        var rows = MaterialTakeoff(room).rows.map { ($0.0,String(format:"%.2f",$0.1),$0.2) }
        rows.append(("Takeoff assumptions","Waste \(d.wastePercent)%; sheet \(d.drywallSheetSquareFeet) sq ft; paint \(d.paintCoverage) sq ft/gal; \(d.paintCoats) coats. Area allowance only. Drywall includes walls + ceiling; paint walls only.",""))
        rows.append(("Custom cut","Height \(d.customCutFeet) ft; selected wall IDs: \(d.selectedWallIDs.map(\.uuidString).joined(separator:", "))",""))
        rows.append(("Field verification",d.verifiedDate.map { "\(d.verifiedBy) · \($0.formatted())" } ?? "Not field-verified",""))
        rows.append(("Measurement notes",d.measurementNotes,""))
        for (index,item) in d.inventory.enumerated() {
            rows.append(("F\(index+1) Fixture: \(item.label)","\(item.category); \(Units.dimension(item.width)) W × \(Units.dimension(item.depth)) D × \(Units.dimension(item.height)) H; \(item.source); confidence \(item.confidence); \(item.verified ? "manually verified" : "unverified"); \(item.notes)",""))
        }
        for (index,r) in d.records.enumerated() { rows.append(("N\(index+1) \(r.kind): \(r.location)","\(r.date.formatted()) · \(r.value) \(r.unit) · \(r.note)\(r.photo == nil ? "" : " [photo in PDF and backup]")","")) }
        for i in d.estimate {
            rows.append(("Estimate: \(i.trade) / \(i.description)","\(i.quantity) \(i.unit) × (material $\(String(format:"%.2f",i.materialRate)) + labor $\(String(format:"%.2f",i.laborRate))) = $\(String(format:"%.2f",i.total))","USD"))
        }
        rows.append(("Estimate subtotal",String(format:"%.2f",d.estimate.reduce(0) { $0+$1.total }),"USD"))
        rows.append(("Estimate basis","User-entered rates; quantities are snapshots. Tax, overhead and profit excluded. Review overlapping material allowances before pricing.",""))
        return rows
    }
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
                for (label,value,unit) in contractorRows(room) {
                    csv.append([project.homeowner,project.address,group.id.uuidString,room.name,String(room.story),label,value,unit,basis,""])
                }
            }
        }
        csv.append([project.homeowner,project.address,"","","","Assumptions","","","",assumptions])
        csv.append([project.homeowner,project.address,"","","","Project scope","","","",project.scope ?? ""])
        let csvURL = dir.appendingPathComponent("GEDR-Measurements.csv")
        try csv.map { $0.map(csvCell).joined(separator:",") }.joined(separator:"\r\n").write(to:csvURL,atomically:true,encoding:.utf8)
        let pdfURL = dir.appendingPathComponent("GEDR-Measurement-Report.pdf")
        let renderer = UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:612,height:792))
        try renderer.writePDF(to:pdfURL) { ctx in
            var y: CGFloat = 0
            func page() {
                ctx.beginPage(); y = 36
                String((project.reportBrand ?? "GEDR").prefix(40)).draw(at:CGPoint(x:36,y:y),withAttributes:[.font:UIFont.boldSystemFont(ofSize:20),.foregroundColor:UIColor(red:0.07,green:0.16,blue:0.28,alpha:1)])
                y += 36
            }
            func textBlock(_ value:String, bold:Bool = false) {
                let attrs: [NSAttributedString.Key:Any] = [.font:bold ? UIFont.boldSystemFont(ofSize:12) : UIFont.systemFont(ofSize:11)]
                let bounds = (value as NSString).boundingRect(with:CGSize(width:540,height:10000),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:attrs,context:nil)
                if y+bounds.height > 746 { page() }
                (value as NSString).draw(in:CGRect(x:36,y:y,width:540,height:bounds.height+3),withAttributes:attrs)
                y += bounds.height+10
            }
            func text(_ value:String, bold:Bool = false) {
                // Bound each drawn block so long field notes paginate instead of clipping.
                for line in value.components(separatedBy:.newlines) {
                    var rest = line
                    repeat { let part = String(rest.prefix(600)); textBlock(part,bold:bold); rest = String(rest.dropFirst(part.count)) } while !rest.isEmpty
                }
            }
            page(); text("GENERAL CONTRACTING · MEASUREMENTS & SCOPE",bold:true)
            text(project.homeowner); text(project.address); text("Generated \(Date().formatted())")
            text(project.scope ?? "")
            text(assumptions)
            if project.groups.isEmpty { text("No rooms captured.") }
            for (groupIndex,group) in project.groups.enumerated() {
                for room in group.rooms {
                    page(); text("\(room.name) · Level \(room.story) · Scan group \(groupIndex+1)",bold:true)
                    text("\(group.manual == true ? "Manual room" : (group.merged ? "Structure merged" : "Individual capture; merge incomplete")) · \(room.edited ? "Edited plan / reviewed workspace" : "Original measured geometry")")
                    if y+280>746 { page() }
                    PlanDrawing.draw(rooms:[room],in:CGRect(x:36,y:y,width:540,height:270),context:ctx.cgContext); y += 280
                    for (name,value,unit) in metrics(room) { text("\(name): \(String(format:"%.1f",value)) \(unit)") }
                    for warning in room.warnings { text("Review: \(warning)") }
                    for (index,wall) in room.walls.enumerated() {
                        text("Wall \(index+1): \(Units.dimension(wall.length)) × \(Units.dimension(wall.height))",bold:true)
                        for opening in wall.openings { text("\(opening.kind): \(Units.dimension(opening.width)) × \(Units.dimension(opening.height)); sill \(Units.dimension(opening.bottom))") }
                    }
                    for (label,value,unit) in contractorRows(room) { text("\(label): \(value) \(unit)") }
                    for record in room.contractor?.records ?? [] {
                        if let data = record.photo, let image = UIImage(data:data) {
                            page(); text("\(room.name) · \(record.kind) · \(record.location)",bold:true)
                            text(record.date.formatted()); text(record.note)
                            if y+300>746 { page() }
                            let scale = min(540/image.size.width,300/image.size.height)
                            image.draw(in:CGRect(x:36,y:y,width:image.size.width*scale,height:image.size.height*scale))
                            y += image.size.height*scale+12
                        }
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
