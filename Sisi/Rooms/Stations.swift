import UIKit

enum Station: String, CaseIterable, Decodable {
    case blue = "blue-hour"
    case market = "market-light"
    case vinyl = "vinyl-club"
    case rain = "rain-letters"

    var video: Bool { self == .blue || self == .market }
    var name: String {
        switch self {
        case .blue: return "Blue Hour"
        case .market: return "Market Light"
        case .vinyl: return "Vinyl Club"
        case .rain: return "Rain Letters"
        }
    }
    var cover: String {
        switch self {
        case .blue: return "neon-camera.jpg"
        case .market: return "orange-stall.jpg"
        case .vinyl: return "record-crates.jpg"
        case .rain: return "late-night-mic.jpg"
        }
    }

    var feature: (file: String, description: String) {
        switch self {
        case .blue: return ("street-camera.jpg", "A photographer on the street")
        case .market: return ("choosing-citrus.jpg", "Choosing citrus at the market")
        case .vinyl: return ("picking-a-record.jpg", "Browsing the records")
        case .rain: return ("studio-conversation.jpg", "A conversation in the studio")
        }
    }

    struct Film {
        let slug: String
        let title: String
        let length: String
        var landscape = false
        var credits: [Credit] = []
        var silent = false
    }

    struct Credit {
        let label: String
        let url: String

        static func commons(_ title: String, _ file: String) -> Credit {
            Credit(label: title, url: "https://commons.wikimedia.org/wiki/File:" + file)
        }
        static let attribution = Credit(label: "CC BY 3.0 · Converted to MP4",
                                        url: "https://creativecommons.org/licenses/by/3.0/")

        @MainActor func link() -> UIButton {
            let button = Print.link(label, ink: .spearmint) {
                guard let address = URL(string: url), address.scheme == "https" else { return }
                UIApplication.shared.open(address)
            }
            button.accessibilityHint = "Open source or license in your browser"
            return button
        }
    }

    private var features: [Film] {
        switch self {
        case .blue:
            return [Film(slug: "night-notes", title: "City lights, set to music", length: "2:45", landscape: true,
                         credits: [
                            .commons("City at night · youtube.com/user/Editor", "City_at_night.webm"),
                            .commons("City code · takumatakahashi & Shugo Hirao",
                                     "Sonificaton_of_city_night_light_patterns.webm"),
                            Credit(label: "CC BY 3.0 · Two clips joined with a musical intro",
                                   url: "https://creativecommons.org/licenses/by/3.0/"),
                            Credit(label: "Intro · Ease into Night by HoliznaCC0",
                                   url: "https://freemusicarchive.org/music/holiznacc0/public-domain-lofi/ease-into-night-lofi-relax-chill/")
                         ])]
        case .market:
            return [
                Film(slug: "market-greens", title: "Keng’s market garden", length: "2:51", landscape: true,
                     credits: [.commons("Fresno Family Farm · Lance Cheung, USDA",
                                        "Fresno_Family_Farm_shareholder_and_individual_producer_Keng_Xiong_USDA_interview.webm")]),
                Film(slug: "market-beads", title: "Sunday in Nairobi", length: "0:32", landscape: true,
                     credits: [.commons("The Maasai Market in Nairobi · The Magic Of Traveling",
                                        "The_Maasai_Market_in_Nairobi_-_we%27re_just_looking.webm"), .attribution])
            ]
        case .vinyl:
            return [Film(slug: "evening-chorus", title: "Karliku", length: "2:33", landscape: true,
                         credits: [.commons("Karliku · WikiOrchestra",
                                            "WikiOrchestra_-_Karliku_(Silesian_folk_song).webm"), .attribution])]
        case .rain: return []
        }
    }

    var episode: Film? {
        switch self {
        case .blue: return Film(slug: rawValue, title: "Neon reflections", length: "0:32")
        case .market: return Film(slug: rawValue, title: "Citrus in the sun", length: "0:44")
        case .vinyl, .rain: return nil
        }
    }

    private var shorts: [Film] {
        switch self {
        case .blue:
            return [Film(slug: "sofa-wave", title: "A wave from home", length: "0:11", silent: true)]
        case .market:
            return [Film(slug: "coffee-for-two", title: "Coffee for two", length: "0:10", credits: [Credit(label: "Tim Douglas · Pexels", url: "https://www.pexels.com/video/woman-taking-selfie-while-having-coffee-with-friend-6565403/")], silent: true)]
        case .vinyl:
            return [Film(slug: "at-the-turntable", title: "At the turntable", length: "0:34", credits: [Credit(label: "cottonbro studio · Pexels", url: "https://www.pexels.com/video/woman-listening-on-her-turntable-6875066/")], silent: true),
                    Film(slug: "guitar-at-home", title: "Home session", length: "0:12", silent: true),
                    Film(slug: "window-guitar", title: "By the window", length: "0:17", silent: true)]
        case .rain:
            return [Film(slug: "after-hours-studio", title: "After hours", length: "0:25", credits: [Credit(label: "cottonbro studio · Pexels", url: "https://www.pexels.com/video/man-doing-audio-recording-6892917/")], silent: true),
                    Film(slug: "living-room", title: "Lamplight", length: "0:11", silent: true)]
        }
    }

