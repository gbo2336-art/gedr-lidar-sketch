import XCTest
@testable import SketchCore

final class QuantitiesTests: XCTestCase {
    func testConcaveFootprintAndTranslation() {
        let p = [Point(x:0,y:0),Point(x:4,y:0),Point(x:4,y:1),Point(x:1,y:1),Point(x:1,y:4),Point(x:0,y:4)]
        XCTAssertEqual(Geometry.area(p),7,accuracy:1e-8)
        XCTAssertEqual(Geometry.area(Array(p.reversed())),7,accuracy:1e-8)
        XCTAssertEqual(Geometry.area(p.map { Point(x:$0.x+100,y:$0.y-20) }),7,accuracy:1e-8)
    }
    func testOverlappingOpeningsDoNotDoubleDeduct() {
        let door = Aperture(id:UUID(),kind:"Door",offset:2,width:1,bottom:0,height:2)
        let wall = Wall(id:UUID(),start:Point(x:0,y:0),end:Point(x:4,y:0),height:2.4,openings:[door,door])
        let q = Quantities(Room(id:UUID(),name:"Test",story:0,walls:[wall],floors:[]))
        XCTAssertEqual(q.grossWall,9.6,accuracy:1e-8)
        XCTAssertEqual(q.netWall,7.6,accuracy:1e-8)
        XCTAssertEqual(q.baseboard,3,accuracy:1e-8)
        XCTAssertEqual(q.flood2,3*0.6096,accuracy:1e-8)
        XCTAssertEqual(q.flood4,3*1.2192,accuracy:1e-8)
    }
    func testWindowSillAndClipping() {
        let window = Aperture(id:UUID(),kind:"Window",offset:2,width:1,bottom:1,height:2)
        let wall = Wall(id:UUID(),start:Point(x:0,y:0),end:Point(x:4,y:0),height:2,openings:[window])
        let q = Quantities(Room(id:UUID(),name:"Test",story:0,walls:[wall],floors:[]))
        XCTAssertEqual(q.netWall,7,accuracy:1e-8)
        XCTAssertEqual(q.baseboard,4,accuracy:1e-8)
        XCTAssertEqual(q.flood2,4*0.6096,accuracy:1e-8)
        XCTAssertEqual(q.flood4,4*1.2192-0.2192,accuracy:1e-8)
    }
    func testShortWallsAndOutsideOpeningsNeverGoNegative() {
        let door = Aperture(id:UUID(),kind:"Door",offset:0,width:10,bottom:-1,height:10)
        let wall = Wall(id:UUID(),start:Point(x:0,y:0),end:Point(x:1,y:0),height:0.3,openings:[door])
        let q = Quantities(Room(id:UUID(),name:"Test",story:0,walls:[wall],floors:[]))
        XCTAssertEqual(q.netWall,0); XCTAssertEqual(q.flood4,0); XCTAssertEqual(q.baseboard,0)
    }
    func testImperialRoundingAndRoomEdits() throws {
        XCTAssertEqual(Units.dimension(11.999/12/Units.feetPerMeter),"1′ 0″")
        let polygon = [Point(x:0,y:0),Point(x:4,y:0),Point(x:4,y:3),Point(x:0,y:3)]
        var room = Room(id:UUID(),name:"Test",story:0,walls:[Wall(id:UUID(),start:polygon[0],end:polygon[1],height:2)],floors:[polygon])
        room.resize(width:8,depth:6,height:3)
        XCTAssertEqual(room.floorArea,48,accuracy:1e-8)
        XCTAssertEqual(room.walls[0].length,8,accuracy:1e-8)
        XCTAssertTrue(room.edited)
        let data = try JSONEncoder().encode(room)
        XCTAssertEqual(try JSONDecoder().decode(Room.self,from:data).floorArea,48)
        room.resize(width:Double.nan,depth:2,height:3)
        XCTAssertEqual(room.floorArea,48)
    }
}
