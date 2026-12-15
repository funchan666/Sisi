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
    var seen: Bool?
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
struct Conversation: Decodable {
    let user_id: UUID
    let name, body: String
    let unread: Int
}
