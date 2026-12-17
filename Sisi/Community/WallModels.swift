import Foundation

struct Photographer: Decodable {
    let id: UUID
    let name: String
    let avatar: String?
    let following, follows, blocked: Bool
}
struct WallCard: Decodable {
    let id, author: UUID
    let city, caption, name, hue, day, status: String
    let colors: [Int]
    let photos: [String]
    let video: String?
    let liked: Bool
    let likes, replies: Int
}
struct WallLine: Decodable, Equatable {
    let id, author: UUID
    let name, body: String
    let created: String?
    var seen: Bool?
}
// Keep the existing two-field JSON representation, including the original
// idempotency key when the same message is retried after a lost response.
struct LetterDraft: Codable {
    let text: String
    let key: UUID
}

struct ThreadUpdate: Decodable {
    let can_send: Bool
    let order, read: [UUID]
    let lines: [WallLine]

    func merged(with existing: [WallLine]) -> [WallLine] {
        var byID = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })
        for line in lines { byID[line.id] = line }
        let seen = Set(read)
        return order.compactMap { id in
            guard var line = byID[id] else { return nil }
            line.seen = seen.contains(id)
            return line
        }
    }
}
struct Conversation: Decodable, Equatable {
    let created: String?
    let user_id: UUID
    let name, body: String
    let unread: Int
}

// PostgreSQL timestamps may include fractional seconds. Old responses
// without a date can still be displayed without inventing a send time.
enum LetterTime {
    static func label(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let date = try? Date(raw, strategy: Date.ISO8601FormatStyle(
            timeZoneSeparator: raw.suffix(6).contains(":") ? .colon : .omitted,
            includingFractionalSeconds: raw.contains(".")))
        guard let date else { return nil }
        if Calendar.current.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
