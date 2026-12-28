import UIKit
import ImageIO

enum PrivateFiles {
    static func prepare(_ directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var directory = directory
        var policy = URLResourceValues()
        policy.isExcludedFromBackup = true
        try directory.setResourceValues(policy)
    }
}

@MainActor
final class ColorBook {
    static let shared = ColorBook()
    private(set) var walks: [Walk] = []
    private(set) var failed = false
    private(set) var owner = "guest"
    private var folder: URL {
        URL.applicationSupportDirectory.appending(path: "Walks-v1").appending(path: owner)
    }
    private var index: URL { folder.appending(path: "book.json") }
    private let previews = NSCache<NSString, UIImage>()

    init() {
        previews.totalCostLimit = 32 * 1024 * 1024
        open(nil)
    }

    func open(_ account: UUID?) {
        owner = account?.uuidString ?? "guest"
        if FileManager.default.fileExists(atPath: folder.path) {
            try? PrivateFiles.prepare(folder)
        }
        walks = []
        previews.removeAllObjects()
        failed = false
        guard FileManager.default.fileExists(atPath: index.path) else { return }
        do { walks = try JSONDecoder().decode([Walk].self, from: Data(contentsOf: index)) }
        catch { failed = true }
    }

    func current() -> Walk {
        let q = ColorQuest.today()
        return walks.first { !$0.isFree && $0.quest.day == q.day } ?? Walk(quest: q)
    }

    func freeWalk(for shade: Shade, clue: String? = nil) -> Walk {
        if let current = walks.first(where: { $0.isFree && !$0.complete && $0.quest.target == shade }) {
            return current
        }
        let goal = ColorQuest.custom(shade)
        let quest = ColorQuest(day: goal.day, name: goal.name, target: shade, clue: clue ?? goal.clue)
        return Walk(quest: quest, free: true)
    }

    func file(_ find: Find) -> URL { folder.appending(path: find.id.uuidString + ".jpg") }

    func preview(_ find: Find, pixels: Int = 480) -> UIImage? {
        let key = "\(find.id)-\(pixels)" as NSString
        if let stored = previews.object(forKey: key) { return stored }
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                                       kCGImageSourceThumbnailMaxPixelSize:pixels]
        guard let source = CGImageSourceCreateWithURL(file(find) as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let value = UIImage(cgImage: image)
        previews.setObject(value, forKey: key, cost: image.bytesPerRow * image.height)
        return value
    }

    private func commit(_ next: [Walk]) throws {
        guard !failed else { throw WalkError.unavailable }
        try PrivateFiles.prepare(folder)
        try JSONEncoder().encode(next).write(to: index, options: [.atomic, .completeFileProtection])
        walks = next
    }

    func add(_ source: ColorSample, at point: CGPoint, to walk: Walk) throws -> Walk {
        let stored = walks.first {
            $0.id == walk.id || (!walk.isFree && !$0.isFree && $0.quest.day == walk.quest.day)
        }
        guard stored != nil || walk.finds.isEmpty else { throw WalkError.missing }
        var updated = stored ?? walk
        guard !updated.complete else { throw WalkError.full }
        guard !updated.finds.contains(where: { $0.digest == source.digest }) else { throw WalkError.duplicate }
        guard let shade = source.sample(at: point) else { throw WalkError.invalid }
        let entry = Find(id: UUID(), digest: source.digest, shade: shade, x: point.x, y: point.y)
        try PrivateFiles.prepare(folder)
        let url = file(entry)
        try source.jpeg.write(to: url, options: [.atomic, .completeFileProtection])
        updated.finds.append(entry)
        do {
            try commit(([updated] + walks.filter { $0.id != updated.id }).sorted { $0.quest.day > $1.quest.day })
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        return updated
    }

    enum SubmissionState { case sending, received, absent }

    func recordSubmission(_ post: UUID, state: SubmissionState, for walk: Walk, owner account: UUID) throws {
        guard account.uuidString == owner, let i = walks.firstIndex(where: { $0.id == walk.id }),
              walks[i].pendingPostID == nil || walks[i].pendingPostID == post else {
            throw WalkError.missing
        }
        var next = walks
        switch state {
        case .sending:
            guard walks[i].complete, walks[i].finds.map(\.id) == walk.finds.map(\.id) else { throw WalkError.missing }
            next[i].pendingPostID = post
        case .received:
            next[i].lastPostID = post
            next[i].pendingPostID = nil
        case .absent:
            guard walks[i].pendingPostID == post else { return }
            next[i].pendingPostID = nil
        }
        try commit(next)
    }

    func rename(_ walk: Walk, city: String) throws {
        guard let i = walks.firstIndex(where: { $0.id == walk.id }) else { throw WalkError.missing }
        var next = walks
        next[i].city = String(city.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
        try commit(next)
    }

    func remove(_ find: Find, from walk: Walk) throws {
        guard let i = walks.firstIndex(where: { $0.id == walk.id }) else { throw WalkError.missing }
        var next = walks
        next[i].finds.removeAll { $0.id == find.id }
        if next[i].finds.isEmpty { next.remove(at: i) }
        try commit(next)
        previews.removeAllObjects()
        if FileManager.default.fileExists(atPath: file(find).path) {
            try FileManager.default.removeItem(at: file(find))
        }
    }

    func eraseAccount() throws {
        guard owner != "guest" else { return }
        if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
        open(nil)
    }
}