    struct Track {
        let file: String
        let title: String
        let artist: String
        let option: String
        var credits: [Credit] = []
    }

    var tracks: [Track] {
        switch self {
        case .vinyl:
            return [
                Track(file: "closing-time.m4a", title: "Closing Time", artist: "Neil Fernandes · Porch Songs",
                      option: "Vocal & guitar", credits: [
                        Credit(label: "Closing Time · Neil Fernandes",
                               url: "https://freemusicarchive.org/music/neil-fernandes/porch-songs/closing-time/"),
                        Credit(label: "CC BY 4.0 · Converted to AAC with volume adjustment",
                               url: "https://creativecommons.org/licenses/by/4.0/")
                      ]),
                Track(file: "vinyl-club.m4a", title: "Ease into Night / Peaceful Drift", artist: "HoliznaCC0",
                      option: "Lo-fi pair"),
                Track(file: "well-strings.m4a", title: "Frog in the Well", artist: "Lucas Gonze",
                      option: "Acoustic guitar", credits: [
                        .commons("Frog in the Well · Lucas Gonze", "LucasGonze-FrogInTheWell.ogg"),
                        Credit(label: "CC BY-SA 3.0 · Converted to AAC",
                               url: "https://creativecommons.org/licenses/by-sa/3.0/")
                      ])
            ]
        case .rain:
            return [
                Track(file: "tidal-voices.m4a", title: "Ocean Noise", artist: "Troy Kitch with Dr. Leila Hatch",
                      option: "Ocean talk", credits: [
                        Credit(label: "NOAA Ocean Podcast · Episode 18",
                               url: "https://oceanservice.noaa.gov/podcast/aug18/nop18-ocean-noise.html")
                      ]),
                Track(file: "kelowna-rain.m4a", title: "Rain in Kelowna", artist: "Street recording by Extemporalist",
                      option: "Street rain", credits: [
                        .commons("Urban Street on a Rainy Afternoon · CC0", "Urban_Street_on_a_Rainy_Afternoon.flac")
                      ]),
                Track(file: "rain-letters.m4a", title: "The Rainy Day", artist: "H. W. Longfellow · Read by Drew Johnson",
                      option: "Drew Johnson"),
                Track(file: "rain-letters-alternate.m4a", title: "The Rainy Day",
                      artist: "H. W. Longfellow · Read by Deena Rhoads", option: "Deena Rhoads")
            ]
        case .blue, .market: return []
        }
    }

    struct PhotoPrompt {
        let file: String
        let title: String
        let shade: Shade
        let author: String
    }

    private var colorWalks: [PhotoPrompt] {
        switch self {
        case .blue:
            return [
                PhotoPrompt(file: "neon-glass.jpg", title: "Window glow", shade: Shade(rgb: 0x43CEE1), author: "Tris Truong"),
                PhotoPrompt(file: "blue-bokeh.jpg", title: "Fairy lights", shade: Shade(rgb: 0x0183FD), author: "Jobert Enamno")
            ]
        case .market:
            return [
                PhotoPrompt(file: "winter-citrus.jpg", title: "Citrus peel", shade: Shade(rgb: 0xF38E34), author: "Valeria Boltneva"),
                PhotoPrompt(file: "orange-counter.jpg", title: "Market stall", shade: Shade(rgb: 0xCC9259), author: "Kampus Production")
            ]
        case .vinyl:
            return [
                PhotoPrompt(file: "stage-rose.jpg", title: "Stage lights", shade: Shade(rgb: 0xFB125F), author: "Yan Krukau"),
                PhotoPrompt(file: "honey-guitar.jpg", title: "Honey wood", shade: Shade(rgb: 0xE98D45), author: "Viktorya Sergeeva")
            ]
        case .rain:
            return [
                PhotoPrompt(file: "rain-arcade.jpg", title: "Wet lawns", shade: Shade(rgb: 0x3E5B28), author: "Michael Obstoj"),
                PhotoPrompt(file: "rain-cup.jpg", title: "Wool hat", shade: Shade(rgb: 0x292E41), author: "Ron Lach")
            ]
        }
    }

    var theme: UIColor {
        switch self {
        case .blue: return .pool
        case .market: return .lemonade
        case .vinyl: return .petal
        case .rain: return .spearmint
        }
    }
    var category: String {
        switch self {
        case .blue: return "Video · Street photography"
        case .market: return "Video · Market walks"
        case .vinyl: return "Voice · Music"
        case .rain: return "Voice · Night radio"
        }
    }
    var summary: String {
        switch self {
        case .blue: return "Follow neon reflections and traffic trails through the city after dark."
        case .market: return "Stroll past citrus stalls and buckets of fresh flowers."
        case .vinyl: return "Unwind with acoustic guitar, soft vocals and lo-fi beats."
        case .rain: return "Hear rain on the street and two voices reading the same poem."
        }
    }
    var topic: String {
        switch self {
        case .blue: return "What color does your street turn after sunset?"
        case .market: return "Hunt for a little orange between the stalls."
        case .vinyl: return "Which record belongs on a late train home?"
        case .rain: return "What can you hear from your window tonight?"
        }
    }
    var shade: Shade {
        switch self {
        case .blue: return Shade(rgb: 0x3456C9)
        case .market: return Shade(rgb: 0xFF702C)
        case .vinyl: return Shade(rgb: 0xF985AB)
        case .rain: return Shade(rgb: 0x249980)
        }
    }
    var invitation: String { "Join me in \(name) · Sisi Rooms" }
}

