import UIKit

extension WalkPage {
    func extractPrint(from file: URL) {
        extractPrint { try await Task.detached(priority: .userInitiated) {
            try Data(contentsOf: file, options: .mappedIfSafe)
        }.value }
    }

    func extractPrint(_ input: @escaping () async throws -> Data) {
        let owner = book.owner
        performWork { [weak self] in
            let data = try await input()
            let photo = try await ColorSample.read(data)
            let shades = try await photo.palette()
            guard let self, owner == self.book.owner else { return }
            let set = InkSet(id: UUID(), title: "", shades: shades)
            self.push(InkPage(set, image: photo.image))
        }
    }

    func strip(_ shades: [Shade]) -> UIStackView {
        let colors = shades.map { shade -> UIView in
            let color = UIView()
            color.backgroundColor = shade.color
            color.heightAnchor.constraint(equalToConstant: 55).isActive = true
            return color
        }
        let view = Print.row(colors, gap: 0)
        view.isAccessibilityElement = true
        view.accessibilityLabel = shades.map(\.hex).joined(separator: ", ")
        return view
    }
}

final class StudioPage: MediaPage {
    override var stock: UIColor { .rosePaper }
    private var limit = 10
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }

    private func render() {
        clear()
        header("Palette studio")
        let intro = Print.display("One photo, up to five colors", size: 34, design: .serif)
        body.addArrangedSubview(Print.sideBySide(intro, art: "InstantPrint", width: 116))
        let owner = book.owner
        let receive: (Data) -> Void = { [weak self] data in
            guard let self, self.book.owner == owner else { return }
            self.extractPrint { data }
        }
        body.addArrangedSubview(adaptive([
            Print.shortcut("Camera", art: "Camera", on: .lemonade) { [weak self] in self?.camera(photo: receive) },
            Print.shortcut("Photos", art: "Prints", on: .cornflower) { [weak self] in self?.library(photo: receive) }
        ]))
        body.addArrangedSubview(Print.text("Save the colors and give your palette a name. The photo stays private.", size: 15))
        do {
            let sets = try book.log().palettes
            if sets.isEmpty {
                body.addArrangedSubview(emptyState("No saved palettes yet",
                    "Choose a photo above or tap Extract palette on a photo in My book.", art: "SwatchFan", layout: .section))
            } else {
                body.addArrangedSubview(Print.display("Saved palettes", size: 26))
            }
            for item in sets.prefix(limit) {
                let caption = Print.inset([Print.text(item.title, size: 19, weight: .bold, color: .ink)],
                                          on: .paper, pad: 12)
                let label = item.shades.map(\.hex).joined(separator: ", ")
                let face = Print.column([strip(item.shades), caption], gap: 0)
                body.addArrangedSubview(PrintAction(face, label: item.title, detail: label) {
                    [weak self] in self?.push(InkPage(item))
                })
            }
            if sets.count > limit {
                body.addArrangedSubview(Print.control("Older palettes") { [weak self] in
                    guard let self else { return }
                    self.limit += 10
                    self.render()
                })
            }
        } catch {
            let retry = Print.control("Try again", ink: .ink, fill: .lilac) { [weak self] in self?.render() }
            body.addArrangedSubview(emptyState("Palettes unavailable", "Your saved files are unchanged.",
                                              art: "SwatchFan", layout: .section, action: retry))
        }
    }
}

private final class InkPage: WalkPage {
    override var stock: UIColor { .albumPaper }
    private var item: InkSet
    private let image: UIImage?
    private let name = Print.field("Name this palette")
    private var stored: Bool
    private let owner: String

    init(_ item: InkSet, image: UIImage? = nil) {
        self.item = item
        self.image = image
        stored = image == nil
        owner = ColorBook.shared.owner
        super.init(nibName: nil, bundle: nil)
        name.text = item.title
    }
    required init?(coder: NSCoder) { return nil }
    override func viewDidLoad() {
        super.viewDidLoad()
        render()
    }

    private func render() {
        clear()
        header(stored ? "Saved palette" : "Photo colors")
        let sample = Print.column([], gap: 0)
        if let image {
            let source = Print.art(image, ratio: 0.75, label: "Source photo", fit: true)
            source.backgroundColor = .ink
            sample.addArrangedSubview(source)
        }
        sample.addArrangedSubview(strip(item.shades))
        body.addArrangedSubview(sample)
        body.addArrangedSubview(name)
        body.addArrangedSubview(Print.button(stored ? "Save name" : "Save palette", orange: true) { [weak self] in
            self?.save()
        })
        body.addArrangedSubview(Print.control("Copy all colors") { [weak self] in
            guard let self else { return }
            let hexes = self.item.shades.map(\.hex).joined(separator: "  ")
            UIPasteboard.general.string = hexes
            self.notice("Palette copied", hexes)
        })
        body.addArrangedSubview(Print.display("Hunt a shade", size: 25))
        let shades = item.shades.map { huntButton($0) }
        body.addArrangedSubview(Print.column(shades, gap: 3))
        if stored {
            body.addArrangedSubview(Print.control("Delete palette", ink: .removalInk) { [weak self] in
                self?.notice("Delete palette?", "Your walks and photos stay in My book.", confirm: "Delete") { [weak self] in
                    guard let self, self.owner == self.book.owner else { return }
                    do {
                        try self.book.updateLog { log in log.palettes.removeAll { $0.id == self.item.id } }
                        self.pop()
                    } catch { self.notice("Couldn’t delete palette", error.localizedDescription) }
                }
            })
        }
    }

    private func save() {
        guard owner == book.owner else { return }
        let text = (name.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var draft = item
        let fallback = "Walk \(ColorQuest.today().day) · \(item.shades.first?.hex ?? "")"
        draft.title = text.isEmpty ? fallback : String(text.prefix(48))
        do {
            try book.updateLog { log in
                log.palettes.removeAll { $0.id == draft.id }
                log.palettes.insert(draft, at: 0)
            }
            item = draft
            stored = true
            name.text = draft.title
            render()
            notice("Palette saved", "Find it in My book under Palettes.")
        } catch { notice("Couldn’t save palette", error.localizedDescription) }
    }
}
