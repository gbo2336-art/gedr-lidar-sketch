import SwiftUI
import PhotosUI
import SceneKit

struct DecimalField: View {
    let title: String
    @Binding var value: Double
    var body: some View {
        HStack { Text(title); Spacer(); TextField(title,value:$value,format:.number).multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation).frame(maxWidth:130) }
    }
}
struct ProjectSettings: View {
    @State var project: PropertyProject
    var save: (PropertyProject) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                TextField("Client / project name",text:$project.homeowner)
                TextField("Address",text:$project.address)
                TextField("Company heading",text:Binding(get:{ project.reportBrand ?? "GEDR" },set:{ project.reportBrand = $0 }))
                TextField("Project scope",text:Binding(get:{ project.scope ?? "" },set:{ project.scope = $0 }),axis:.vertical)
                if let error { Text(error).foregroundStyle(.red) }
            }.navigationTitle("Project Details").toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) { Button("Save") {
                    guard !project.homeowner.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { error = "Enter a client or project name."; return }
                    do { try save(project); dismiss() } catch { self.error = error.localizedDescription }
                } }
            }
        }
    }
}
struct FeetField: View {
    let title: String
    @Binding var meters: Double
    var body: some View { DecimalField(title:title,value:Binding(get:{ Units.feet(meters) },set:{ meters = $0/Units.feetPerMeter })) }
}
struct ContractorWorkspace: View {
    @State var room: Room
    var save: (Room) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var importingPhoto = false
    private var details: Binding<ContractorRoom> { Binding(get:{ room.contractor ?? ContractorRoom() },set:{ room.contractor = $0 }) }
    var body: some View {
        NavigationStack {
            Form {
                Section("General contracting") {
                    TextField("Room name",text:$room.name)
                    Stepper("Level \(room.story)",value:$room.story,in:-5...100)
                    Text("Save keeps changes on this device. Cancel discards this editing session.").font(.caption)
                }
                Section("Plan & field verification") {
                    NavigationLink("Edit footprint corners") { FootprintEditor(room:$room) }
                    NavigationLink("View current plan in 3D") { EditedModelView(room:room) }
                    TextField("Verified by (name)",text:details.verifiedBy)
                    TextField("Tape/laser checks and tolerances",text:details.measurementNotes,axis:.vertical)
                    Button("Mark dimensions field-verified") {
                        guard !(room.contractor?.verifiedBy.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ?? true) else { error = "Enter the name of the person who checked the dimensions."; return }
                        room.contractor?.verifiedDate = Date()
                    }
                    if let date = room.contractor?.verifiedDate { Text("Verified \(date.formatted())").font(.caption) }
                    Text("Manual sign-off, not an accuracy certification. Geometry edits clear it.").font(.caption)
                }
                inventorySection
                Section("Openings") {
                    ForEach($room.walls) { $wall in
                        NavigationLink("Wall \(room.walls.firstIndex(where:{ $0.id == wall.id }).map { $0+1 } ?? 0) · \(wall.openings.count) openings") {
                            OpeningEditor(wall:$wall).onDisappear { room.clearVerification() }
                        }
                    }
                }
                Section("Materials & optional demolition") {
                    NavigationLink("Material takeoffs & custom cut heights") { TakeoffEditor(room:$room) }
                }
                recordsSection
                estimateSection
                if let error { Text(error).foregroundStyle(.red) }
            }.navigationTitle("Contractor Workspace").toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() }.disabled(importingPhoto) }
                ToolbarItem(placement:.confirmationAction) { Button("Save") { persist() }.disabled(importingPhoto) }
            }.interactiveDismissDisabled()
                .onAppear { if room.contractor == nil { room.contractor = ContractorRoom() } }
                .onChange(of:selectedPhoto) { _, item in
                    guard let item else { return }; importingPhoto = true
                    Task { @MainActor in
                        defer { importingPhoto = false; selectedPhoto = nil }
                        do {
                            guard let data = try await item.loadTransferable(type:Data.self), data.count < 30_000_000,
                                  let photo = UIImage(data:data) else { error = "Use an image smaller than 30 MB."; return }
                            let ratio = min(1,1600/max(photo.size.width,photo.size.height))
                            let size = CGSize(width:photo.size.width*ratio,height:photo.size.height*ratio)
                            let format = UIGraphicsImageRendererFormat(); format.scale = 1
                            let resized = UIGraphicsImageRenderer(size:size,format:format).image { _ in photo.draw(in:CGRect(origin:.zero,size:size)) }
                            guard let jpeg = resized.jpegData(compressionQuality:0.75) else { return }
                            room.contractor?.records.append(FieldRecord(kind:"Photo",photo:jpeg))
                        } catch { self.error = error.localizedDescription }
                    }
                }
        }
    }
    private var inventorySection: some View {
        Section("Fixtures & appliances") {
            Text("Storage detections may be cabinets or other storage. Review every detection; dimensions are approximate bounding boxes, not fabrication sizes. Brands and models are entered manually.").font(.caption)
            ForEach(details.inventory) { $item in
                NavigationLink(item.label.isEmpty ? item.category : item.label) { InventoryEditor(item:$item) }
            }.onDelete { room.contractor?.inventory.remove(atOffsets:$0) }
            Button("Add fixture or appliance") {
                room.contractor?.inventory.append(InventoryItem(category:"Cabinet",label:"New item",width:0.6,depth:0.6,height:0.9,center:room.points.first ?? Point(x:0,y:0)))
            }
        }
    }
    private var recordsSection: some View {
        Section("Scope, photos & field readings") {
            ForEach(details.records) { $record in
                NavigationLink("\(record.kind) · \(record.location.isEmpty ? record.date.formatted(date:.abbreviated,time:.omitted) : record.location)") { RecordEditor(record:$record) }
            }.onDelete { room.contractor?.records.remove(atOffsets:$0) }
            Button("Add note / damage / moisture reading") { room.contractor?.records.append(FieldRecord()) }
            PhotosPicker(selection:$selectedPhoto,matching:.images) { Label(importingPhoto ? "Importing photo…" : "Attach photo from library",systemImage:"photo") }.disabled(importingPhoto)
            Text("You can dictate notes using the keyboard microphone. Take new photos with Camera, then attach them here.").font(.caption)
        }
    }
    private var estimateSection: some View {
        Section("Estimate · your own USD rates") {
            ForEach(details.estimate) { $item in NavigationLink(item.description.isEmpty ? "New estimate item" : item.description) { EstimateEditor(item:$item) } }
                .onDelete { room.contractor?.estimate.remove(atOffsets:$0) }
            Button("Add estimate item") { room.contractor?.estimate.append(EstimateItem()) }
            Button("Add material takeoff quantities") {
                for (name,value,unit) in MaterialTakeoff(room).rows where value>0 {
                    room.contractor?.estimate.append(EstimateItem(trade:"Materials",description:name,quantity:value,unit:unit))
                }
            }
            LabeledContent("Subtotal",value:(room.contractor?.estimate.reduce(0) { $0+$1.total } ?? 0).formatted(.currency(code:"USD")))
            Text("Rates default to zero. Takeoff items are snapshots: update them after dimensions change. Tax, overhead and profit are not included. Review alternative material rows to avoid charging for the same work twice.").font(.caption)
        }
    }
    private func persist() {
        guard ContractorValidation.valid(room) else { error = "Check dimensions, openings, nonnegative quantities/rates, and material settings."; return }
        do { room.edited = true; try save(room); dismiss() } catch { self.error = error.localizedDescription }
    }
}
struct InventoryEditor: View {
    @Binding var item: InventoryItem
    var body: some View {
        Form {
            TextField("Label",text:$item.label); TextField("Category",text:$item.category)
            FeetField(title:"Width (ft)",meters:$item.width); FeetField(title:"Depth (ft)",meters:$item.depth); FeetField(title:"Height (ft)",meters:$item.height)
            FeetField(title:"Plan X (ft)",meters:$item.center.x); FeetField(title:"Plan Y (ft)",meters:$item.center.y)
            DecimalField(title:"Rotation (degrees)",value:Binding(get:{ item.rotation*180 / .pi },set:{ item.rotation = $0 * .pi/180 }))
            Toggle("Manually verified",isOn:$item.verified)
            TextField("Brand, model, condition, scope",text:$item.notes,axis:.vertical)
            Text("Source: \(item.source) · Detection confidence: \(item.confidence)").font(.caption)
        }.navigationTitle("Fixture / Appliance")
    }
}
struct OpeningEditor: View {
    @Binding var wall: Wall
    var body: some View {
        Form {
            Text("Wall length: \(Units.dimension(wall.length))")
            ForEach($wall.openings) { $opening in
                Section {
                    Picker("Type",selection:$opening.kind) { ForEach(["Door","Window","Opening"],id:\.self) { Text($0) } }
                    FeetField(title:"Width (ft)",meters:$opening.width); FeetField(title:"Height (ft)",meters:$opening.height)
                    FeetField(title:"Sill (ft)",meters:$opening.bottom); FeetField(title:"Centre offset (ft)",meters:$opening.offset)
                    Button("Remove opening",role:.destructive) { wall.openings.removeAll { $0.id == opening.id } }
                }
            }
            Button("Add opening") { wall.openings.append(Aperture(id:UUID(),kind:"Door",offset:wall.length/2,width:min(wall.length,0.9),bottom:0,height:min(wall.height,2.03))) }
        }.navigationTitle("Openings")
    }
}
struct TakeoffEditor: View {
    @Binding var room: Room
    private var settings: Binding<ContractorRoom> { Binding(get:{ room.contractor ?? ContractorRoom() },set:{ room.contractor = $0 }) }
    var body: some View {
        Form {
            Section("Material assumptions") {
                DecimalField(title:"Waste (%)",value:settings.wastePercent)
                DecimalField(title:"Drywall sheet (sq ft)",value:settings.drywallSheetSquareFeet)
                DecimalField(title:"Paint coverage (sq ft/gal)",value:settings.paintCoverage)
                Stepper("Paint coats: \(settings.wrappedValue.paintCoats)",value:settings.paintCoats,in:1...10)
                Text("Drywall = net walls + projected ceiling. Paint = walls only. Insulation uses the walls selected below. Select them manually; a scan does not identify insulation needs. Area allowances are not a sheet layout.").font(.caption)
            }
            Section("Selected walls · insulation & optional cuts") {
                DecimalField(title:"Cut height (ft)",value:settings.customCutFeet)
                ForEach(Array(room.walls.enumerated()),id:\.element.id) { index, wall in
                    Toggle("Wall \(index+1)",isOn:Binding(get:{ settings.wrappedValue.selectedWallIDs.contains(wall.id) },set:{ selected in
                        var next = settings.wrappedValue; next.selectedWallIDs.removeAll { $0 == wall.id }
                        if selected { next.selectedWallIDs.append(wall.id) }; settings.wrappedValue = next
                    }))
                }
                Text("Only selected walls contribute. Openings are deducted within the chosen height. No waste is added to cut area.").font(.caption)
            }
            Section("Calculated quantities") {
                ForEach(MaterialTakeoff(room).rows,id:\.0) { name,value,unit in LabeledContent(name,value:"\(String(format:"%.1f",value)) \(unit)") }
            }
        }.navigationTitle("Material Takeoff")
    }
}
struct RecordEditor: View {
    @Binding var record: FieldRecord
    var body: some View {
        Form {
            Picker("Record type",selection:$record.kind) { ForEach(["Scope","Condition","Damage","Moisture","Measurement","Photo"],id:\.self) { Text($0) } }
            DatePicker("Recorded",selection:$record.date)
            TextField("Location / wall / fixture",text:$record.location)
            TextField("Value (if applicable)",text:$record.value); TextField("Unit / meter scale",text:$record.unit)
            TextField("Notes / work required",text:$record.note,axis:.vertical)
            Toggle("Show location marker on plan",isOn:Binding(get:{ record.planPoint != nil },set:{ record.planPoint = $0 ? Point(x:0,y:0) : nil }))
            if record.planPoint != nil {
                FeetField(title:"Marker X (ft)",meters:Binding(get:{ record.planPoint?.x ?? 0 },set:{ record.planPoint?.x = $0 }))
                FeetField(title:"Marker Y (ft)",meters:Binding(get:{ record.planPoint?.y ?? 0 },set:{ record.planPoint?.y = $0 }))
                Text("Coordinates use this scan group's plan origin, matching the footprint corner editor. Markers are manual locations.").font(.caption)
            }
            Text("Moisture readings are manual. Include meter model, material and scale. The phone is not a moisture meter.").font(.caption)
            if let data = record.photo, let image = UIImage(data:data) { Image(uiImage:image).resizable().scaledToFit(); Button("Remove photo",role:.destructive) { record.photo = nil } }
        }.navigationTitle("Field Record")
    }
}
struct EstimateEditor: View {
    @Binding var item: EstimateItem
    var body: some View {
        Form {
            TextField("Trade",text:$item.trade); TextField("Description",text:$item.description,axis:.vertical)
            DecimalField(title:"Quantity",value:$item.quantity); TextField("Unit",text:$item.unit)
            DecimalField(title:"Material $/unit",value:$item.materialRate); DecimalField(title:"Labor $/unit",value:$item.laborRate)
            LabeledContent("Line total",value:item.total.formatted(.currency(code:"USD")))
        }.navigationTitle("Estimate Item")
    }
}
struct ManualRoomView: View {
    var save: (Room) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = "New room"
    @State private var width = 12.0
    @State private var depth = 10.0
    @State private var height = 8.0
    @State private var story = 0
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                TextField("Room name",text:$name)
                DecimalField(title:"Width (ft)",value:$width); DecimalField(title:"Depth (ft)",value:$depth); DecimalField(title:"Height (ft)",value:$height)
                Stepper("Level \(story)",value:$story,in:-5...100)
                Text("Creates a separate manual room. Edit corners for angled footprints. It is not automatically aligned with scanned rooms.").font(.caption)
                if let error { Text(error).foregroundStyle(.red) }
            }.navigationTitle("Draw a Room").toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) { Button("Create") {
                    guard !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,[width,depth,height].allSatisfy({ $0.isFinite && $0>0 && $0<1000 }) else { error = "Enter a name and positive dimensions below 1,000 feet."; return }
                    do { try save(Room.rectangle(name:name,widthFeet:width,depthFeet:depth,heightFeet:height,story:story)); dismiss() } catch { self.error = error.localizedDescription }
                } }
            }
        }
    }
}
struct FootprintEditor: View {
    @Binding var room: Room
    @State private var corners: [Point] = []
    @State private var message = ""
    var body: some View {
        Form {
            Section {
                Text("Edit corners in decimal feet. Requires one floor loop with matching wall edges. Openings scale along walls; review afterward. Fixtures retain their recorded locations.").font(.caption)
                ForEach(corners.indices,id:\.self) { i in
                    FeetField(title:"Corner \(i+1) X",meters:$corners[i].x); FeetField(title:"Corner \(i+1) Y",meters:$corners[i].y)
                    Button("Insert corner after \(i+1)") {
                        guard room.setFootprint(corners), room.insertCorner(after:i) else { message = "Apply valid corners first. The wall midpoint must not cross an opening."; return }
                        corners = room.floors[0]; message = "Corner inserted. Move it to shape the room."
                    }
                    Button("Remove corner \(i+1)",role:.destructive) {
                        guard room.setFootprint(corners), room.removeCorner(at:i) else { message = "Keep at least three corners. Remove openings on adjoining walls before removing a corner."; return }
                        corners = room.floors[0]; message = "Corner removed. Recheck wall selections and height."
                    }
                }
                Button("Apply corners") {
                    message = room.setFootprint(corners) ? "Applied. Review openings and shared walls, then Save the workspace." : "Cannot apply: check crossing edges, short walls, or a scan without matching floor/wall edges."
                }
                Text(message).font(.caption)
            }
            CornerCanvas(points:$corners).frame(height:320)
            Image(uiImage:PlanDrawing.image(rooms:[room],size:CGSize(width:600,height:400))).resizable().scaledToFit()
        }.navigationTitle("Footprint Corners").onAppear { corners = room.floors.first ?? [] }
    }
}
struct CornerCanvas: View {
    @Binding var points: [Point]
    @State private var minX = -1.0
    @State private var minY = -1.0
    @State private var span = 10.0
    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width,geo.size.height)/span
            ZStack(alignment:.topLeading) {
                Color.white
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to:CGPoint(x:(first.x-minX)*scale,y:(first.y-minY)*scale))
                    for p in points.dropFirst() { path.addLine(to:CGPoint(x:(p.x-minX)*scale,y:(p.y-minY)*scale)) }; path.closeSubpath()
                }.stroke(Color.navy,lineWidth:2)
                ForEach(points.indices,id:\.self) { i in
                    Text("\(i+1)").font(.caption.bold()).foregroundStyle(.white).frame(width:32,height:32).background(Color.navy,in:Circle())
                        .position(x:(points[i].x-minX)*scale,y:(points[i].y-minY)*scale)
                        .gesture(DragGesture(coordinateSpace:.named("corners")).onChanged { value in
                            points[i] = Point(x:minX+min(max(value.location.x,0),geo.size.width)/scale,y:minY+min(max(value.location.y,0),geo.size.height)/scale)
                        })
                        .accessibilityLabel("Corner \(i+1); exact coordinates are editable above")
                }
            }.coordinateSpace(name:"corners").clipped()
        }.onAppear {
            minX = (points.map(\.x).min() ?? 0)-1; minY = (points.map(\.y).min() ?? 0)-1
            span = max(3,max((points.map(\.x).max() ?? 0)-minX,(points.map(\.y).max() ?? 0)-minY)+1)
        }.accessibilityLabel("Drag numbered corners, then Apply corners")
    }
}
struct EditedModelView: View {
    let room: Room
    var body: some View {
        VStack {
            SceneView(scene:scene,options:[.allowsCameraControl,.autoenablesDefaultLighting])
            Text("Current plan schematic: translucent solid walls, colored opening markers, and fixture boxes. Openings are not cutouts. Fixtures remain at recorded locations and are shown at floor level. This is not the original capture.").font(.caption).padding()
        }.navigationTitle("Current Plan 3D")
    }
    private var scene: SCNScene {
        let scene = SCNScene(); scene.background.contents = UIColor.white
        func box(_ width:Double,_ height:Double,_ depth:Double,_ x:Double,_ y:Double,_ z:Double,_ rotation:Double,_ color:UIColor) {
            guard [width,height,depth,x,y,z,rotation].allSatisfy(\.isFinite), width>0,height>0,depth>0 else { return }
            let geometry = SCNBox(width:CGFloat(width),height:CGFloat(height),length:CGFloat(depth),chamferRadius:0)
            geometry.firstMaterial?.diffuse.contents = color
            let node = SCNNode(geometry:geometry); node.position = SCNVector3(Float(x),Float(y),Float(z)); node.eulerAngles.y = Float(-rotation)
            scene.rootNode.addChildNode(node)
        }
        for wall in room.walls {
            let angle = atan2(wall.end.y-wall.start.y,wall.end.x-wall.start.x)
            box(wall.length,wall.height,0.06,(wall.start.x+wall.end.x)/2,wall.height/2,(wall.start.y+wall.end.y)/2,angle,UIColor.systemBlue.withAlphaComponent(0.25))
            for o in wall.openings { box(o.width,o.height,0.09,wall.start.x+cos(angle)*o.offset,o.bottom+o.height/2,wall.start.y+sin(angle)*o.offset,angle,o.kind == "Window" ? .systemTeal : .systemOrange) }
        }
        for item in room.contractor?.inventory ?? [] { box(item.width,item.height,item.depth,item.center.x,item.height/2,item.center.y,item.rotation,.lightGray) }
        let p = room.points
        let x = ((p.map(\.x).min() ?? 0)+(p.map(\.x).max() ?? 0))/2, z = ((p.map(\.y).min() ?? 0)+(p.map(\.y).max() ?? 0))/2
        let span = max(5,max((p.map(\.x).max() ?? 0)-(p.map(\.x).min() ?? 0),(p.map(\.y).max() ?? 0)-(p.map(\.y).min() ?? 0)))
        let camera = SCNNode(); camera.camera = SCNCamera(); camera.camera?.zFar = 10000
        camera.position = SCNVector3(Float(x+span),Float(span*1.4),Float(z+span)); camera.look(at:SCNVector3(Float(x),0,Float(z)))
        scene.rootNode.addChildNode(camera); return scene
    }
}
