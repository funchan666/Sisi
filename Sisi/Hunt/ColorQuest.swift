import UIKit

struct Shade: Codable, Equatable {
    let rgb: Int
    var hex: String { String(format: "#%06X", rgb) }
    private var channels: [Double] { [16, 8, 0].map { Double((rgb >> $0) & 255) / 255 } }

    var color: UIColor {
        let c = channels
        return UIColor(red: c[0], green: c[1], blue: c[2], alpha: 1)
    }

    private var linear: [Double] {
        channels.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
    }

    var foreground: UIColor {
        let c = linear
        let luminance = 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
        if luminance >= 0.22 { return .ink }
        return luminance >= 0.179 ? .black : .white
    }

    // Compare in OKLab so differences in illumination don't dominate hue.
    var lab: SIMD3<Double> {
        let c = linear
        let l = cbrt(0.4122214708 * c[0] + 0.5363325363 * c[1] + 0.0514459929 * c[2])
        let m = cbrt(0.2119034982 * c[0] + 0.6806995451 * c[1] + 0.1073969566 * c[2])
        let s = cbrt(0.0883024619 * c[0] + 0.2817188376 * c[1] + 0.6299787005 * c[2])
        return SIMD3(0.2104542553*l + 0.793617785*m - 0.0040720468*s,
                     1.9779984951*l - 2.428592205*m + 0.4505937099*s,
                     0.0259040371*l + 0.7827717662*m - 0.808675766*s)
    }

    func distance(to goal: Shade) -> Double {
        let d = lab - goal.lab
        return sqrt(d.x*d.x + d.y*d.y + d.z*d.z)
    }
}

struct ColorQuest: Codable, Equatable {
    let day: String
    let name: String
    let target: Shade
    let clue: String

    static func today(at date: Date = Date()) -> ColorQuest {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let key = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        let anchor = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15)) ?? date
        let offset = calendar.dateComponents([.day], from: anchor, to: calendar.startOfDay(for: date)).day ?? 0
        let index = ((offset % palette.count) + palette.count) % palette.count
        let (name, rgb, clue) = palette[index]
        return ColorQuest(day: key, name: name, target: Shade(rgb: rgb), clue: clue)
    }

    static func collection(on day: String) -> [ColorQuest] {
        palette.map { ColorQuest(day: day, name: $0.0, target: Shade(rgb: $0.1), clue: $0.2) }
    }

    static func custom(_ shade: Shade) -> ColorQuest {
        let day = today().day
        if let match = collection(on: day).first(where: { $0.target == shade }) { return match }
        return ColorQuest(day: day, name: shade.hex, target: shade,
                          clue: "Look for this shade in a reflection, a painted surface and a living thing.")
    }

    private static let palette: [(String, Int, String)] = [
        ("Tangerine", 0xFF702C, "Try a market crate, a café awning or a bicycle reflector."),
        ("Pool blue", 0x40BDE2, "Look up at windows that catch the sky."),
        ("Tomato", 0xEF4538, "Find a red mailbox, shop sign or paper bag."),
        ("Ginkgo", 0xFFCB27, "Look for yellow leaves, a raincoat or a painted curb."),
        ("Jade", 0x249980, "Try glazed tiles and old metal shutters."),
        ("Guava", 0xF985AB, "Look for flowers, a fruit stall or a passing umbrella."),
        ("Cobalt", 0x3456C9, "Try enamel signs or a blue door in the shade."),
        ("Oat", 0xE3C9A0, "Notice the warm stone underfoot."),
        ("Wisteria", 0xA58BDB, "Look for lilac on a poster or in a florist’s window."),
        ("Pistachio", 0x9EC764, "Find the light coming through a leaf."),
        ("Clay", 0xB75F42, "Try a chimney, a planter or an old brick lane."),
        ("Slate", 0x516375, "Check the blue cast of a shadow on concrete."),
        ("Peach", 0xFFAC7F, "Look at sunset reflections in shop windows."),
        ("Lagoon", 0x2BBBB7, "Find turquoise on a bike, a gate or painted lettering."),
        ("Lemon", 0xF4E247, "Try a bakery sign or a crate of citrus."),
        ("Mulberry", 0x9A325A, "Look for velvet seats or dark red blooms."),
        ("Mint", 0x9CDEC8, "Try an ice cream stand or an old café sign."),
        ("Marine", 0x204074, "Notice the deepest blue on an evening walk."),
        ("Rose", 0xD65E72, "Find a blush of rose on fabric or paint."),
        ("Fern", 0x498653, "Notice the plants growing through a fence."),
        ("Apricot", 0xFF9747, "Look for the glow of a paper lantern.")
    ]
}

struct Find: Codable, Identifiable {
    let id: UUID
    let digest: String
    let shade: Shade
    let x, y: Double
}

struct Walk: Codable, Identifiable {
    let id: UUID
    let quest: ColorQuest
    // Absent in existing books. Only an explicit true distinguishes a free walk.
    private let free: Bool?
    var isFree: Bool { free == true }
    var finds: [Find] = []
    var city = ""
    // A link to the most recent confirmed submission, never a cached review status.
    var lastPostID: UUID?
    // Only the request identifier survives an interrupted acknowledgement.
    var pendingPostID: UUID?
    var complete: Bool { finds.count == 3 }

    init(quest: ColorQuest, free: Bool = false) {
        self.id = UUID()
        self.quest = quest
        self.free = free
    }
}
