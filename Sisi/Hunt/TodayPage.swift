import UIKit

final class TodayPage: HuntPage {
    override var fullBleed: Bool { true }
    private var today = ""
    private let bleed = UIView()
    private var cover: UIView?
    private var foreground = UIColor.ink
    override var preferredStatusBarStyle: UIStatusBarStyle { foreground == .white ? .lightContent : .darkContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        scroll.insertSubview(bleed, at: 0)
        NotificationCenter.default.addObserver(self, selector: #selector(checkDay),
            name: UIApplication.significantTimeChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(checkDay),
            name: .NSCalendarDayChanged, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refresh()
    }
    @objc func checkDay() {
        if today != ColorQuest.today().day { refresh() }
    }

    private func refresh() {
        clear()
        let walk = book.current()
        let q = walk.quest
        today = q.day
        foreground = q.target.foreground
        setNeedsStatusBarAppearanceUpdate()
        bleed.backgroundColor = q.target.color
        let back = Print.link("", icon: "Return") { [weak self] in self?.pop() }
        back.accessibilityLabel = "Back"
        back.widthAnchor.constraint(equalToConstant: 44).isActive = true
        let album = Print.quickLink("My book", art: "PocketBook", on: .paper, compact: true) { [weak self] in self?.push(BookPage()) }
        let mast = Print.row([back, Print.trailing(album)], equal: false)
        mast.alignment = .center
        let name = Print.display(q.name, size: 59, color: foreground)
        name.adjustsFontSizeToFitWidth = true
        name.minimumScaleFactor = 0.68
        name.numberOfLines = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 0 : 1
        let date = Print.text(q.day, size: 15, weight: .bold, color: foreground, mono: true)
        date.textAlignment = .right
        let code = Print.text(q.target.hex, size: 18, weight: .bold, color: foreground, mono: true)
        let dateline = adaptive([code, date])
        let group = Print.column([mast, name, dateline], gap: 3)
        if walk.finds.isEmpty {
            group.addArrangedSubview(Print.art(UIImage(named: "Bird"), ratio: 0.49, fit: true))
        } else {
            group.setCustomSpacing(16, after: dateline)
            group.addArrangedSubview(triptych(walk, compact: true))
        }
        cover = group
        body.addArrangedSubview(group)
        body.setCustomSpacing(30, after: group)
        if book.failed {
            body.addArrangedSubview(Print.text(WalkError.unavailable.rawValue))
            body.addArrangedSubview(Print.button("Try again") { [weak self] in
                guard let self else { return }
                self.book.open(self.cloud.user)
                self.refresh()
            })
            return
        }
        let count = walk.finds.count
        let title: String
        switch count {
        case 0: title = "Find \(q.name.lowercased()) in 3 photos"
        case 1: title = "First photo saved"
        case 2: title = "One more photo to go"
        default: title = "Your card is ready"
        }
        let notes = Print.column([Print.display(title, size: 25)], gap: 5)
        if walk.complete {
            notes.addArrangedSubview(Print.text("All 3 photos are in My book. You decide whether to share them.", size: 16))
        } else {
            notes.addArrangedSubview(Print.text(q.clue))
            let guide = count == 0 ? "Tap the color in each photo to save it. Your walk starts private." :
                "\(count) of 3 saved in My book. Choose a different photo for your next find."
            notes.addArrangedSubview(Print.text(guide, size: 15, weight: .medium))
        }
        body.addArrangedSubview(notes)
        if walk.complete {
            body.addArrangedSubview(Print.button("View color card", orange: true) { [weak self] in
                self?.push(CardPage(walk))
            })
        } else {
            body.addArrangedSubview(sources(for: walk))
        }
        body.addArrangedSubview(inviteToWalk(q.target))
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let cover else { return }
        let baseline = cover.convert(cover.bounds, to: scroll).maxY + 14
        let y = min(-100, scroll.contentOffset.y)
        bleed.frame = CGRect(x: 0, y: y, width: scroll.bounds.width, height: baseline-y)
    }
}