extension Station {
    var filmShelf: [Film] {
        let films = streetFilms
        return Array(films.prefix(3)) + features + Array(films.dropFirst(3)) + shorts
    }

    var photoShelf: [PhotoPrompt] { streetColors + colorWalks }

    private var streetFilms: [Film] {
        func film(_ slug: String, _ title: String, _ length: String, landscape: Bool, silent: Bool,
                  _ photographer: String, _ source: String) -> Film {
            let credit = Credit(label: photographer + " · Pexels", url: source)
            return Film(slug: slug, title: title, length: length, landscape: landscape, credits: [credit], silent: silent)
        }
        switch self {
        case .blue:
            return [
                film("red-lantern", "Red lantern glow", "0:08", landscape: true, silent: true,
                     "PNW Production", "https://www.pexels.com/video/woman-looking-at-a-neon-sign-7062405/"),
                film("camera-shadows", "Frame the shadows", "0:08", landscape: true, silent: true,
                     "Erik Mclean", "https://www.pexels.com/video/photographer-taking-photo-at-night-on-city-street-13633624/"),
                film("city-current", "A crossing from above", "0:16", landscape: false, silent: true,
                     "Noushad Vilakkath Mohd", "https://www.pexels.com/video/time-lapse-footage-of-city-at-night-4531753/"),
                film("canal-night", "Between the towers", "0:16", landscape: false, silent: false,
                     "Evgenij Mikhailov", "https://www.pexels.com/video/street-in-city-at-night-9921093/"),
                film("red-alley", "Under the red lights", "0:04", landscape: false, silent: true,
                     "PNW Production", "https://www.pexels.com/video/a-woman-walking-at-night-7114939/"),
                film("amber-rails", "Amber rails", "0:10", landscape: true, silent: true,
                     "Evgenij Mikhailov", "https://www.pexels.com/video/time-lapse-of-traffic-at-night-9945634/"),
                film("gold-junction", "Gold junction", "0:21", landscape: true, silent: true,
                     "Teo Laza", "https://www.pexels.com/video/time-lapse-of-night-traffic-13655721/"),
                film("roofline", "Lights along the roof", "0:15", landscape: true, silent: true,
                     "Evgenij Mikhailov", "https://www.pexels.com/video/time-lapse-of-city-traffic-at-night-9935080/")
            ]
        case .market:
            return [
                film("vegetable-aisle", "The green aisle", "0:21", landscape: true, silent: true,
                     "khanhhoangminh", "https://www.pexels.com/video/people-buying-fruit-and-vegetables-at-a-street-market-15234805/"),
                film("tulip-cut", "Trimming tulips", "0:06", landscape: false, silent: true,
                     "Amina Filkins", "https://www.pexels.com/video/a-female-florist-arranging-flowers-5404980/"),
                film("apple-day", "The apple stand", "0:10", landscape: false, silent: true,
                     "Lara Jameson", "https://www.pexels.com/video/man-shopping-for-fruits-and-vegetable-on-a-market-stall-9613892/"),
                film("pink-paper", "Wrapped in pink", "0:07", landscape: false, silent: true,
                     "RDNE Stock project", "https://www.pexels.com/video/a-florist-arranging-flowers-8279425/"),
                film("flower-buckets", "By the bucket", "0:08", landscape: true, silent: true,
                     "Ketut Subiyanto", "https://www.pexels.com/video/person-arranging-the-flowers-on-the-flower-shop-5045930/"),
                film("rose-table", "A rose on the table", "0:10", landscape: false, silent: true,
                     "Teona Swift", "https://www.pexels.com/video/person-arranging-flowers-6911342/"),
                film("white-vase", "Flowers for the vase", "0:11", landscape: true, silent: true,
                     "PNW Production", "https://www.pexels.com/video/woman-putting-bouquet-of-flowers-in-a-vase-7331032/"),
                film("morning-baskets", "Morning baskets", "0:29", landscape: true, silent: false,
                     "khanhhoangminh", "https://www.pexels.com/video/people-buying-vegetables-on-street-market-8484921/")
            ]
        case .vinyl:
            return [
                film("dj-night", "Under the booth lights", "0:11", landscape: false, silent: true,
                     "Gustavo Fring", "https://www.pexels.com/video/a-dj-mixing-music-and-dancing-7424063/"),
                film("teal-keys", "Teal on the keys", "0:12", landscape: true, silent: true,
                     "Alena Darmel", "https://www.pexels.com/video/close-up-view-of-person-playing-piano-7722453/"),
                film("stylus-glow", "Red needle", "0:21", landscape: true, silent: true,
                     "Atakan Ozkan", "https://www.pexels.com/video/a-vinyl-record-spinning-on-a-turntable-3116519/"),
                film("cue-mix", "One ear on the mix", "0:16", landscape: true, silent: true,
                     "Yan Krukau", "https://www.pexels.com/video/a-bearded-man-listening-to-music-while-using-sound-mixer-9005222/"),
                film("crimson-piano", "Crimson sleeves", "0:17", landscape: true, silent: true,
                     "gusat silviu", "https://www.pexels.com/video/close-up-view-of-a-person-playing-the-piano-15507822/"),
                film("dial-shift", "Shifting the dial", "0:10", landscape: true, silent: true,
                     "Yan Krukau", "https://www.pexels.com/video/close-up-footage-of-a-person-using-sound-mixer-9003937/"),
                film("ivory-hands", "Two hands in ivory", "0:07", landscape: true, silent: true,
                     "ArtHouse Studio", "https://www.pexels.com/video/person-playing-the-piano-8265435/"),
                film("white-record", "A record in white", "0:15", landscape: false, silent: true,
                     "Matthias Groeneveld", "https://www.pexels.com/video/close-up-view-of-a-vinyl-record-spinning-on-a-turntable-15365453/")
            ]
        case .rain:
            return [
                film("green-light", "Red to green", "0:12", landscape: true, silent: false,
                     "Ricky Esquivel", "https://www.pexels.com/video/street-during-rain-at-night-12570193/"),
                film("latte-sun", "A swirl of gold", "0:10", landscape: false, silent: true,
                     "Mike Jones", "https://www.pexels.com/video/a-barista-making-latte-art-9046229/"),
                film("wet-lens", "Through wet glass", "0:14", landscape: false, silent: true,
                     "Melike B", "https://www.pexels.com/video/traffic-seen-through-window-with-water-drops-on-it-9931014/"),
                film("step-side", "Crossing the avenue", "0:09", landscape: true, silent: true,
                     "Samson Katt", "https://www.pexels.com/video/man-crossing-the-street-5220222/"),
                film("evening-storm", "A storm after dark", "0:32", landscape: false, silent: false,
                     "Utkarsh Yadav", "https://www.pexels.com/video/street-in-city-during-heavy-rain-and-storm-at-night-12518558/"),
                film("clear-canopy", "Clear umbrella", "0:15", landscape: true, silent: true,
                     "Nothing Ahead", "https://www.pexels.com/video/raindrops-on-an-umbrella-4926724/"),
                film("coral-cup", "The coral cup", "0:12", landscape: false, silent: true,
                     "Mizuno K", "https://www.pexels.com/video/a-barista-preparing-a-cup-of-coffee-with-latte-art-13736564/"),
                film("violet-cover", "A violet umbrella", "0:09", landscape: true, silent: true,
                     "Media Hopper Studio", "https://www.pexels.com/video/people-walking-in-heavy-rain-17670342/")
            ]
        }
    }

