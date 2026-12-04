import Foundation
import UIKit

struct ProjectMeta: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var created: Date
    var modified: Date
    var universeId: Int64?
    var placeId: Int64?
    var lastPublishedVersion: Int?
    var lastPublished: Date?
    var archived: Bool = false
    var imported: Bool = false

    var isLinked: Bool { universeId != nil && placeId != nil }
    var statusLabel: String {
        if lastPublished != nil { return "Published" }
        if isLinked { return "Linked" }
        return imported ? "Local File" : "Private"
    }
}

@MainActor
final class ProjectStore: ObservableObject {
    @Published private(set) var projects: [ProjectMeta] = []

    private let fm = FileManager.default
    let root: URL

    init() {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        root = docs.appendingPathComponent("Projects", isDirectory: true)
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        reload()
    }

    var active: [ProjectMeta] { projects.filter { !$0.archived } }
    var archived: [ProjectMeta] { projects.filter { $0.archived } }

    func folder(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }
    func placeURL(_ id: UUID) -> URL { folder(id).appendingPathComponent("place.rbxlx") }
    func thumbnailURL(_ id: UUID) -> URL { folder(id).appendingPathComponent("thumbnail.png") }
    private func metaURL(_ id: UUID) -> URL { folder(id).appendingPathComponent("meta.json") }

    func reload() {
        let dirs = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        projects = dirs.compactMap { dir in
            guard let d = try? Data(contentsOf: dir.appendingPathComponent("meta.json")) else { return nil }
            return try? dec.decode(ProjectMeta.self, from: d)
        }.sorted { $0.modified > $1.modified }
    }

    private func writeMeta(_ m: ProjectMeta) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? enc.encode(m) { try? d.write(to: metaURL(m.id), options: .atomic) }
    }

    func update(_ m: ProjectMeta) {
        writeMeta(m)
        if let i = projects.firstIndex(where: { $0.id == m.id }) { projects[i] = m } else { projects.insert(m, at: 0) }
        projects.sort { $0.modified > $1.modified }
    }

    func meta(_ id: UUID) -> ProjectMeta? { projects.first { $0.id == id } }

    @discardableResult
    func create(name: String, template: PlaceTemplate) -> ProjectMeta {
        create(name: name, game: template.build(), imported: false)
    }

    @discardableResult
    func create(name: String, game: Instance, imported: Bool) -> ProjectMeta {
        let now = Date()
        let m = ProjectMeta(id: UUID(), name: name, created: now, modified: now, imported: imported)
        try? fm.createDirectory(at: folder(m.id), withIntermediateDirectories: true)
        try? RBXLXWriter.write(game).write(to: placeURL(m.id), options: .atomic)
        update(m)
        return m
    }

    func load(_ id: UUID) throws -> Instance {
        try RBXLXReader.read(Data(contentsOf: placeURL(id)))
    }

    func save(_ id: UUID, game: Instance, thumbnail: UIImage?) {
        guard var m = meta(id) else { return }
        try? RBXLXWriter.write(game).write(to: placeURL(id), options: .atomic)
        if let t = thumbnail, let png = t.pngData() { try? png.write(to: thumbnailURL(id), options: .atomic) }
        m.modified = Date()
        update(m)
    }

    func thumbnail(_ id: UUID) -> UIImage? { UIImage(contentsOfFile: thumbnailURL(id).path) }

    func rename(_ id: UUID, to name: String) {
        guard var m = meta(id) else { return }
        m.name = name
        update(m)
    }

    func setArchived(_ id: UUID, _ archived: Bool) {
        guard var m = meta(id) else { return }
        m.archived = archived
        update(m)
    }

    func duplicate(_ id: UUID) {
        guard let src = meta(id), let game = try? load(id) else { return }
        let copy = create(name: src.name + " (copy)", game: game, imported: src.imported)
        if let t = thumbnail(id)?.pngData() { try? t.write(to: thumbnailURL(copy.id)) }
    }

    func delete(_ id: UUID) {
        try? fm.removeItem(at: folder(id))
        projects.removeAll { $0.id == id }
    }

    func importFile(_ url: URL) throws -> ProjectMeta {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let game = try RBXLXReader.read(data)
        let name = url.deletingPathExtension().lastPathComponent
        return create(name: name, game: game, imported: true)
    }

    func exportURL(_ id: UUID) -> URL? {
        guard let m = meta(id) else { return nil }
        let safe = m.name.replacingOccurrences(of: "/", with: "-")
        let dest = fm.temporaryDirectory.appendingPathComponent("\(safe).rbxlx")
        try? fm.removeItem(at: dest)
        do { try fm.copyItem(at: placeURL(id), to: dest); return dest } catch { return nil }
    }
}
