import Foundation

enum BackupFailure: LocalizedError {
    case tooLarge
    var errorDescription: String? { "This backup exceeds the current 200 MB file or 150 MB capture-data limit. Reduce the project size before backing it up." }
}

enum ContractorValidation {
    static func valid(_ room:Room) -> Bool {
        guard !room.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              room.points.allSatisfy({ $0.x.isFinite && $0.y.isFinite && abs($0.x)<100_000 && abs($0.y)<100_000 }),
              room.walls.allSatisfy({ w in
                  w.height.isFinite && w.height>0 && w.height<1000 && w.length>0 && w.length<1000 && w.openings.allSatisfy { o in
                      [o.offset,o.width,o.height,o.bottom].allSatisfy(\.isFinite) && o.width>0 && o.height>0 && o.width<1000 && o.height<1000 && o.bottom >= -0.1 && o.offset >= -0.1 && o.offset <= w.length+0.1
                  }
              }) else { return false }
        guard let d = room.contractor else { return true }
        guard Set(d.inventory.map(\.id)).count == d.inventory.count,
              Set(d.records.map(\.id)).count == d.records.count,
              Set(d.estimate.map(\.id)).count == d.estimate.count,
              d.records.allSatisfy({ r in r.planPoint.map { $0.x.isFinite && $0.y.isFinite && abs($0.x)<100_000 && abs($0.y)<100_000 } ?? true }) else { return false }
        return [d.customCutFeet,d.wastePercent,d.drywallSheetSquareFeet,d.paintCoverage].allSatisfy(\.isFinite) &&
            d.customCutFeet>=0 && d.customCutFeet<1000 && d.wastePercent>=0 && d.wastePercent<=100 &&
            d.drywallSheetSquareFeet>0 && d.paintCoverage>0 && (1...10).contains(d.paintCoats) &&
            d.inventory.allSatisfy { i in
                [i.width,i.depth,i.height].allSatisfy { $0.isFinite && $0>0 && $0<1000 } &&
                [i.center.x,i.center.y,i.rotation].allSatisfy { $0.isFinite && abs($0)<100_000 }
            } && d.estimate.allSatisfy { i in
                [i.quantity,i.materialRate,i.laborRate,i.total].allSatisfy { $0.isFinite && $0>=0 && $0<1e12 }
            }
    }
}

struct ProjectBackup: Codable {
    var version = 1
    var project: PropertyProject
    var files: [String:Data]
    static func safeFilename(_ name:String) -> Bool {
        !name.isEmpty && name.count<200 && name != "." && name != ".." &&
        name.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.union(CharacterSet(charactersIn:"-_.")).contains($0) }
    }
    func validate() throws {
        guard version == 1, files.count<=2000, files.keys.allSatisfy(Self.safeFilename),
              files.values.reduce(0,{ $0+$1.count }) <= 150_000_000,
              Set(project.groups.map(\.id)).count == project.groups.count,
              project.groups.allSatisfy({ g in
                  Set(g.rooms.map(\.id)).count == g.rooms.count && g.rooms.allSatisfy(ContractorValidation.valid) &&
                  (g.modelFile == nil || (Self.safeFilename(g.modelFile!) && files[g.modelFile!] != nil)) &&
                  (g.manual == true || g.rooms.allSatisfy { files["\(g.id)-\($0.id).json"] != nil })
              }) else { throw CocoaError(.fileReadCorruptFile) }
    }
}