    private var streetColors: [PhotoPrompt] {
        switch self {
        case .blue:
            return [
                PhotoPrompt(file: "amber-camera.jpg", title: "Amber glow", shade: Shade(rgb: 0xEDB33A), author: "Caner Kökçü"),
                PhotoPrompt(file: "glass-rose.jpg", title: "Rose reflection", shade: Shade(rgb: 0xF99586), author: "Airam Dato-on"),
                PhotoPrompt(file: "neon-jade.jpg", title: "Jade signs", shade: Shade(rgb: 0x0CE6BD), author: "Alex Knight"),
                PhotoPrompt(file: "lens-lime.jpg", title: "Electric lime", shade: Shade(rgb: 0xE4EF6B), author: "bilal andırın"),
                PhotoPrompt(file: "sign-flare.jpg", title: "Sign flare", shade: Shade(rgb: 0xFF875B), author: "Tyler Wang"),
                PhotoPrompt(file: "counter-lamp.jpg", title: "Counter light", shade: Shade(rgb: 0xE19A40), author: "An Vuong"),
                PhotoPrompt(file: "street-denim.jpg", title: "Blue jacket", shade: Shade(rgb: 0x466183), author: "ale.studio_17 ."),
                PhotoPrompt(file: "purple-crossing.jpg", title: "Violet alley", shade: Shade(rgb: 0x9E32F9), author: "Nguyễn Du"),
                PhotoPrompt(file: "flag-red.jpg", title: "Scarlet circle", shade: Shade(rgb: 0xD11225), author: "Septimiu Lupea"),
                PhotoPrompt(file: "mist-halo.jpg", title: "Mint halo", shade: Shade(rgb: 0x9EE6E5), author: "Yusuke Furuya")
            ]
        case .market:
            return [
                PhotoPrompt(file: "yellow-tulips.jpg", title: "Tulip yellow", shade: Shade(rgb: 0xFFCB34), author: "Lola Russian"),
                PhotoPrompt(file: "flower-shop.jpg", title: "Forest stall", shade: Shade(rgb: 0x3B5640), author: "Pew Nguyen"),
                PhotoPrompt(file: "rose-cart.jpg", title: "Petal cart", shade: Shade(rgb: 0xEF7986), author: "Quang Nguyen Vinh"),
                PhotoPrompt(file: "lemon-row.jpg", title: "Lemon row", shade: Shade(rgb: 0xE2D678), author: "Ravi Kant"),
                PhotoPrompt(file: "tulip-red.jpg", title: "Red bouquets", shade: Shade(rgb: 0xD9482C), author: "Rachel Carter"),
                PhotoPrompt(file: "grape-row.jpg", title: "Grapevine", shade: Shade(rgb: 0x8CC958), author: "Wellington Fernandes"),
                PhotoPrompt(file: "coral-stems.jpg", title: "Coral stems", shade: Shade(rgb: 0xE96643), author: "ROMAN ODINTSOV"),
                PhotoPrompt(file: "ruby-fruit.jpg", title: "Ruby fruit", shade: Shade(rgb: 0xC83720), author: "Leon Li"),
                PhotoPrompt(file: "pale-flower.jpg", title: "Peach petals", shade: Shade(rgb: 0xFAE1B4), author: "Niki Inclan"),
                PhotoPrompt(file: "market-aqua.jpg", title: "Aqua pack", shade: Shade(rgb: 0x39A3B7), author: "Omar Ramadan")
            ]
        case .vinyl:
            return [
                PhotoPrompt(file: "cherry-body.jpg", title: "Cherry wood", shade: Shade(rgb: 0x9B481A), author: "SAULO LEITE"),
                PhotoPrompt(file: "vinyl-label.jpg", title: "Golden label", shade: Shade(rgb: 0xFDD443), author: "Stas Knop"),
                PhotoPrompt(file: "spot-blue.jpg", title: "Ice beam", shade: Shade(rgb: 0x94D0DF), author: "Alena Darmel"),
                PhotoPrompt(file: "blue-deck.jpg", title: "Blue turntable", shade: Shade(rgb: 0x0253F6), author: "Alessandro Nofi"),
                PhotoPrompt(file: "stage-halo.jpg", title: "Soft spotlight", shade: Shade(rgb: 0xF89C73), author: "Gezer Amorim"),
                PhotoPrompt(file: "forest-deck.jpg", title: "Bottle green", shade: Shade(rgb: 0x2C4E49), author: "Sena Yıldırım"),
                PhotoPrompt(file: "guitar-sun.jpg", title: "Amber burst", shade: Shade(rgb: 0xD89813), author: "Khoa Võ"),
                PhotoPrompt(file: "red-record.jpg", title: "Red vinyl", shade: Shade(rgb: 0xCC0919), author: "Szymon Shields"),
                PhotoPrompt(file: "violet-string.jpg", title: "Purple haze", shade: Shade(rgb: 0x726595), author: "Andrea Román"),
                PhotoPrompt(file: "yellow-record.jpg", title: "Lemon disc", shade: Shade(rgb: 0xD9C131), author: "E. Alfro")
            ]
        case .rain:
            return [
                PhotoPrompt(file: "rain-blush.jpg", title: "Pink bag", shade: Shade(rgb: 0xE47C6D), author: "Kassandre Pedro"),
                PhotoPrompt(file: "rain-paper.jpg", title: "Warm pages", shade: Shade(rgb: 0xF3E2D2), author: "Kübra"),
                PhotoPrompt(file: "cafe-shadow.jpg", title: "Window moss", shade: Shade(rgb: 0x606858), author: "Ketut Subiyanto"),
                PhotoPrompt(file: "taxi-green.jpg", title: "Taxi green", shade: Shade(rgb: 0x038E9D), author: "Andrea Román"),
                PhotoPrompt(file: "rain-canopy.jpg", title: "Lilac mist", shade: Shade(rgb: 0xA89FB3), author: "Abdulkadir Emiroğlu"),
                PhotoPrompt(file: "frosted-cup.jpg", title: "Through the steam", shade: Shade(rgb: 0xE1D1C9), author: "Kelly Ritta"),
                PhotoPrompt(file: "plum-coffee.jpg", title: "Plum cloth", shade: Shade(rgb: 0x6D2437), author: "Esra Afşar"),
                PhotoPrompt(file: "sign-blue.jpg", title: "Rainy blue", shade: Shade(rgb: 0x518BC0), author: "Andrey Grushnikov"),
                PhotoPrompt(file: "rainy-signal.jpg", title: "Red signal", shade: Shade(rgb: 0xD9371C), author: "Zeeshaan Shabbir"),
                PhotoPrompt(file: "falling-maple.jpg", title: "Maple leaf", shade: Shade(rgb: 0xCD8A20), author: "Ioana Motoc")
            ]
        }
    }
}

