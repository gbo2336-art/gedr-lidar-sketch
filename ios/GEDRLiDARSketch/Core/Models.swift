import Foundation

struct Point: Codable, Equatable {
    var x: Double
    var y: Double
    func distance(to p: Point) -> Double { hypot(x - p.x, y - p.y) }
}
struct Aperture: Codable, Identifiable {
    var id: UUID
    var kind: String
    var offset: Double // metres from wall start to opening centre
    var width: Double
    var bottom: Double
    var height: Double
}
struct Wall: Codable, Identifiable {
    var id: UUID
    var start: Point
    var end: Point
    var height: Double
    var openings: [Aperture] = []
    var length: Double { start.distance(to: end) }
}
struct Room: Codable, Identifiable {
    var id: UUID
    var name: String
    var story: Int
    var walls: [Wall]
    var floors: [[Point]]
    var warnings: [String] = []
    var edited = false
    var contractor: ContractorRoom? // Optional so existing projects continue to decode.
    var floorArea: Double { floors.reduce(0) { $0 + Geometry.area($1) } }
    var points: [Point] { walls.flatMap { [$0.start, $0.end] } + floors.flatMap { $0 } }
    mutating func resize(width: Double, depth: Double, height: Double) {
        guard let minX = points.map(\.x).min(), let minY = points.map(\.y).min(),
              let maxX = points.map(\.x).max(), let maxY = points.map(\.y).max(),
              maxX > minX, maxY > minY, width > 0, depth > 0, height > 0,
              width.isFinite, depth.isFinite, height.isFinite else { return }
        let sx = width / (maxX - minX), sy = depth / (maxY - minY)
        func scale(_ p: Point) -> Point { Point(x: minX + (p.x-minX)*sx, y: minY + (p.y-minY)*sy) }
        for i in walls.indices {
            let oldLength = walls[i].length, oldHeight = walls[i].height
            walls[i].start = scale(walls[i].start); walls[i].end = scale(walls[i].end)
            let ratio = oldLength > 0 ? walls[i].length / oldLength : 1
            for j in walls[i].openings.indices {
                walls[i].openings[j].offset *= ratio
                walls[i].openings[j].width *= ratio
                walls[i].openings[j].bottom *= height / max(oldHeight, 0.01)
                walls[i].openings[j].height *= height / max(oldHeight, 0.01)
            }
            walls[i].height = height
        }
        floors = floors.map { $0.map(scale) }; edited = true; clearVerification()
    }
}
struct ScanGroup: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var rooms: [Room] = []
    var merged = false
    var modelFile: String?
    var manual: Bool?
}
struct PropertyProject: Codable, Identifiable {
    var id = UUID()
    var homeowner: String
    var address: String
    var updated = Date()
    var groups: [ScanGroup] = []
    var reportBrand: String?
    var scope: String?
}
enum Units {
    static let feetPerMeter = 3.280839895013123
    static func feet(_ meters: Double) -> Double { meters * feetPerMeter }
    static func squareFeet(_ meters: Double) -> Double { meters * feetPerMeter * feetPerMeter }
    static func dimension(_ meters: Double) -> String {
        let inches = Int((max(0, meters) * feetPerMeter * 12).rounded())
        return "\(inches / 12)′ \(inches % 12)″"
    }
}
enum Geometry {
    static func area(_ points: [Point]) -> Double {
        guard points.count >= 3 else { return 0 }
        return abs(points.indices.reduce(0) { sum, i in
            let a = points[i], b = points[(i+1) % points.count]
            return sum + a.x*b.y - b.x*a.y
        }) / 2
    }
    // Union of clipped rectangles: overlapping doors/windows never deduct twice.
    static func openingArea(_ wall: Wall, below height: Double) -> Double {
        let top = min(max(0, height), wall.height)
        let rects = wall.openings.map { o in
            (max(0, o.offset-o.width/2), min(wall.length, o.offset+o.width/2),
             max(0, o.bottom), min(top, o.bottom+o.height))
        }.filter { $0.1 > $0.0 && $0.3 > $0.2 }
        let xs = Array(Set(rects.flatMap { [$0.0, $0.1] })).sorted()
        guard xs.count > 1 else { return 0 }
        return (0..<xs.count-1).reduce(0) { sum, i in
            let mid = (xs[i]+xs[i+1])/2
            let spans = rects.filter { $0.0 <= mid && $0.1 >= mid }.map { ($0.2,$0.3) }
            return sum + (xs[i+1]-xs[i]) * unionLength(spans)
        }
    }
    static func unionLength(_ spans: [(Double, Double)]) -> Double {
        let sorted = spans.filter { $0.1 > $0.0 }.sorted { $0.0 < $1.0 }
        var end = -Double.infinity, total = 0.0
        for span in sorted { total += max(0, span.1-max(end,span.0)); end = max(end,span.1) }
        return total
    }
}
struct Quantities {
    var floor: Double = 0
    var ceiling: Double = 0 // horizontal projected floor area, explicitly an assumption
    var grossWall: Double = 0
    var netWall: Double = 0
    var baseboard: Double = 0
    var flood2: Double = 0
    var flood4: Double = 0
    init(_ room: Room) {
        floor = room.floorArea; ceiling = floor
        for wall in room.walls {
            grossWall += wall.length * wall.height
            netWall += max(0,wall.length*wall.height-Geometry.openingArea(wall, below: wall.height))
            let spans = wall.openings.filter { $0.bottom <= 0.05 && $0.bottom+$0.height > 0 }
                .map { (max(0,$0.offset-$0.width/2),min(wall.length,$0.offset+$0.width/2)) }
            baseboard += max(0,wall.length-Geometry.unionLength(spans))
            let h2 = min(wall.height,2/Units.feetPerMeter), h4 = min(wall.height,4/Units.feetPerMeter)
            flood2 += max(0,wall.length*h2-Geometry.openingArea(wall,below:h2))
            flood4 += max(0,wall.length*h4-Geometry.openingArea(wall,below:h4))
        }
    }
}
