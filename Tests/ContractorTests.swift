import XCTest
@testable import SketchCore

final class ContractorTests: XCTestCase {
    func testInsertAndRemoveCorners() {
        var room = Room.rectangle(name:"Room",widthFeet:10,depthFeet:10,heightFeet:8,story:0)
        let initial = room.floorArea
        XCTAssertTrue(room.insertCorner(after:0))
        XCTAssertEqual(room.walls.count,5)
        XCTAssertEqual(room.floorArea,initial,accuracy:1e-7)
        XCTAssertTrue(room.removeCorner(at:1))
        XCTAssertEqual(room.walls.count,4)
        XCTAssertEqual(room.floorArea,initial,accuracy:1e-7)
        let wall = room.walls[0]
        room.walls[0].openings = [Aperture(id:UUID(),kind:"Door",offset:wall.length/2,width:0.9,bottom:0,height:2)]
        // Locate this edge in the floor loop; a midpoint crossing an opening cannot be split.
        let index = room.floors[0].indices.first { room.floors[0][$0].distance(to:wall.start)<0.01 }!
        XCTAssertFalse(room.insertCorner(after:index))
    }
    func testTakeoffAndSelectedWallCut() {
        var room = Room.rectangle(name:"Kitchen",widthFeet:12,depthFeet:10,heightFeet:8,story:0)
        room.contractor?.wastePercent = 10
        room.contractor?.selectedWallIDs = [room.walls[0].id]
        room.contractor?.customCutFeet = 3
        room.walls[0].openings = [Aperture(id:UUID(),kind:"Door",offset:6/Units.feetPerMeter,width:3/Units.feetPerMeter,bottom:0,height:7/Units.feetPerMeter)]
        let takeoff = MaterialTakeoff(room)
        XCTAssertEqual(takeoff.floorSquareFeet,132,accuracy:1e-7)
        XCTAssertEqual(takeoff.wallSquareFeet,(352-21)*1.1,accuracy:1e-7)
        XCTAssertEqual(takeoff.customCutSquareFeet,27,accuracy:1e-7)
        XCTAssertEqual(takeoff.drywallSheets,16)
        XCTAssertEqual(takeoff.wallPaintGallons,3)
        room.contractor?.selectedWallIDs = []
        XCTAssertEqual(MaterialTakeoff(room).customCutSquareFeet,0)
        room.contractor?.selectedWallIDs = [room.walls[0].id]; room.contractor?.customCutFeet = 100
        XCTAssertEqual(MaterialTakeoff(room).customCutSquareFeet,75,accuracy:1e-7)
    }
    func testFootprintRejectsCrossingAndPreservesOpenings() {
        var room = Room.rectangle(name:"Office",widthFeet:10,depthFeet:10,heightFeet:8,story:0)
        room.contractor?.verifiedBy = "Tester"; room.contractor?.verifiedDate = Date()
        let original = room.floors[0]
        XCTAssertFalse(room.setFootprint([original[0],original[2],original[1],original[3]]))
        XCTAssertEqual(room.floors[0],original)
        room.walls[0].openings = [Aperture(id:UUID(),kind:"Window",offset:1,width:0.6,bottom:1,height:1)]
        XCTAssertTrue(room.setFootprint(original.map { Point(x:$0.x*2,y:$0.y) }))
        XCTAssertEqual(room.walls[0].openings[0].width,1.2,accuracy:1e-7)
        XCTAssertNil(room.contractor?.verifiedDate)
        XCTAssertEqual(Units.squareFeet(room.floorArea),200,accuracy:1e-7)
    }
    func testOldProjectDecodesWithoutNewFields() throws {
        let oldRoom = #"{"id":"00000000-0000-0000-0000-000000000001","name":"Old","story":0,"walls":[],"floors":[],"warnings":[],"edited":false}"#
        let room = try JSONDecoder().decode(Room.self,from:Data(oldRoom.utf8))
        XCTAssertNil(room.contractor)
        XCTAssertEqual(room.name,"Old")
    }
    func testBackupRoundTripAndRejectTraversalOrMissingCapture() throws {
        var room = Room.rectangle(name:"Bedroom",widthFeet:12,depthFeet:10,heightFeet:8,story:1)
        room.contractor?.records = [FieldRecord(kind:"Photo",note:"Finish",photo:Data([1,2,3]))]
        let project = PropertyProject(homeowner:"Client",address:"Address",groups:[ScanGroup(rooms:[room],manual:true)])
        var backup = ProjectBackup(project:project,files:[:])
        try backup.validate()
        let restored = try JSONDecoder().decode(ProjectBackup.self,from:JSONEncoder().encode(backup))
        XCTAssertEqual(restored.project.groups[0].rooms[0].contractor?.records[0].photo,Data([1,2,3]))
        backup.files["../projects.json"] = Data()
        XCTAssertThrowsError(try backup.validate())
        backup.files = [:]; backup.project.groups[0].manual = nil
        XCTAssertThrowsError(try backup.validate())
        backup.project.groups[0].manual = true; backup.version = 99
        XCTAssertThrowsError(try backup.validate())
    }
    func testInvalidRatesAndNonfiniteGeometryRejected() {
        var room = Room.rectangle(name:"Room",widthFeet:10,depthFeet:10,heightFeet:8,story:0)
        XCTAssertTrue(ContractorValidation.valid(room))
        room.contractor?.estimate = [EstimateItem(description:"Paint",quantity:100,unit:"sq ft",materialRate:1,laborRate:2)]
        XCTAssertEqual(room.contractor?.estimate[0].total,300)
        room.contractor?.estimate[0].laborRate = -1
        XCTAssertFalse(ContractorValidation.valid(room))
        room.contractor?.estimate = []; room.walls[0].height = .infinity
        XCTAssertFalse(ContractorValidation.valid(room))
    }
}