enum SocialInvite {
    case twist(PartyScene)
    case live(LiveWalk)
    case room(Station, track: Station.Track? = nil)
    case color(Shade)

    private static let twists: [String: PartyScene] = {
        var records = [String: PartyScene]()
        for room in LiveWalk.allCases {
            for scene in room.scenes { records[SocialInvite.twist(scene).invitation] = scene }
        }
        return records
    }()
    private static let prefix = "Find this color with me · Sisi #"

    var name: String {
        switch self {
        case .room(let room, let track): return track.map { room.name + " · " + $0.option } ?? room.name
        case .twist(let scene): return "Twist card · " + scene.question
        case .live(let walk): return "Live chat · " + walk.name
        case .color(let shade): return "Walk together · " + shade.hex
        }
    }

    var invitation: String {
        switch self {
        case .room(let room, let track):
            guard let track else { return room.invitation }
            return "Let’s listen to \(track.title) (\(track.option)). " + room.invitation
        case .twist(let scene):
            return "Sisi twist · " + scene.question + "  " + scene.options.map(\.label).joined(separator: " / ")
        case .live(let walk): return walk.invitation
        case .color(let shade): return Self.prefix + String(shade.hex.dropFirst())
        }
    }

    func appending(to note: String) -> String {
        note.isEmpty ? invitation : note + "  " + invitation
    }

