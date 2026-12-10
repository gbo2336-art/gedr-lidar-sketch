import Foundation
import SwiftUI
import RoomPlan

@MainActor final class ProjectStore: ObservableObject {
    @Published var projects: [PropertyProject] = []
    @Published var error: String?
    private(set) var writable = true
    let root: URL
    init() {
        root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GEDRLiDARSketch", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let url = root.appendingPathComponent("projects.json")
            if FileManager.default.fileExists(atPath: url.path) {
                projects = try JSONDecoder().decode([PropertyProject].self, from: Data(contentsOf: url))
            }
        } catch { self.error = "Storage could not be opened: \(error.localizedDescription). Existing files are preserved."; writable = false }
    }
    func save(_ project: PropertyProject) throws {
        guard writable else { throw CocoaError(.fileWriteNoPermission) }
        var updated = project; updated.updated = Date()
        var next = projects
        if let index = next.firstIndex(where: { $0.id == updated.id }) { next[index] = updated }
        else { next.insert(updated, at: 0) }
        try JSONEncoder().encode(next).write(to: root.appendingPathComponent("projects.json"), options: [.atomic, .completeFileProtection])
        projects = next
    }
    func folder(_ id: UUID) throws -> URL {
        let url = root.appendingPathComponent(id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    func checkpoint(projectID: UUID, group: ScanGroup) throws {
        guard var project = projects.first(where: { $0.id == projectID }) else { throw CocoaError(.fileNoSuchFile) }
        if let index = project.groups.firstIndex(where: { $0.id == group.id }) { project.groups[index] = group }
        else { project.groups.append(group) }
        try save(project)
    }
    func mergeSavedGroup(projectID: UUID, groupID: UUID) async throws {
        guard let project = projects.first(where: { $0.id == projectID }),
              let group = project.groups.first(where: { $0.id == groupID }), !group.rooms.isEmpty, group.manual != true else { throw CocoaError(.fileNoSuchFile) }
        let directory = try folder(projectID)
        let raw = try group.rooms.map { room in
            try JSONDecoder().decode(CapturedRoom.self,from:Data(contentsOf:directory.appendingPathComponent("\(groupID)-\(room.id).json")))
        }
        // Only rooms captured in this one uninterrupted/relocalized coordinate group.
        let structure = try await StructureBuilder(options:[.beautifyObjects]).capturedStructure(from:raw)
        let filename = "Structure-\(groupID).usdz"
        try structure.export(to:directory.appendingPathComponent(filename),exportOptions:.parametric)
        try JSONEncoder().encode(structure).write(to:directory.appendingPathComponent("\(groupID)-structure.json"),options:[.atomic,.completeFileProtection])
        var next = group
        next.rooms = structure.rooms.enumerated().map { index, raw in
            if let edited = group.rooms.first(where: { $0.id == raw.identifier && ($0.edited || $0.contractor?.verifiedDate != nil) }) { return edited }
            return RoomAdapter.convert(raw,name:group.rooms.first(where: { $0.id == raw.identifier })?.name ?? "Room \(index+1)")
        }
        next.merged = true; next.modelFile = filename
        try checkpoint(projectID:projectID,group:next)
    }
    func exportBackup(_ project:PropertyProject) throws -> URL {
        let directory = try folder(project.id)
        var files: [String:Data] = [:]
        var total = 0
        for url in try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:[.isRegularFileKey,.fileSizeKey]) {
            let values = try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
            guard values.isRegularFile == true, ProjectBackup.safeFilename(url.lastPathComponent) else { continue }
            total += values.fileSize ?? 0
            guard total<=150_000_000 else { throw BackupFailure.tooLarge }
            files[url.lastPathComponent] = try Data(contentsOf:url)
        }
        let backup = ProjectBackup(project:project,files:files)
        try backup.validate()
        let data = try JSONEncoder().encode(backup)
        guard data.count<=200_000_000 else { throw BackupFailure.tooLarge }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("GEDR-Backup-\(UUID()).json")
        try data.write(to:url,options:[.atomic,.completeFileProtection]); return url
    }
    func restoreBackup(from url:URL) throws {
        guard writable else { throw CocoaError(.fileWriteNoPermission) }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let size = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
        guard size>0 && size<=200_000_000 else { throw BackupFailure.tooLarge }
        let backup = try JSONDecoder().decode(ProjectBackup.self,from:Data(contentsOf:url))
        try backup.validate()
        // Restore as a new project, never overwrite the user's existing project.
        var project = backup.project; project.id = UUID(); project.homeowner += " (restored)"
        let destination = try folder(project.id)
        do {
            for (name,data) in backup.files { try data.write(to:destination.appendingPathComponent(name),options:[.atomic,.completeFileProtection]) }
            try save(project)
        } catch {
            // Only this newly created UUID directory is eligible for cleanup.
            try? FileManager.default.removeItem(at:destination)
            throw error
        }
    }
}
