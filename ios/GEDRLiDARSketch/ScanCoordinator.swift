import SwiftUI
import RoomPlan
import ARKit
import AVFoundation
import SceneKit

@MainActor final class ScanCoordinator: NSObject, ObservableObject, RoomCaptureSessionDelegate {
    enum Phase: Equatable { case idle, scanning, processing, betweenRooms, recovering, merging, complete, blocked }
    @Published var phase: Phase = .idle
    @Published var message = "Scan one room at a time. Keep the camera active while walking to the next room."
    @Published var trackingReady = false
    @Published var wallCount = 0
    @Published var group = ScanGroup()
    @Published var failure: String?
    let arSession = ARSession()
    lazy var capture = RoomCaptureSession(arSession: arSession)
    private let store: ProjectStore
    private let projectID: UUID
    private var rooms: [CapturedRoom] = []
    private var map: ARWorldMap?
    private var timer: Timer?
    private var badSince: Date?
    private var normalSince: Date?
    private var discardResult = false
    @Published private var active = false
    private var pending: CapturedRoom?
    private var recoveryStarted: Date?
    private var observers: [NSObjectProtocol] = []
    init(store: ProjectStore, projectID: UUID) {
        self.store = store; self.projectID = projectID
        super.init()
        capture.delegate = self
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.trackingLost("Scanning was interrupted. Return to a previously scanned area to recover alignment.") }
        })
    }
    func start() async {
        guard phase == .idle else { return }
        guard RoomCaptureSession.isSupported else { phase = .blocked; message = "Native RoomPlan requires a supported LiDAR iPhone or iPad. Scanning is unavailable on the simulator."; return }
        let allowed = await AVCaptureDevice.requestAccess(for: .video)
        guard phase == .idle else { return }
        guard allowed else { phase = .blocked; message = "Allow Camera in Settings → GEDR LiDAR Sketch, then reopen scanning."; return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkTracking() }
        }
        beginRoom()
    }
    func beginRoom() {
        guard phase == .idle || (phase == .betweenRooms && trackingReady) else { return }
        discardResult = false; active = true; wallCount = 0
        phase = .scanning; message = "Move slowly around the room. Capture each wall, corner, door and window."
        capture.run(configuration: RoomCaptureSession.Configuration())
    }
    func finishRoom() {
        guard phase == .scanning, trackingReady else { return }
        phase = .processing; message = "Processing and saving room…"
        // Essential: preserve the same ARSession and its coordinate frame for the next room.
        capture.stop(pauseARSession: false)
    }
    nonisolated func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
        Task { @MainActor in self.wallCount = room.walls.count }
    }
    nonisolated func captureSession(_ session: RoomCaptureSession, didProvide instruction: RoomCaptureSession.Instruction) {
        Task { @MainActor in if self.phase == .scanning { self.message = "Scan guidance: \(instruction)" } }
    }
    nonisolated func captureSession(_ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: Error?) {
        Task { @MainActor in
            self.active = false
            guard !self.discardResult else { return }
            if let error { self.trackingLost("Room capture failed: \(error.localizedDescription)"); return }
            guard self.phase == .processing else {
                self.trackingLost("Capture ended unexpectedly. Recover tracking before scanning again."); return
            }
            do {
                let result = try await RoomBuilder(options: [.beautifyObjects]).capturedRoom(from: data)
                guard !self.discardResult, self.phase == .processing else { return }
                guard !result.walls.isEmpty else { self.phase = .betweenRooms; self.message = "No walls found. Scan this room again."; return }
                self.pending = result
                self.savePendingRoom()
            } catch { self.trackingLost("Room processing failed: \(error.localizedDescription)") }
        }
    }
    func savePendingRoom() {
        guard let result = pending else { return }
        do {
            let folder = try store.folder(projectID)
            let rawURL = folder.appendingPathComponent("\(group.id)-\(result.identifier).json")
            try JSONEncoder().encode(result).write(to: rawURL, options: [.atomic, .completeFileProtection])
            var next = group
            next.rooms.append(RoomAdapter.convert(result, name: "Room \(rooms.count+1)"))
            try store.checkpoint(projectID: projectID, group: next)
            rooms.append(result); group = next; pending = nil; failure = nil
            phase = .betweenRooms; message = "Room saved. Keep the camera pointed at familiar features as you enter the next room."
            arSession.getCurrentWorldMap { [weak self] worldMap, _ in
                Task { @MainActor in
                    guard let self, let worldMap, self.phase == .betweenRooms else { return }
                    self.map = worldMap
                    do {
                        let bytes = try NSKeyedArchiver.archivedData(withRootObject: worldMap, requiringSecureCoding: true)
                        try bytes.write(to: folder.appendingPathComponent("\(self.group.id).worldmap"),options:[.atomic,.completeFileProtection])
                    } catch { self.message += " Recovery map could not be saved; rooms are saved." }
                }
            }
        } catch { phase = .blocked; failure = "Room is still in memory. Save failed: \(error.localizedDescription)" }
    }
    var canRetrySave: Bool { pending != nil }
    private func checkTracking() {
        guard ![Phase.complete,.blocked,.merging].contains(phase) else { return }
        let normal: Bool
        if let frame = arSession.currentFrame, case .normal = frame.camera.trackingState,
           ProcessInfo.processInfo.systemUptime - frame.timestamp < 2 { normal = true } else { normal = false }
        if normal {
            badSince = nil
            if normalSince == nil { normalSince = Date() }
            trackingReady = Date().timeIntervalSince(normalSince!) > 2
            if phase == .recovering, trackingReady {
                recoveryStarted = nil; phase = .betweenRooms
                message = "Tracking recovered in the saved coordinate space. Rescan the interrupted room."
            }
        } else {
            normalSince = nil; trackingReady = false
            if badSince == nil { badSince = Date() }
            if phase != .recovering, Date().timeIntervalSince(badSince!) > 8 {
                trackingLost("Tracking was lost. The unfinished room was discarded to protect alignment.")
            }
        }
        if phase == .recovering, let began = recoveryStarted, Date().timeIntervalSince(began) > 30 {
            phase = .blocked; message = "Relocalization timed out. Retry in a previously scanned area, or close and start a separate scan group. Saved rooms remain intact."
        }
    }
    private func trackingLost(_ reason: String) {
        guard [.scanning,.betweenRooms,.processing,.recovering].contains(phase) else { return }
        discardResult = true; trackingReady = false; normalSince = nil
        if active { capture.stop(pauseARSession: false) }
        phase = .blocked; message = reason
    }
    var canRecover: Bool { map != nil && pending == nil && !active && timer?.isValid == true }
    func recover() {
        guard canRecover, let map else { return }
        let config = ARWorldTrackingConfiguration()
        config.initialWorldMap = map
        config.planeDetection = [.horizontal,.vertical]
        phase = .recovering; recoveryStarted = Date(); normalSince = nil; badSince = nil
        message = "Point at the previously saved room. Waiting for ARKit to relocalize…"
        arSession.run(config, options: [.resetTracking,.removeExistingAnchors])
    }
    func merge() async {
        guard phase == .betweenRooms, !rooms.isEmpty, trackingReady else { return }
        phase = .merging; arSession.pause(); timer?.invalidate()
        do {
            let structure = try await StructureBuilder(options: [.beautifyObjects]).capturedStructure(from: rooms)
            let folder = try store.folder(projectID)
            let filename = "Structure-\(group.id).usdz"
            try structure.export(to: folder.appendingPathComponent(filename), exportOptions: .parametric)
            try JSONEncoder().encode(structure).write(to: folder.appendingPathComponent("\(group.id)-structure.json"),options:[.atomic,.completeFileProtection])
            var next = group
            next.rooms = structure.rooms.enumerated().map { index, raw in
                RoomAdapter.convert(raw,name:group.rooms.first(where: { $0.id == raw.identifier })?.name ?? "Room \(index+1)")
            }
            next.merged = true; next.modelFile = filename
            try store.checkpoint(projectID:projectID,group:next)
            group = next; phase = .complete; message = "Connected structure saved. Review dimensions before estimating."
        } catch {
            phase = .blocked; failure = "Merge/export failed; individual rooms remain saved. \(error.localizedDescription)"
        }
    }
    func close() {
        discardResult = true; phase = .complete
        if active { capture.stop(pauseARSession:true) }
        arSession.pause(); timer?.invalidate(); timer = nil
        observers.forEach { NotificationCenter.default.removeObserver($0) }; observers.removeAll()
    }
}