    static func split(_ text: String) -> (note: String, attachment: SocialInvite?) {
        guard let choice = read(text) else { return (text, nil) }
        let ending = choice.invitation
        if text == ending { return ("", choice) }
        let suffix = "  " + ending
        guard text.hasSuffix(suffix) else { return (text, nil) }
        return (String(text.dropLast(suffix.count)), choice)
    }

    static func read(_ text: String) -> SocialInvite? {
        if let start = text.range(of: "Sisi twist · ", options: .backwards),
           let scene = twists[String(text[start.lowerBound...])] { return .twist(scene) }
        if let walk = LiveWalk.allCases.first(where: { text.hasSuffix($0.invitation) }) { return .live(walk) }
        if let room = Station.allCases.first(where: { text.hasSuffix($0.invitation) }) {
            let track = room.tracks.first { text.hasSuffix(SocialInvite.room(room, track: $0).invitation) }
            return .room(room, track: track)
        }
        let suffix = text.suffix(prefix.count + 6)
        let digits = suffix.suffix(6)
        guard suffix.hasPrefix(prefix), digits.count == 6, digits.allSatisfy({ $0.isASCII && $0.isHexDigit }),
              let rgb = Int(digits, radix: 16) else { return nil }
        return .color(Shade(rgb: rgb))
    }

    @MainActor func heading(inConversation: Bool = false) -> UIView {
        switch self {
        case .room(let room, let track):
            let title = Print.display(room.name, size: 23, color: .ink, design: .serif)
            let detail = track.map { $0.title + " · " + $0.option } ?? room.category
            let copy = Print.column([title, Print.text(detail, size: 15, color: .ink)], gap: 4)
            let cover = ProgramPhoto(room.cover, tint: room.theme, ratio: 1, pixels: 300)
            cover.widthAnchor.constraint(equalToConstant: 66).isActive = true
            let row = Print.row([cover, copy], equal: false)
            row.alignment = .center
            return Print.inset([row], on: room.theme, pad: 10)
        case .twist(let scene):
            let tag = Print.text(inConversation ? "TWIST CARD · TAP TO PLAY" : "TWIST CARD", size: 12, weight: .heavy, color: .indigoPrint)
            let title = Print.display(scene.question, size: 19, color: .ink)
            let choices = Print.text(scene.options.map(\.label).joined(separator: "  /  "), size: 14, weight: .semibold, color: .indigoPrint)
            let question = Print.sideBySide(Print.column([tag, title], gap: 4), art: "MatchPair", width: 44)
            return Print.inset([question, choices], on: .lilac, pad: 13, gap: 9)
        case .live(let walk):
            if inConversation { return LivePoster(walk, large: false) }
            let info = Print.column([Print.display(walk.name, size: 22, color: .ink),
                                     Print.text("Watch, vote & chat", size: 15, color: .ink)], gap: 4)
            let photo = ProgramCover(walk.cover, tint: walk.accent, focus: 0.26, pixels: 300)
            photo.widthAnchor.constraint(equalToConstant: 58).isActive = true
            photo.heightAnchor.constraint(equalToConstant: 58).isActive = true
            photo.layer.cornerRadius = 14
            let row = Print.row([photo, info], gap: 12, equal: false)
            row.alignment = .center
            return Print.inset([row], on: walk.accent, pad: 10)
        case .color(let shade):
            let code = Print.display(shade.hex, size: 24, color: shade.foreground)
            let text = Print.text("Walk together", size: 16, weight: .bold, color: shade.foreground)
            return Print.inset([Print.sideBySide(Print.column([text, code], gap: 3),
                                                 art: "FieldMap", width: 64)], on: shade.color)
        }
    }
}

extension WalkPage {
    func inviteToWalk(_ shade: Shade) -> UIButton {
        Print.quickLink("Invite a friend to find this color", art: "FieldMap", on: .spearmint, compact: true) { [weak self] in
            self?.openMessages(invite: .color(shade))
        }
    }

