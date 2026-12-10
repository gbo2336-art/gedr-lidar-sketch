import SwiftUI
import QuickLook
import UniformTypeIdentifiers

extension Color {
    static let navy = Color(red:0.07,green:0.16,blue:0.28)
    static let canvas = Color(red:0.95,green:0.96,blue:0.98)
}
@main struct GEDRLiDARSketchApp: App {
    @StateObject private var store = ProjectStore()
    var body: some Scene {
        WindowGroup { ProjectList().environmentObject(store).tint(.navy).preferredColorScheme(.light) }
    }
}
struct ProjectList: View {
    @EnvironmentObject private var store:ProjectStore
    @State private var newProject = false
    @State private var importing = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment:.leading,spacing:10) {
                        Image(systemName:"viewfinder").font(.largeTitle)
                        Text("GEDR LiDAR Sketch").font(.title2.bold())
                        Text("PROPERTY MEASUREMENTS").font(.caption).tracking(2)
                        Text("Native room capture. Connected plans. General contracting.").font(.subheadline)
                    }.padding(.vertical,20).foregroundStyle(.white)
                }.listRowBackground(Color.navy)
                Section("Homeowner projects") {
                    if store.projects.isEmpty { Text("Create a project to begin scanning.").foregroundStyle(.secondary) }
                    ForEach(store.projects) { project in
                        NavigationLink(value:project.id) {
                            VStack(alignment:.leading,spacing:4) {
                                Text(project.homeowner).font(.headline)
                                Text(project.address).font(.subheadline).foregroundStyle(.secondary)
                                Text("\(project.groups.flatMap(\.rooms).count) rooms · \(project.updated.formatted(date:.abbreviated,time:.omitted))").font(.caption)
                            }.padding(.vertical,5)
                        }
                    }
                }
                if let error = store.error { Section { Text(error).foregroundStyle(.red) } }
                Section { Button("Restore Project Backup") { importing = true }.disabled(!store.writable) }
            }.navigationTitle("GEDR").navigationDestination(for:UUID.self) { ProjectDetail(id:$0) }
                .toolbar { Button { newProject = true } label: { Label("New Property",systemImage:"plus") }.disabled(!store.writable) }
                .sheet(isPresented:$newProject) { NewProject() }.scrollContentBackground(.hidden).background(Color.canvas)
                .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
                    do { try store.restoreBackup(from:result.get()) } catch { store.error = error.localizedDescription }
                }
        }
    }
}
struct NewProject: View {
    @EnvironmentObject private var store:ProjectStore
    @Environment(\.dismiss) private var dismiss
    @State private var homeowner = ""
    @State private var address = ""
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                TextField("Homeowner / project name",text:$homeowner)
                TextField("Property address",text:$address)
                if let error { Text(error).foregroundStyle(.red) }
            }.navigationTitle("New Property").toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Create") {
                        do { try store.save(PropertyProject(homeowner:homeowner.trimmingCharacters(in:.whitespacesAndNewlines),address:address)); dismiss() }
                        catch { self.error = error.localizedDescription }
                    }.disabled(homeowner.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
struct ProjectDetail: View {
    let id: UUID
    @EnvironmentObject private var store:ProjectStore
    @State private var scanning = false
    @State private var share = false
    @State private var urls:[URL] = []
    @State private var modelURL: URL?
    @State private var editing: RoomEditSelection?
    @State private var contractorEditing: RoomEditSelection?
    @State private var manualRoom = false
    @State private var projectSettings = false
    @State private var merging = false
    @State private var error:String?
    var project:PropertyProject? { store.projects.first { $0.id == id } }
    var body: some View {
        List {
            if let project {
                Section {
                    Text(project.homeowner).font(.title2.bold())
                    Text(project.address).foregroundStyle(.secondary)
                    Button { scanning = true } label: { Label("Start Native Scan",systemImage:"viewfinder") }.buttonStyle(.borderedProminent)
                    Button("Add Manual Room") { manualRoom = true }
                    Button("Project Details & Report Heading") { projectSettings = true }
                    Text("Keep scanning open between rooms to connect them. A new scan starts a separate group.").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(Array(project.groups.enumerated()),id:\.element.id) { groupIndex, group in
                    Section("Group \(groupIndex+1) · \(group.manual == true ? "Manual room" : (group.merged ? "Connected" : "Saved rooms"))") {
                        if !group.merged && group.manual != true {
                            Button(merging ? "Connecting…" : "Connect Saved Rooms") {
                                merging = true
                                Task {
                                    do { try await store.mergeSavedGroup(projectID:id,groupID:group.id) }
                                    catch { self.error = error.localizedDescription }
                                    merging = false
                                }
                            }.disabled(merging)
                        }
                        ForEach(Array(Set(group.rooms.map(\.story))).sorted(),id:\.self) { level in
                            Text("Level \(level)").font(.caption.bold())
                            GeometryReader { geo in
                                Image(uiImage:PlanDrawing.image(rooms:group.rooms.filter { $0.story == level },size:CGSize(width:max(geo.size.width,100),height:280))).resizable().scaledToFit()
                            }.frame(height:280).accessibilityLabel("Dimensioned floor plan, level \(level)")
                        }
                        Text("Blue: windows · Orange: doors/openings").font(.caption2)
                        ForEach(group.rooms) { room in
                            Button { editing = RoomEditSelection(groupID:group.id,room:room) } label: {
                                VStack(alignment:.leading,spacing:5) {
                                    HStack { Text(room.name).font(.headline); Spacer(); Image(systemName:"pencil") }
                                    Text("\(String(format:"%.1f",Units.squareFeet(room.floorArea))) sq ft · \(room.walls.count) walls\(room.edited ? " · Edited" : "")").font(.caption)
                                    if !room.warnings.isEmpty { Label("Measurements need review",systemImage:"exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                                }
                            }
                            Button("\(room.name) · Contractor Workspace") { contractorEditing = RoomEditSelection(groupID:group.id,room:room) }
                        }
                        if let file = group.modelFile {
                            Button("View Original 3D Capture") {
                                do { modelURL = try store.folder(id).appendingPathComponent(file) } catch { self.error = error.localizedDescription }
                            }
                            Text("Plan edits change quantities and 2D geometry. The native 3D capture remains the original scan.").font(.caption)
                        }
                    }
                }
                Section {
                    Button { do { urls = try Reports.export(project); share = true } catch { self.error = error.localizedDescription } }
                        label: { Label("Share PDF & CSV Report",systemImage:"square.and.arrow.up") }.disabled(project.groups.flatMap(\.rooms).isEmpty)
                    Text(Reports.assumptions).font(.caption).foregroundStyle(.secondary)
                    Button("Share Full Project Backup") {
                        do { urls = [try store.exportBackup(project)]; share = true } catch { self.error = error.localizedDescription }
                    }
                    Text("Backups include photos, notes and original captures. Keep a copy in Files or another location you choose. No automatic upload or subscription.").font(.caption)
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
        }.disabled(merging).navigationTitle("Property").scrollContentBackground(.hidden).background(Color.canvas)
            .fullScreenCover(isPresented:$scanning) { NavigationStack { ScannerScreen(scanner:ScanCoordinator(store:store,projectID:id)) } }
            .sheet(isPresented:$share) { ShareFiles(urls:urls) }
            .quickLookPreview($modelURL)
            .sheet(isPresented:$manualRoom) {
                ManualRoomView { room in
                    guard var p = project else { throw CocoaError(.fileNoSuchFile) }
                    p.groups.append(ScanGroup(rooms:[room],manual:true)); try store.save(p)
                }
            }
            .sheet(isPresented:$projectSettings) {
                if let project { ProjectSettings(project:project) { try store.save($0) } }
            }
            .sheet(item:$contractorEditing) { selection in
                ContractorWorkspace(room:selection.room) { updated in try saveRoom(updated,groupID:selection.groupID) }
            }
            .sheet(item:$editing) { selection in
                RoomEditor(room:selection.room) { updated in
                    guard var p = project, let g = p.groups.firstIndex(where: { $0.id == selection.groupID }),
                          let r = p.groups[g].rooms.firstIndex(where: { $0.id == updated.id }) else { throw CocoaError(.fileNoSuchFile) }
                    p.groups[g].rooms[r] = updated; try store.save(p)
                }
            }
    }
    private func saveRoom(_ room:Room,groupID:UUID) throws {
        guard var p = project, let g = p.groups.firstIndex(where:{ $0.id == groupID }),
              let r = p.groups[g].rooms.firstIndex(where:{ $0.id == room.id }) else { throw CocoaError(.fileNoSuchFile) }
        p.groups[g].rooms[r] = room; try store.save(p)
    }
}
struct RoomEditSelection: Identifiable { var id:UUID { room.id }; var groupID:UUID; var room:Room }
struct RoomEditor: View {
    @State var room: Room
    var save: (Room) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var width = 0.0
    @State private var depth = 0.0
    @State private var height = 0.0
    @State private var error:String?
    var body: some View {
        NavigationStack {
            Form {
                Section("Room") { TextField("Room name",text:$room.name); Stepper("Level \(room.story)",value:$room.story,in:-5...100) }
                Section("Edit plan extents · decimal feet") {
                    field("Width",value:$width); field("Depth",value:$depth); field("Wall height",value:$height)
                    Text("Resizes this room about its minimum X/Y corner, scaling its footprint, walls and openings. Recheck shared-wall alignment after edits. Enter 10.5 for 10′ 6″.").font(.caption)
                    Button("Apply Dimensions") {
                        _ = applyDimensions()
                    }
                }
                Section("Quantities") {
                    ForEach(Reports.metrics(room),id:\.0) { name,value,unit in LabeledContent(name,value:"\(String(format:"%.1f",value)) \(unit)") }
                }
                ForEach($room.walls) { $wall in
                    Section("Wall · \(Units.dimension(wall.length))") {
                        ForEach($wall.openings) { $opening in
                            Text(opening.kind).font(.headline)
                            feetField("Width (ft)",meters:$opening.width)
                            feetField("Height (ft)",meters:$opening.height)
                            feetField("Sill (ft)",meters:$opening.bottom)
                            feetField("Centre from wall start (ft)",meters:$opening.offset)
                        }
                        if wall.openings.isEmpty { Text("No openings captured").foregroundStyle(.secondary) }
                    }
                }
                Section("Review notes") { ForEach(room.warnings,id:\.self) { Text($0) }; Text(Reports.assumptions) }.font(.caption)
                if let error { Text(error).foregroundStyle(.red) }
            }.navigationTitle("Edit & Measure").toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Save") {
                        guard applyDimensions() else { return }
                        guard !room.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                              room.walls.allSatisfy({ wall in wall.openings.allSatisfy { o in
                                  [o.width,o.height,o.bottom,o.offset].allSatisfy(\.isFinite) && o.width > 0 && o.height > 0 && o.bottom >= 0 && o.offset >= 0 && o.offset <= wall.length
                              } }) else { error = "Check room name and opening dimensions."; return }
                        do { room.edited = true; room.clearVerification(); try save(room); dismiss() } catch { self.error = error.localizedDescription }
                    }
                }
            }.onAppear {
                width = Units.feet((room.points.map(\.x).max() ?? 0)-(room.points.map(\.x).min() ?? 0))
                depth = Units.feet((room.points.map(\.y).max() ?? 0)-(room.points.map(\.y).min() ?? 0))
                height = Units.feet(room.walls.map(\.height).max() ?? 0)
            }
        }
    }
    func field(_ label:String,value:Binding<Double>) -> some View {
        HStack { Text(label); Spacer(); TextField(label,value:value,format:.number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
    }
    func feetField(_ label:String,meters:Binding<Double>) -> some View {
        field(label,value:Binding(get:{ Units.feet(meters.wrappedValue) },set:{ meters.wrappedValue = $0/Units.feetPerMeter }))
    }
    private func applyDimensions() -> Bool {
        let originalWidth = Units.feet((room.points.map(\.x).max() ?? 0)-(room.points.map(\.x).min() ?? 0))
        let originalDepth = Units.feet((room.points.map(\.y).max() ?? 0)-(room.points.map(\.y).min() ?? 0))
        let originalHeight = Units.feet(room.walls.map(\.height).max() ?? 0)
        guard [width,depth,height].allSatisfy(\.isFinite) else { error = "Enter finite dimensions."; return false }
        if abs(width-originalWidth)<0.000001 && abs(depth-originalDepth)<0.000001 && abs(height-originalHeight)<0.000001 { return true }
        guard [width,depth,height].allSatisfy({ $0 > 0 && $0 < 1000 }), originalWidth > 0, originalDepth > 0 else {
            error = "Enter positive dimensions below 1,000 feet. A complete footprint is required for resizing."; return false
        }
        room.resize(width:width/Units.feetPerMeter,depth:depth/Units.feetPerMeter,height:height/Units.feetPerMeter)
        error = nil; return true
    }
}
