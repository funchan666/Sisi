import UIKit

final class TodayPage: HuntPage {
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
        let useOrange = traitCollection.userInterfaceStyle == .dark
        let walk = book.current()
        let q = walk.quest
        today = q.day
        foreground = q.target.foreground
        setNeedsStatusBarAppearanceUpdate()
        bleed.backgroundColor = q.target.color
        let mark = Print.link("Back", ink: foreground, icon: "Return") { [weak self] in self?.pop() }
        let album = Print.link("My book", ink: foreground) { [weak self] in self?.push(BookPage()) }
        album.contentHorizontalAlignment = .right
        let mast = adaptive([mark, album])
        mast.alignment = .fill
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
        let title = walk.complete ? "Today’s card is ready" : "Today’s walk"
        let count = Print.text("\(walk.finds.count) / 3", size: 17, weight: .bold, mono: true)
        count.textAlignment = .right
        count.setContentHuggingPriority(.required, for: .horizontal)
        let status = Print.column([Print.display(title, size: 25), count], gap: 4)
        count.textAlignment = .left
        let notes = Print.column([status], gap: 5)
        if !walk.complete {
            let prompt = walk.finds.isEmpty ? "Find three shades of \(q.name.lowercased()). " : ""
            notes.addArrangedSubview(Print.text(prompt + q.clue))
        }
        body.addArrangedSubview(notes)
        if walk.complete {
            body.addArrangedSubview(Print.button("View color card", orange: useOrange) { [weak self] in
                self?.push(CardPage(walk))
            })
        } else {
            let options = sources(for: walk)
            let add = Print.button("Add a photo", orange: useOrange) { [weak self] in
                guard let self else { return }
                if self.today != ColorQuest.today().day { self.refresh(); return }
                if options.superview != nil {
                    options.removeFromSuperview()
                    return
                }
                guard let addIndex = self.body.arrangedSubviews.firstIndex(where: { $0.accessibilityIdentifier == "today.add" }) else { return }
                self.body.insertArrangedSubview(options, at: addIndex + 1)
                self.view.layoutIfNeeded()
                self.reveal(options)
                self.scroll.scrollRectToVisible(options.convert(options.bounds, to: self.scroll),
                                                animated: !UIAccessibility.isReduceMotionEnabled)
                UIAccessibility.post(notification: .layoutChanged, argument: options.arrangedSubviews.first)
            }
            add.accessibilityIdentifier = "today.add"
            body.addArrangedSubview(add)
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