    func stationTile(_ station: Station) -> PrintAction {
        let art = ProgramPhoto(station.cover, tint: station.theme, ratio: 0.89, pixels: 560)
        let name = Print.display(station.name, size: 18, color: .ink)
        let kind = Print.text(station.video ? "Video room" : "Voice room", size: 14, weight: .medium, color: .ink)
        let caption = Print.inset([name, kind], on: station.theme, pad: 10, gap: 3)
        let face = Print.column([art, caption], gap: 0)
        return PrintAction(face, label: station.name, detail: station.category) { [weak self] in
            self?.push(StationPage(station))
        }
    }

    func openToday() {
        if let nav = navigationController, let existing = nav.viewControllers.first(where: { $0 is TodayPage }) {
            nav.popToViewController(existing, animated: true)
        } else {
            push(TodayPage())
        }
    }

    func openMessages(invite: SocialInvite? = nil) {
        if cloud.user == nil {
            let account = AccountPage()
            account.inboxAfterSignIn = true
            account.invitationAfterSignIn = invite
            push(account)
        } else { push(InboxPage(invite: invite)) }
    }

    func twistDeck() -> UIButton {
        let title = Print.display("Twist cards", size: 23, color: .ink)
        let note = Print.text("Send a scene. Let a friend pick the ending.", size: 15, weight: .medium, color: .ink)
        let line = Print.sideBySide(Print.column([title, note], gap: 3), art: "MatchPair", width: 66)
        let face = Print.inset([line], on: .lilac, pad: 14)
        return PrintAction(face, label: "Twist cards", detail: note.text) { [weak self] in
            self?.pickTwist { [weak self] card in self?.openMessages(invite: card) }
        }
    }

    func pickTwist(choose: @escaping (SocialInvite) -> Void) {
        guard presentedViewController == nil, let owner = cloud.user else { return }
        let page = WalkPage()
        page.loadViewIfNeeded()
        let close = Print.control("Done") { [weak page] in page?.dismiss(animated: true) }
        page.body.addArrangedSubview(page.adaptive([Print.partyTitle("Twist cards", sticker: "MatchPair", size: 25), Print.trailing(close)], minimum: 132, equal: false))
        page.body.addArrangedSubview(Print.text("Pick a card to add to a private chat. Your friend can choose an ending or write their own.", size: 16))
        for room in LiveWalk.allCases {
            page.body.addArrangedSubview(Print.display(room.topic, size: 22))
            for scene in room.scenes {
                let card = SocialInvite.twist(scene)
                page.body.addArrangedSubview(PrintAction(card.heading(), label: scene.question) { [weak page] in
                    page?.dismiss(animated: true) {
                        if Cloud.shared.user == owner { choose(card) }
                    }
                })
            }
        }
        present(page, animated: true)
    }

    func chooseWatchRoom(with friend: Photographer? = nil) {
        guard let owner = cloud.user, presentedViewController == nil else { return }
        let sheet = WalkPage()
        sheet.loadViewIfNeeded()
        let close = Print.control("Cancel") { [weak sheet] in sheet?.dismiss(animated: true) }
        sheet.body.addArrangedSubview(sheet.adaptive([Print.display("Watch together", size: 25), Print.trailing(close)], minimum: 123, equal: false))
        let recipient = friend.map { "Invite " + $0.name } ?? "Choose a room, then a friend"
        sheet.body.addArrangedSubview(Print.text(recipient + ". You can add a message before sending.", size: 16))
        for room in LiveWalk.allCases {
            let choice = SocialInvite.live(room)
            sheet.body.addArrangedSubview(PrintAction(choice.heading(), label: room.name, detail: room.prompt) { [weak self, weak sheet] in
                sheet?.dismiss(animated: true) {
                    guard let self, self.cloud.user == owner, self.navigationController?.topViewController === self else { return }
                    if let friend {
                        self.push(ChatPage(friend.id, friend.name, invite: choice))
                    } else {
                        self.openMessages(invite: choice)
                    }
                }
            })
        }
        present(sheet, animated: true)
    }
}

final class StationsPage: WalkPage {
    private enum Section: String, CaseIterable { case live = "Live", all = "Rooms", video = "Video", voice = "Voice", saved = "Saved" }
    private var selected = Section.live
    private var savedRequest: Task<Void, Never>?

    override func viewDidLoad() {
        dark = true
        super.viewDidLoad()
        view.backgroundColor = .indigoPrint
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }

