import RoomPlan
import simd

enum RoomAdapter {
    static func convert(_ raw: CapturedRoom, name: String) -> Room {
        func point(_ p: SIMD3<Float>, _ transform: simd_float4x4) -> Point {
            let world = transform * SIMD4<Float>(p.x,p.y,p.z,1)
            return Point(x: Double(world.x),y: Double(world.z))
        }
        var warnings: [String] = []
        let surfaces = raw.doors + raw.windows + raw.openings
        let walls = raw.walls.map { wall -> Wall in
            let width = wall.dimensions.x
            let start = point(SIMD3(-width/2,0,0),wall.transform)
            let end = point(SIMD3(width/2,0,0),wall.transform)
            if wall.curve != nil { warnings.append("Curved wall approximated as a straight segment; verify manually.") }
            if wall.polygonCorners.count > 4 { warnings.append("Nonrectangular wall uses bounding height; verify gross wall area.") }
            if case .low = wall.confidence { warnings.append("Low-confidence wall: field verification required.") }
            let apertures = surfaces.filter { $0.parentIdentifier == wall.identifier }.map { opening -> Aperture in
                let local = simd_inverse(wall.transform) * opening.transform.columns.3
                let kind = raw.doors.contains(where: { $0.identifier == opening.identifier }) ? "Door" :
                    raw.windows.contains(where: { $0.identifier == opening.identifier }) ? "Window" : "Opening"
                return Aperture(id: opening.identifier,kind:kind,offset:Double(local.x+width/2),
                    width:Double(opening.dimensions.x),bottom:Double(local.y-opening.dimensions.y/2+wall.dimensions.y/2),height:Double(opening.dimensions.y))
            }
            return Wall(id:wall.identifier,start:start,end:end,height:Double(wall.dimensions.y),openings:apertures)
        }
        let floors = raw.floors.compactMap { floor -> [Point]? in
            guard floor.polygonCorners.count >= 3 else { return nil }
            return floor.polygonCorners.map { point($0,floor.transform) }
        }
        if floors.isEmpty { warnings.append("No floor polygon captured. Floor and ceiling quantities are unavailable (shown as zero).") }
        if surfaces.contains(where: { surface in !raw.walls.contains(where: { $0.identifier == surface.parentIdentifier }) }) {
            warnings.append("Unassigned opening omitted from deductions; verify openings manually.")
        }
        var contractor = ContractorRoom()
        contractor.inventory = raw.objects.map { object in
            let category: String
            switch object.category {
            case .storage: category = "Storage / cabinet candidate"
            case .refrigerator: category = "Refrigerator"
            case .stove: category = "Stove"
            case .oven: category = "Oven"
            case .dishwasher: category = "Dishwasher"
            case .washerDryer: category = "Washer / dryer"
            case .sink: category = "Sink"
            case .toilet: category = "Toilet"
            case .bathtub: category = "Bathtub"
            case .fireplace: category = "Fireplace"
            case .stairs: category = "Stairs"
            default: category = String(describing:object.category)
            }
            let confidence: String
            switch object.confidence {
            case .high: confidence = "High"
            case .medium: confidence = "Medium"
            case .low: confidence = "Low"
            @unknown default: confidence = "Unknown"
            }
            return InventoryItem(id:object.identifier,category:category,label:category,width:Double(object.dimensions.x),
                depth:Double(object.dimensions.z),height:Double(object.dimensions.y),center:point(.zero,object.transform),
                rotation:atan2(Double(object.transform.columns.0.z),Double(object.transform.columns.0.x)),
                source:"RoomPlan",confidence:confidence)
        }
        return Room(id:raw.identifier,name:name,story:raw.story,walls:walls,floors:floors,warnings:Array(Set(warnings)).sorted(),contractor:contractor)
    }
}