struct InventoryItem: Codable, Identifiable {
    var id = UUID()
    var category: String
    var label: String
    var width: Double
    var depth: Double
    var height: Double
    var center: Point
    var rotation: Double = 0
    var source = "Manual"
    var confidence = "Unverified"
    var verified = false
    var notes = ""
}
struct FieldRecord: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var kind = "Scope"
    var location = ""
    var note = ""
    var value = ""
    var unit = ""
    var photo: Data?
    var planPoint: Point?
}
struct EstimateItem: Codable, Identifiable {
    var id = UUID()
    var trade = "General"
    var description = ""
    var quantity = 1.0
    var unit = "each"
    var materialRate = 0.0
    var laborRate = 0.0
    var total: Double { quantity * (materialRate + laborRate) }
}
struct ContractorRoom: Codable {
    var inventory: [InventoryItem] = []
    var records: [FieldRecord] = []
    var estimate: [EstimateItem] = []
    var verifiedBy = ""
    var verifiedDate: Date?
    var measurementNotes = ""
    var customCutFeet = 2.0
    var selectedWallIDs: [UUID] = [] // Empty means no walls, not all walls.
    var wastePercent = 10.0
    var drywallSheetSquareFeet = 32.0
    var paintCoverage = 350.0
    var paintCoats = 2
}
struct MaterialTakeoff {
    let floorSquareFeet: Double
    let wallSquareFeet: Double
    let ceilingSquareFeet: Double
    let baseboardFeet: Double
    let drywallSheets: Double
    let wallPaintGallons: Double
    let customCutSquareFeet: Double
    let selectedWallSquareFeet: Double
    init(_ room: Room) {
        let settings = room.contractor ?? ContractorRoom(), q = Quantities(room)
        let waste = 1 + max(0,settings.wastePercent)/100
        floorSquareFeet = Units.squareFeet(q.floor) * waste
        wallSquareFeet = Units.squareFeet(q.netWall) * waste
        ceilingSquareFeet = Units.squareFeet(q.ceiling) * waste
        baseboardFeet = Units.feet(q.baseboard) * waste
        drywallSheets = ceil((wallSquareFeet + ceilingSquareFeet)/max(1,settings.drywallSheetSquareFeet))
        wallPaintGallons = ceil(Units.squareFeet(q.netWall) * Double(max(1,settings.paintCoats)) * waste / max(1,settings.paintCoverage))
        selectedWallSquareFeet = Units.squareFeet(room.walls.filter { settings.selectedWallIDs.contains($0.id) }.reduce(0) {
            $0 + max(0,$1.length*$1.height-Geometry.openingArea($1,below:$1.height))
        }) * waste
        customCutSquareFeet = Units.squareFeet(room.walls.filter { settings.selectedWallIDs.contains($0.id) }.reduce(0) { total, wall in
            let h = min(wall.height,max(0,settings.customCutFeet)/Units.feetPerMeter)
            return total + max(0,wall.length*h-Geometry.openingArea(wall,below:h))
        })
    }
    var rows: [(String,Double,String)] {
        [("Flooring incl. waste",floorSquareFeet,"sq ft"), ("Wall covering incl. waste",wallSquareFeet,"sq ft"),
         ("Ceiling covering incl. waste",ceilingSquareFeet,"sq ft"),("Baseboard incl. waste",baseboardFeet,"linear ft"),
         ("Drywall walls + ceiling",drywallSheets,"sheets"),("Wall paint",wallPaintGallons,"gallons"),
         ("Selected-wall cut area",customCutSquareFeet,"sq ft"),("Selected-wall insulation incl. waste",selectedWallSquareFeet,"sq ft")]
    }
}
extension Room {
    mutating func insertCorner(after index:Int) -> Bool {
        guard floors.count == 1, floors[0].indices.contains(index) else { return false }
        var points = floors[0]
        let a = points[index], b = points[(index+1)%points.count]
        guard let i = walls.firstIndex(where:{ ($0.start.distance(to:a)<0.15 && $0.end.distance(to:b)<0.15) || ($0.start.distance(to:b)<0.15 && $0.end.distance(to:a)<0.15) }),
              walls[i].length>0.1 else { return false }
        let old = walls[i], half = old.length/2
        guard old.openings.allSatisfy({ $0.offset+$0.width/2<=half || $0.offset-$0.width/2>=half }) else { return false }
        let middle = Point(x:(a.x+b.x)/2,y:(a.y+b.y)/2)
        var first = old; first.end = middle; first.openings = old.openings.filter { $0.offset<half }
        var second = old; second.id = UUID(); second.start = middle
        second.openings = old.openings.filter { $0.offset>=half }.map { var o = $0; o.offset -= half; return o }
        walls[i] = first; walls.insert(second,at:i+1)
        points.insert(middle,at:index+1); floors = [points]
        if contractor?.selectedWallIDs.contains(old.id) == true { contractor?.selectedWallIDs.append(second.id) }
        edited = true; clearVerification(); return true
    }
    mutating func removeCorner(at index:Int) -> Bool {
        guard floors.count == 1, floors[0].count>3, floors[0].indices.contains(index) else { return false }
        var points = floors[0]; let middle = points[index]
        let a = points[(index+points.count-1)%points.count], b = points[(index+1)%points.count]
        let affected = walls.indices.filter { walls[$0].start.distance(to:middle)<0.15 || walls[$0].end.distance(to:middle)<0.15 }
        guard affected.count == 2, affected.allSatisfy({ walls[$0].openings.isEmpty }) else { return false }
        points.remove(at:index); guard Geometry.isSimplePolygon(points) else { return false }
        let ids = affected.map { walls[$0].id }, height = walls[affected[0]].height
        walls.removeAll { ids.contains($0.id) }; walls.append(Wall(id:UUID(),start:a,end:b,height:height))
        contractor?.selectedWallIDs.removeAll { ids.contains($0) }
        floors = [points]; edited = true; clearVerification(); return true
    }
    static func rectangle(name: String, widthFeet: Double, depthFeet: Double, heightFeet: Double, story: Int) -> Room {
        let w = widthFeet/Units.feetPerMeter, d = depthFeet/Units.feetPerMeter, h = heightFeet/Units.feetPerMeter
        let points = [Point(x:0,y:0),Point(x:w,y:0),Point(x:w,y:d),Point(x:0,y:d)]
        let walls = points.indices.map { Wall(id:UUID(),start:points[$0],end:points[($0+1)%4],height:h) }
        return Room(id:UUID(),name:name,story:story,walls:walls,floors:[points],warnings:["Manually drawn room; field verification required."],edited:true,contractor:ContractorRoom())
    }
    mutating func clearVerification() {
        guard contractor != nil else { return }
        contractor?.verifiedBy = ""; contractor?.verifiedDate = nil
    }
    // Polygon editing intentionally requires a single simple floor loop.
    mutating func setFootprint(_ points: [Point]) -> Bool {
        guard Geometry.isSimplePolygon(points), let oldFloor = floors.first, floors.count == 1,
              oldFloor.count == points.count, walls.count == points.count else { return false }
        // Find each wall's matching edge before mutation; never guess wall order.
        var matches: [(Int,Int,Bool)] = []
        for i in walls.indices {
            guard let j = oldFloor.indices.first(where: { j in
                let a = oldFloor[j], b = oldFloor[(j+1)%oldFloor.count]
                return (walls[i].start.distance(to:a)<0.15 && walls[i].end.distance(to:b)<0.15) ||
                    (walls[i].start.distance(to:b)<0.15 && walls[i].end.distance(to:a)<0.15)
            }), !matches.contains(where: { $0.1 == j }) else { return false }
            matches.append((i,j,walls[i].start.distance(to:oldFloor[j])<0.15))
        }
        for (i,j,forward) in matches {
            let length = walls[i].length
            walls[i].start = points[forward ? j : (j+1)%points.count]
            walls[i].end = points[forward ? (j+1)%points.count : j]
            let ratio = walls[i].length/max(length,0.001)
            for k in walls[i].openings.indices {
                walls[i].openings[k].offset *= ratio
                walls[i].openings[k].width *= ratio
            }
        }
        floors = [points]; edited = true; clearVerification(); return true
    }
}
extension Geometry {
    static func isSimplePolygon(_ points: [Point]) -> Bool {
        guard points.count >= 3, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }), area(points)>0.01 else { return false }
        func cross(_ a:Point,_ b:Point,_ c:Point)->Double { (b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x) }
        for i in points.indices {
            let a = points[i], b = points[(i+1)%points.count]
            if a.distance(to:b)<0.05 { return false }
            for j in points.indices where j > i && j != (i+1)%points.count && (j+1)%points.count != i {
                let c = points[j], d = points[(j+1)%points.count]
                if max(a.x,b.x)+1e-9 < min(c.x,d.x) || max(c.x,d.x)+1e-9 < min(a.x,b.x) ||
                    max(a.y,b.y)+1e-9 < min(c.y,d.y) || max(c.y,d.y)+1e-9 < min(a.y,b.y) { continue }
                if cross(a,b,c)*cross(a,b,d)<=0 && cross(c,d,a)*cross(c,d,b)<=0 { return false }
            }
        }
        return true
    }
}