    private func render() {
        savedRequest?.cancel()
        clear()
        if homeSection == nil { header("Rooms") }
        let intro = Print.display(selected == .live ? "Plot Party" : "Rooms", size: 31, color: .paper)
        let people = Print.quickLink("Find friends", art: "Walker", on: .cornflower, compact: true) { [weak self] in
            guard let self else { return }
            if self.cloud.user == nil { self.push(AccountPage()) }
            else { self.push(PeoplePage(.find)) }
        }
        body.addArrangedSubview(adaptive([intro, Print.trailing(people)], minimum: 136))
        let choices = Section.allCases.map { section in
            Print.option(section.rawValue, selected: selected == section, darkAccent: .lemonade) { [weak self] in
                guard let self, self.selected != section else { return }
                self.selected = section
                self.render()
            }
        }
        let filters = adaptive(choices, minimum: 57)
        filters.spacing = 6
        body.addArrangedSubview(filters)
        var list = Station.allCases
        switch selected {
        case .live:
            body.addArrangedSubview(Print.text("Join the chat and vote on a twist. The room picks the ending.", size: 16, weight: .medium, color: .paper))
            addWatchCard(.bloom, to: body, large: true)
            addWatchCard(.cafe, to: body)
            addWatchCard(.neon, to: body)
            body.addArrangedSubview(ProgramPhoto.retryRow(ink: ink))
            return
        case .all: list = [.blue, .vinyl, .rain, .market]
        case .voice: list = list.filter { !$0.video }
        case .video: list = list.filter(\.video)
        case .saved:
            let busy = Print.loading("Opening saved rooms", color: .paper)
            body.addArrangedSubview(busy)
            savedRequest = Task { [weak self] in
                defer { busy.removeFromSuperview() }
                do {
                    let keys = try await Cloud.shared.savedRooms()
                    guard !Task.isCancelled, let self else { return }
                    self.rooms(Station.allCases.filter { keys.contains($0.rawValue) })
                } catch {
                    guard !Task.isCancelled, let self else { return }
                    let retry = Print.control("Try again", ink: .ink, fill: .lemonade) { [weak self] in self?.render() }
                    self.body.addArrangedSubview(self.emptyState("Saved rooms unavailable",
                        "Check your connection and try loading your saved rooms again.", art: "Headphones", action: retry))
                }
            }
            return
        }
        rooms(list)
    }

    private func program(_ room: Station, featured: Bool) -> PrintAction {
        let count: String
        if room.video {
            let total = room.filmShelf.count + (room.episode == nil ? 0 : 1)
            count = "\(total) clips"
        } else {
            count = "\(room.tracks.count) tracks"
        }
        let name = Print.display(room.name, size: featured ? 30 : 23, color: .paper, design: .serif)
        let genre = Print.text(room.category + " · " + count, size: 14, weight: .bold, color: room.theme)
        let summary = Print.text(room.summary, size: featured ? 16 : 15, color: .paper.withAlphaComponent(0.9))
        let face: UIStackView
        if featured {
            let photo = ProgramCover(room.cover, tint: room.theme, focus: room == .blue ? 0.22 : 0.4)
            photo.heightAnchor.constraint(equalTo: photo.widthAnchor, multiplier: 0.81).isActive = true
            photo.layer.cornerCurve = .continuous
            photo.layer.cornerRadius = 18
            let copy = Print.column([genre, name], gap: 3)
            let caption = Print.sideBySide(copy, art: room.video ? "FilmRoll" : "Headphones", width: 50)
            face = Print.column([photo, Print.column([caption, summary], gap: 6)], gap: 12)
        } else {
            let photo = ProgramPhoto(room.cover, tint: room.theme, ratio: 1, pixels: 420)
            photo.layer.cornerCurve = .continuous
            photo.layer.cornerRadius = 14
            let copy = Print.column([genre, name, summary], gap: 4)
            face = Print.row([photo, copy], gap: 15, equal: false)
            face.alignment = .center
            let width = photo.widthAnchor.constraint(equalToConstant: 84)
            width.priority = UILayoutPriority(765)
            width.isActive = true
            photo.widthAnchor.constraint(lessThanOrEqualTo: face.widthAnchor, multiplier: 0.3).isActive = true
        }
        let item = PrintAction(face, label: room.name, detail: room.category + ", " + count + ". " + room.summary) { [weak self] in
            self?.push(StationPage(room))
        }
        face.layer.cornerRadius = 0
        return item
    }

    private func rooms(_ list: [Station]) {
        if list.isEmpty {
            let browse = Print.control("Browse all rooms", ink: .ink, fill: .lemonade) { [weak self] in
                self?.selected = .all
                self?.render()
            }
            let saved = selected == .saved
            body.addArrangedSubview(emptyState(saved ? "No saved rooms yet" : "No rooms here yet",
                saved ? "Open a room and tap Save room to keep it here." : "Browse all rooms to find something to watch or hear.",
                art: "Headphones", action: browse))
        }
        for (index, room) in list.enumerated() {
            body.addArrangedSubview(program(room, featured: index == 0))
            if index == 0, selected == .all, cloud.user != nil {
                body.addArrangedSubview(guidePreview([.vinyl, .rain], excluding: list.map(\.cover)))
            }
        }
        if !list.isEmpty { body.addArrangedSubview(ProgramPhoto.retryRow(ink: .pool)) }
        if homeSection == nil {
            body.addArrangedSubview(Print.control("Messages", ink: .paper) { [weak self] in self?.openMessages() })
        }
    }
}