struct ScanCamera: UIViewRepresentable {
    let session: ARSession
    func makeUIView(context: Context) -> ARSCNView {
        let view = ARSCNView(frame: .zero)
        view.session = session
        view.automaticallyUpdatesLighting = true
        return view
    }
    func updateUIView(_ uiView: ARSCNView, context: Context) {}
}

struct ScannerScreen: View {
    @StateObject var scanner: ScanCoordinator
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClose = false
    var body: some View {
        VStack(spacing: 14) {
            HStack { Text("CONTINUOUS CAPTURE").font(.caption.bold()); Spacer(); Text("\(scanner.group.rooms.count) saved") }
            ScanCamera(session: scanner.arSession).clipShape(RoundedRectangle(cornerRadius:18))
                .overlay(alignment:.topLeading) {
                    Label(scanner.trackingReady ? "Tracking stable" : "Tracking not ready",systemImage:scanner.trackingReady ? "checkmark.circle.fill" : "viewfinder")
                        .padding(10).background(.ultraThinMaterial,in:Capsule()).padding()
                }
            Text(scanner.message).font(.callout).frame(maxWidth:.infinity,alignment:.leading)
            if let failure = scanner.failure { Text(failure).foregroundStyle(.red).font(.caption) }
            if scanner.phase == .scanning {
                Text("\(scanner.wallCount) walls detected").font(.caption)
                Button("Finish Room") { scanner.finishRoom() }.buttonStyle(.borderedProminent).disabled(!scanner.trackingReady)
            }
            if scanner.phase == .betweenRooms {
                Button("Scan Next Room") { scanner.beginRoom() }.buttonStyle(.borderedProminent).disabled(!scanner.trackingReady)
                Button("Finish & Connect Rooms") { Task { await scanner.merge() } }.disabled(scanner.group.rooms.isEmpty || !scanner.trackingReady)
            }
            if [.processing,.merging,.recovering].contains(scanner.phase) { ProgressView() }
            if scanner.phase == .blocked {
                if scanner.canRetrySave { Button("Retry Save") { scanner.savePendingRoom() } }
                if scanner.canRecover { Button("Recover Tracking") { scanner.recover() } }
                Text("Previously saved rooms are safe. Closing ends this coordinate session; future scans use a separate group.").font(.caption)
            }
            if scanner.phase == .complete { Button("Review Project") { dismiss() }.buttonStyle(.borderedProminent) }
        }.padding().background(Color.canvas).navigationTitle("Scan Property")
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Close") { confirmClose = true } } }
            .confirmationDialog("Close scanning? Saved rooms remain; unfinished capture will be discarded.",isPresented:$confirmClose,titleVisibility:.visible) {
                Button("Close Scan",role:.destructive) { scanner.close(); dismiss() }
            }
            .interactiveDismissDisabled().task { await scanner.start() }.onDisappear { scanner.close() }
    }
}
