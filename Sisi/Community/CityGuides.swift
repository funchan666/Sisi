import UIKit

private struct CityGuide {
    let name: String
    let city: String
    let room: Station
    let portrait: String
    let focus: CGFloat
    let credit: String
    let story: String
    let colorPhoto: String
    let clues: String

    static let all: [CityGuide] = [
        .init(name: "Rin", city: "Osaka", room: .blue,
              portrait: "blue-bokeh.jpg", focus: 0.24, credit: "Jobert Enamno",
              story: "I take the long way home past the aquarium. The whole block turns mint when the lights come on.",
              colorPhoto: "mist-halo.jpg", clues: "Look for mint in a window, a tiled wall and a reflection."),
        .init(name: "Micah", city: "Chicago", room: .blue,
              portrait: "sofa-wave.jpg", focus: 0.32, credit: "ANTONI SHKRABA production",
              story: "I keep a folder of blurry pictures from the train. My favorite one is just a purple streak.",
              colorPhoto: "purple-crossing.jpg", clues: "Catch violet in a sign, a shadow and something moving."),
        .init(name: "Zola", city: "London", room: .blue,
              portrait: "neon-camera.jpg", focus: 0.22, credit: "PNW Production",
              story: "My first camera had a light leak. I still put the brightest shop sign just outside the frame.",
              colorPhoto: "neon-jade.jpg", clues: "Find a green glow on glass, metal and pavement."),
        .init(name: "Bea", city: "Lisbon", room: .blue,
              portrait: "street-camera.jpg", focus: 0.32, credit: "Matheus Bertelli",
              story: "I photograph old cafés at closing time. A single bulb can make the whole counter look like honey.",
              colorPhoto: "counter-lamp.jpg", clues: "Frame amber in a doorway, a lampshade and a wooden chair."),

        .init(name: "Lan", city: "Taipei", room: .market,
              portrait: "choosing-citrus.jpg", focus: 0.12, credit: "Greta Hoffman",
              story: "I peel fruit in one long spiral. My camera roll is full of the curls I leave on the kitchen table.",
              colorPhoto: "lemon-row.jpg", clues: "Find lemon yellow in a fruit, a price tag and a shop awning."),
        .init(name: "Dani", city: "Montréal", room: .market,
              portrait: "orange-counter.jpg", focus: 0.4, credit: "Kampus Production",
              story: "My apron has a pocket just big enough for a film camera. I get one shot before the first customer.",
              colorPhoto: "grape-row.jpg", clues: "Look for fresh green in a crate, a bunch of leaves and a painted door."),
        .init(name: "Alma", city: "Valencia", room: .market,
              portrait: "orange-stall.jpg", focus: 0.35, credit: "Hakim LEVEL",
              story: "I shop with a red canvas bag. On Sundays I try to match it to something at every stall.",
              colorPhoto: "ruby-fruit.jpg", clues: "Collect ruby red on a label, a piece of fruit and a fabric bag."),
        .init(name: "Vera", city: "Helsinki", room: .market,
              portrait: "living-room.jpg", focus: 0.38, credit: "Artem Podrez",
              story: "I buy the crooked flowers nobody takes home. They cast much better shadows on my windowsill.",
              colorPhoto: "pale-flower.jpg", clues: "Look for soft peach in petals, wrapping paper and a sunlit wall."),

        .init(name: "Jules", city: "Vancouver", room: .vinyl,
              portrait: "guitar-at-home.jpg", focus: 0.52, credit: "Artem Podrez",
              story: "Most of my songs start as voice notes on the bus. I take a picture at each stop to remember the tune.",
              colorPhoto: "forest-deck.jpg", clues: "Find deep green on a bench, a street sign and a shaded tree."),
        .init(name: "Nia", city: "Bristol", room: .vinyl,
              portrait: "record-crates.jpg", focus: 0.32, credit: "Zaquia Kadra",
              story: "I let the sleeve pick the record. That’s how I ended up with three albums of trumpet solos.",
              colorPhoto: "red-record.jpg", clues: "Shoot a red circle, a red stripe and a single red letter."),
        .init(name: "Mara", city: "Madrid", room: .vinyl,
              portrait: "window-guitar-14s.jpg", focus: 0.29, credit: "ArtHouse Studio",
              story: "There’s a yellow chair by the window where I practice. It sneaks into nearly every photo of my guitar.",
              colorPhoto: "vinyl-label.jpg", clues: "Find a golden seat, a round sticker and a splash of sunlight."),
        .init(name: "Etta", city: "Atlanta", room: .vinyl,
              portrait: "stage-rose.jpg", focus: 0.4, credit: "Yan Krukau",
              story: "I save a frame for the empty stage after a show. The last light to go out is always violet.",
              colorPhoto: "violet-string.jpg", clues: "Look for dusty violet on a poster, a curtain and a quiet corner."),

        .init(name: "Mai", city: "Sapporo", room: .rain,
              portrait: "rain-cup.jpg", focus: 0.3, credit: "Ron Lach",
              story: "My umbrella is clear so I can watch the leaves collect on top. October makes the best pictures.",
              colorPhoto: "falling-maple.jpg", clues: "Spot maple orange in a leaf, a puddle and a weathered railing."),
        .init(name: "Theo", city: "Manchester", room: .rain,
              portrait: "late-night-mic.jpg", focus: 0.37, credit: "cottonbro studio",
              story: "I record the rain from different bus shelters. The one with the blue roof sounds like a snare drum.",
              colorPhoto: "sign-blue.jpg", clues: "Find rainy blue above you, at eye level and underfoot."),
        .init(name: "Ada", city: "Dublin", room: .rain,
              portrait: "studio-conversation.jpg", focus: 0.36, credit: "George Milton",
              story: "I read poems into a little recorder. Between takes I photograph whatever is on the café table.",
              colorPhoto: "plum-coffee.jpg", clues: "Look for plum in a book cover, a napkin and a shopfront."),
        .init(name: "Inez", city: "Boston", room: .rain,
              portrait: "coffee-for-two.jpg", focus: 0.55, credit: "Tim Douglas",
              story: "My best friend and I meet at the same red table every Friday. We’ve got a year of photos from that one seat.",
              colorPhoto: "rainy-signal.jpg", clues: "Catch red on a café table, a shop sign and a light reflected in glass.")
    ]

    static func inRoom(_ room: Station) -> [CityGuide] {
        all.filter { $0.room == room }
    }
}
