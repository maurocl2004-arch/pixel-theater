import AppKit

let windowWidth = CGFloat(Scene.fullWidth * Scene.scale), rowHeight = CGFloat(Scene.row * Scene.scale)

func age(_ since: Date) -> String {
    let minutes = Int(Date().timeIntervalSince(since) / 60)
    if minutes < 1 { return "now" }
    return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
}

func summary(_ sessions: [Session]) -> String {
    let count = { (states: [State]) in sessions.filter { states.contains($0.state) }.count }
    let parts = [(count([.waiting]), "waiting for you"), (count([.cutoff, .stopped]), "cut off"), (count([.failed]), "failed"),
                 (count([.stuck]), "stuck")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
    if !parts.isEmpty { return parts.joined(separator: ", ") }
    let working = count([.typing, .thinking])
    return working > 0 ? "\(working) working" : sessions.isEmpty ? "Pixel Theater" : "All done"
}

// MARK: - One room

final class SceneView: NSView {
    var picture: Scene? {
        didSet {
            // Many frames are the same as the one before.
            if oldValue?.px != picture?.px { needsDisplay = true }
            if oldValue?.height != picture?.height { invalidateIntrinsicContentSize() }
        }
    }
    override var intrinsicContentSize: NSSize { picture.map { NSSize(width: $0.size.columns * Scene.scale, height: $0.size.rows * Scene.scale) } ?? .zero }

    /// Writes the lines on the board.
    var lines: [ScreenLine] = [] {
        didSet {
            guard lines != oldValue else { return }
            labels.forEach { $0.removeFromSuperview() }
            labels = []
            var y = Scene.ceiling + Scene.screenTop
            for (i, line) in lines.enumerated() {
                if line.isAnswer, i == 0 || !lines[i - 1].isAnswer { y = Scene.ceiling + Scene.screenTop + lines.answerRow! * Scene.row }
                let label = SceneView.label(line)
                label.maximumNumberOfLines = line.rows
                label.cell?.truncatesLastVisibleLine = true
                label.toolTip = line.full
                let indent = !line.isAnswer && lines.contains { $0.seat != nil } ? SceneView.indent : 0
                let left = CGFloat((Scene.side + Scene.screenLeft) * Scene.scale) + indent - 2
                label.frame = NSRect(x: left, y: CGFloat(y * Scene.scale) - 1, width: CGFloat((Scene.side + Scene.screenRight) * Scene.scale) - left,
                                     height: CGFloat(line.rows) * rowHeight + 1)
                addSubview(label, positioned: .below, relativeTo: thought)
                labels.append(label)
                y += line.rows * Scene.row
            }
        }
    }
    private(set) var labels: [NSTextField] = []
    private static let indent: CGFloat = 10

    private static func label(_ line: ScreenLine) -> NSTextField {
        let style = NSMutableParagraphStyle()
        (style.minimumLineHeight, style.maximumLineHeight) = (rowHeight, rowHeight)
        let label = NSTextField(wrappingLabelWithString: ""), font = NSFont.systemFont(ofSize: 11, weight: .medium)
        label.isSelectable = false
        let color = line.isAnswer ? NSColor(srgbRed: 0.12, green: 0.2, blue: 0.42, alpha: 1) : line.died ? NSColor(srgbRed: 1, green: 0.68, blue: 0.36, alpha: 1) : NSColor(white: line.waits ? 0.72 : 1, alpha: 1)
        let text = NSMutableAttributedString(string: line.text, attributes: [.font: font, .paragraphStyle: style, .foregroundColor: color])
        if !line.time.isEmpty {
            text.append(NSAttributedString(string: "  " + line.time.replacingOccurrences(of: " ", with: "\u{a0}"), attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular), .paragraphStyle: style, .foregroundColor: NSColor(white: 0.68, alpha: 1)]))
        }
        label.attributedStringValue = text
        return label
    }

    /// How many rows a line needs on the board.
    static func rows(_ line: ScreenLine, marked: Bool = true) -> Int {
        let width = CGFloat((Scene.screenRight - Scene.screenLeft) * Scene.scale) - (marked ? indent : 0) + 2
        return max(1, Int((label(line).sizeThatFits(NSSize(width: width, height: 1e5)).height / rowHeight).rounded()))
    }

    func line(at point: NSPoint) -> Int? { labels.firstIndex { $0.frame.contains(point) } }

    /// The text in the thought bubble.
    private lazy var thought: NSTextField = {
        let label = NSTextField(labelWithString: "")
        label.font = .systemFont(ofSize: 10, weight: .medium)
        label.textColor = NSColor(srgbRed: 0.12, green: 0.11, blue: 0.15, alpha: 1)
        label.alignment = .center
        addSubview(label)
        return label
    }()
    func width(ofThought text: String) -> Int { Int((text as NSString).size(withAttributes: [.font: thought.font!]).width) / Scene.scale + 5 }
    func show(_ text: String?, at bubble: (x: Int, y: Int, width: Int)?) {
        thought.isHidden = text == nil || bubble == nil
        guard let text, let bubble else { return }
        if thought.stringValue != text { thought.stringValue = text }
        thought.frame = NSRect(x: (bubble.x + Scene.side) * Scene.scale - 2, y: (bubble.y + Scene.ceiling) * Scene.scale + 2, width: bubble.width * Scene.scale + 4, height: 14)
    }

    override var isFlipped: Bool { true }
    // On screen the graphics chip does the enlarging, which halves the work. `draw` is for --snapshot.
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.magnificationFilter = .nearest
        layer?.contents = picture?.surface()
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let image = picture?.image(), let context = NSGraphicsContext.current?.cgContext else { return }
        context.interpolationQuality = .none
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: bounds)
    }
}

/// A text field that gets higher while you type.
final class GrowingField: NSTextField {
    override var intrinsicContentSize: NSSize {
        guard let cell = cell?.copy() as? NSCell else { return super.intrinsicContentSize }
        cell.stringValue = currentEditor()?.string ?? stringValue
        return NSSize(width: NSView.noIntrinsicMetric, height: max(22, cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: preferredMaxLayoutWidth, height: 1e4)).height))
    }
    override func textDidChange(_ notification: Notification) {
        super.textDidChange(notification)
        invalidateIntrinsicContentSize()
    }
}

final class RoomView: NSStackView, NSTextFieldDelegate {
    private let scene = SceneView()
    private let project = NSTextField(labelWithString: ""), detail = NSTextField(labelWithString: "")
    private let task = NSTextField(labelWithString: ""), time = NSTextField(labelWithString: "")
    private let hint = NSTextField(labelWithString: ""), asked = NSTextField(wrappingLabelWithString: "")
    private let request = NSTextField(wrappingLabelWithString: ""), choices = NSStackView(), field = GrowingField()
    private lazy var resumeButton = NSButton(title: "Resume", target: self, action: #selector(resume))
    private lazy var dismissButton = NSButton(title: "Dismiss", target: self, action: #selector(dismissRoom))
    private lazy var okButton = NSButton(title: "OK", target: self, action: #selector(giveOK))
    private var answered: Prompt?, replied: Question?
    private var crew = Crew(), frameNumber = 0
    private var opening = false, wasBusy = false, showsSummary = false
    private var party: Int?
    private var thought: (slot: Int, seat: Int?, text: String, aloud: Bool)?
    /// What the lead says to somebody in another office.
    private var call: (text: String, until: Int, mad: Bool)?
    /// How many frames ago the lead lost it.
    private var mad: Int?
    private var pressed: NSEvent?
    /// The task being dragged, and where on it the pointer is.
    private var dragged: (line: Int, offset: CGFloat)?
    /// The task being changed in the text field.
    private var editing: TeamTask?
    /// The order the user just made, until the transcript has it too.
    private var order: (tasks: [String], until: Date)?
    private(set) var session: Session
    var onDismiss: (Session) -> Void = { _ in }, onFinish: (Session, TeamTask) -> Void = { _, _ in }
    /// Whether the user opened the prompt fields.
    var prompting = false { didSet { if prompting != oldValue { update(session) } } }

    init(_ session: Session, name: String) {
        self.session = session
        leadName = name
        super.init(frame: .zero)
        let width = windowWidth - 24
        project.font = .systemFont(ofSize: 13, weight: .semibold)
        detail.font = .systemFont(ofSize: 12, weight: .medium)
        for label in [task, time, hint] {
            label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            label.textColor = .secondaryLabelColor
        }
        hint.textColor = .labelColor
        for label in [project, task, hint] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        }
        for button in [resumeButton, dismissButton] { button.controlSize = .small }
        for button in [resumeButton, okButton] { button.bezelColor = .controlAccentColor }
        request.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        asked.font = .systemFont(ofSize: 12)
        for label in [request, asked] {
            label.isSelectable = false
            label.preferredMaxLayoutWidth = width
        }
        choices.orientation = .vertical
        choices.alignment = .leading
        choices.spacing = 3
        choices.setHuggingPriority(.required, for: .vertical)
        field.font = .systemFont(ofSize: 12)
        field.preferredMaxLayoutWidth = width
        field.cell?.wraps = true
        field.cell?.isScrollable = false
        field.target = self
        field.action = #selector(submit)
        field.delegate = self
        field.cell?.sendsActionOnEndEditing = false

        let top = NSStackView(views: [project, detail]), bottom = NSStackView(views: [task, time])
        let last = NSStackView(views: [hint, resumeButton, dismissButton])
        let text = NSStackView(views: [top, bottom, asked, choices, request, okButton, field, last])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 6
        text.setCustomSpacing(2, after: top)
        text.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 10, right: 12)
        for line in [top, bottom, last] { line.distribution = .fill }
        for view in [top, bottom, last, choices, okButton, field] { view.widthAnchor.constraint(equalToConstant: width).isActive = true }

        orientation = .vertical
        spacing = 0
        widthAnchor.constraint(equalToConstant: windowWidth).isActive = true
        setHuggingPriority(.required, for: .vertical)
        setViews([scene, text], in: .top)
        scene.setAccessibilityElement(false)
        update(session)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    var boardRows: Int { scene.lines.height }
    var entering: [(look: Int, shirt: Int, carries: Bool, t: Int)] { crew.entering(frameNumber, look: look) }
    func pictureFrame(in view: NSView) -> NSRect { scene.convert(scene.bounds, to: view) }
    var picture: Scene? { scene.picture }

    func update(_ incoming: Session) {
        var new = incoming
        if let order, order.until > Date() { new.tasks = sorted(new.tasks, by: order.tasks) } else { order = nil }
        session = new
        if [.typing, .thinking, .stuck].contains(new.state) { wasBusy = true }
        if new.state == .done, wasBusy {
            wasBusy = false
            celebrate()
        }
        if new.state != .done { showsSummary = false }

        project.stringValue = new.project
        detail.stringValue = new.detail + ((new.state == .typing || new.state == .thinking) && new.steps > 0 ? ", step \(new.steps)" : "")
        task.stringValue = new.task
        time.stringValue = (new.tokens.map { $0.short + " tokens, " } ?? "") + age(new.since)
        toolTip = new.task + (new.resume != nil ? "\nClick to resume it in a new Terminal window" : new.state == .done && !new.summary.isEmpty
            ? "\nClick the office for a summary, or the name to open its Terminal tab" : "\nClick to open its Terminal tab")
        if !new.items.isEmpty {
            toolTip! += "\nIn this room: " + new.items.map { "\($0.item.name) (\($0.since.formatted(.dateTime.day().month())))" }.joined(separator: ", ")
        }
        if let tokens = new.tokens { toolTip! += "\nTokens of this project: " + tokens.explained }
        setAccessibilityLabel(([new.project, new.detail, new.task] + new.tasks.map(\.text) + new.answers.map(\.text)).joined(separator: ", "))

        // During the party everybody stays, and so does what they celebrate.
        if dragged == nil, party == nil || new.state != .done {
            crew.update(team: new.team, items: new.items.map(\.item), resting: new.state == .done ? min(4000, Int(Date().timeIntervalSince(new.since)) * 8) : nil, frame: frameNumber, lead: leadName)
            scene.lines = (showsSummary ? new.summary.map { fitted(ScreenLine(text: $0, full: $0)) } : board(new.tasks))
                + new.answers.map { fitted(ScreenLine(text: shortened($0.text, to: 130), full: $0.question + "\n\n" + $0.text, isAnswer: true)) }
        }

        if new.prompt == nil { answered = nil }
        request.stringValue = new.prompt?.request ?? ""
        request.isHidden = new.prompt == nil || new.prompt == answered
        okButton.isHidden = request.isHidden
        if new.question == nil { replied = nil }
        show(new.question == replied ? nil : new.question)
        resumeButton.isHidden = new.hint == nil
        dismissButton.isHidden = new.resume == nil
        if !opening { setHint(new.hint) }
    }

    func draw(frame: Int) {
        frameNumber = frame
        if let start = party, frame - start > Scene.partyLength {
            party = nil
            update(session)
        }
        think(frame)
        let picture = Scene(state: session.state, look: stableHash(session.id), frame: frame, hour: Calendar.current.component(.hour, from: Date()), crew: crew,
                            items: session.items.map(\.item), screen: scene.lines, doing: session.detail, party: party.map { frame - $0 },
                            thought: thought.map { ($0.seat, scene.width(ofThought: $0.text), $0.aloud) }, decor: Decor(stableHash(session.project), theme), name: leadName, rows: rows, doors: doors, guest: guest, mad: mad)
        scene.picture = picture
        scene.show(thought?.text, at: picture.bubble)
    }

    private func setHint(_ text: String?) {
        hint.stringValue = text ?? ""
        hint.superview?.isHidden = text == nil
    }

    /// Says something for a few seconds.
    private func flash(_ text: String) {
        opening = true
        setHint(text)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self else { return }
            opening = false
            setHint(session.hint)
        }
    }

    private func celebrate() {
        NSSound(named: "Hero")?.play()
        if frameNumber > 0 { party = frameNumber }
    }

    private var look: Int { stableHash(session.id) }
    private var theme: Theme { .of(session.project, title: session.task) }
    let leadName: String
    /// The same in all offices.
    var rows = Scene.boardRows
    /// How far they are open; without a corridor on the left there is no door there.
    var doors: (left: Int?, right: Int) = (nil, 0)
    var guest: Person?
    var canTalk: Bool { party == nil && Talk.reply(session.state) != nil }
    func say(_ text: String, mad: Bool = false) { call = (text, frameNumber + 42, mad) }

    /// Every eleven seconds somebody thinks something for six, preferably somebody on their feet. In a team every other time is a chat.
    private func think(_ frame: Int) {
        mad = nil
        if let call, frame < call.until, canTalk {
            if call.mad { mad = frame + 42 - call.until }
            return thought = (-1, nil, call.text, true)
        }
        let t = frame + look % 90, slot = t / 90, part = t % 90
        guard frame > 0, canTalk, session.state != .waiting else { return thought = nil }
        let team = crew.workers.filter { $0.arrived <= frame } // not those on the stairs
        if slot % 2 == 1, !team.isEmpty, session.state != .stuck {
            let seed = stableHash("\(slot) talk \(session.id)"), people = [(seat: nil as Int?, name: leadName)] + team.map { ($0.seat, $0.name) }
            let a = people[seed % people.count], b = people[(seed + 1) % people.count], lines = (Talk.themed[theme] ?? []) + Talk.team, pick = seed / 5 % (lines.count + 1)
            if pick == lines.count {
                // The lead asks, gets an answer and explodes.
                let b = team[seed % team.count], turn = part / 30
                guard part % 30 < 28 else { return thought = nil }
                if turn == 2 { mad = part - 60 }
                return thought = (slot, turn == 1 ? b.seat : nil, Talk.fill(Talk.weekend(seed: seed / 7)[turn], leadName, b.name), true)
            }
            let line = lines[pick]
            thought = part < 40 ? (slot, a.seat, Talk.fill(line.0, a.name, b.name), true) : (44..<84).contains(part) ? (slot, b.seat, Talk.fill(line.1, a.name, b.name), true) : nil
            return
        }
        guard part < 48 else { return thought = nil }
        guard thought?.slot != slot else { return }
        let seed = stableHash("\(slot) \(session.id)")
        let walking = team.filter { $0.now(frame, roams: true).step != nil }
        let people = session.state == .stuck ? [nil] : walking.isEmpty || seed % 3 == 0 ? [nil] + team.map(Optional.some) : walking.map(Optional.some)
        let who = people[seed / 7 % people.count], rest = crew.lead(frame, look: stableHash(session.id))
        let activity: String
        if let step = who == nil ? rest.step : who!.now(frame, roams: true).step {
            activity = (step.cup ?? step.fetches).map { "\($0)" } ?? (step.carries ? "box" : "walk")
        } else if let who {
            activity = who.task.kind == .inLine ? "line" : who.task.doing ?? session.detail
        } else {
            activity = session.state == .done ? "rest" : session.state == .stuck ? "stuck" : session.detail
        }
        thought = (slot, who?.seat, Thoughts.pick(activity, task: who?.task.text ?? session.tasks.first?.text ?? "", seed: seed / 3), false)
    }

    // MARK: The board

    private func fitted(_ line: ScreenLine) -> ScreenLine {
        var line = line
        line.rows = min(3, SceneView.rows(line, marked: !line.isAnswer && !crew.workers.isEmpty))
        return line
    }

    private func board(_ jobs: [TeamTask]) -> [ScreenLine] {
        let died = session.state == .cutoff || session.state == .stopped
        return jobs.map { job in
            let start = died ? "✕ " : crew.workers.isEmpty && jobs.count > 1 ? "• " : ""
            return fitted(ScreenLine(text: start + [.asked: "", .inLine: "In line: ", .helper: "Helper: "][job.kind]! + shortened(job.text), full: (crew.workers.first { $0.task.text == job.text }.map { $0.name + ": " } ?? "") + job.text,
                                     waits: job.kind == .inLine, died: died, time: job.since.map { age($0) } ?? "", seat: crew.workers.first { $0.task.text == job.text }?.seat))
        }
    }

    private func sorted(_ tasks: [TeamTask], by order: [String]) -> [TeamTask] {
        tasks.enumerated().sorted { (order.firstIndex(of: $0.element.text) ?? 99, $0.offset) < (order.firstIndex(of: $1.element.text) ?? 99, $1.offset) }.map(\.element)
    }

    /// The task on a line, if Claude can still be told something about it. The lines are the tasks in the same order.
    private func job(_ line: Int) -> TeamTask? {
        session.tty != nil && !session.isOver && session.tasks.indices.contains(line) && session.tasks[line].kind != .helper ? session.tasks[line] : nil
    }

    private func taskMenu(_ job: TeamTask) -> NSMenu {
        let menu = NSMenu()
        // Claude Code does not record which of several tasks is finished, so the user can say so. Claude is not told.
        for (title, action, object) in [("Do this first", #selector(give), Order.first.message(job.text)), ("Change this task", #selector(change), job), ("It is done", #selector(finish), job),
                                        ("Remove this task", #selector(give), Order.skip.message(job.text))] as [(String, Selector, Any)] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = object
            menu.addItem(item)
        }
        return menu
    }

    @objc private func give(_ item: NSMenuItem) { if let message = item.representedObject as? String { tell(message) } }
    @objc private func change(_ item: NSMenuItem) {
        guard let job = item.representedObject as? TeamTask else { return }
        edit(job)
        window?.makeKey()
        startTyping()
        // At the end, because adding something is the most likely change.
        field.currentEditor()?.selectedRange = NSRange(location: (job.text as NSString).length, length: 0)
    }

    private func edit(_ job: TeamTask?) {
        editing = job
        field.stringValue = job?.text ?? ""
        field.invalidateIntrinsicContentSize()
        update(session)
    }

    /// Escape leaves the task as it was.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard command == #selector(cancelOperation), editing != nil else { return false }
        edit(nil)
        return true
    }

    @objc private func finish(_ item: NSMenuItem) {
        guard let job = item.representedObject as? TeamTask else { return }
        celebrate()
        onFinish(session, job)
    }

    private func tell(_ message: String, failed: @escaping () -> Void = {}) {
        guard let tab = session.tty else { return }
        send(message, tty: tab) { [weak self] sent in
            if !sent { failed() }
            self?.flash(sent ? "Told Claude" : "Not sent: its prompt is in use. Click to look")
        }
    }

    private func drag(to y: CGFloat) {
        guard let dragged else { return }
        let label = scene.labels[dragged.line]
        label.frame.origin.y = y - dragged.offset
        label.alphaValue = 0.75
    }

    private func drop() {
        guard let line = dragged?.line else { return }
        let middle = scene.labels[line].frame.midY, others = session.tasks.indices.filter { $0 != line }
        let place = others.filter { scene.labels[$0].frame.midY < middle }.count
        dragged = nil
        var tasks = session.tasks
        tasks.insert(tasks.remove(at: line), at: place)
        let changed = place != line
        if changed {
            order = (tasks.map(\.text), Date() + 60)
            tell(Order.sort(tasks.filter { $0.kind != .helper }.map(\.text))) { [weak self] in self?.order = nil }
        }
        scene.lines = []
        update(session)
    }

    // MARK: Answering

    private func show(_ question: Question?) {
        let canType = session.tty != nil && session.prompt == nil && (question != nil || prompting || editing != nil)
        if asked.stringValue != question?.text ?? "" || asked.isHidden != (question == nil) {
            asked.stringValue = question?.text ?? ""
            asked.isHidden = question == nil
            choices.setViews((question?.choices ?? []).enumerated().flatMap { n, choice -> [NSView] in
                let button = NSButton(title: choice.label, target: self, action: #selector(pick)), about = NSTextField(wrappingLabelWithString: choice.about)
                button.tag = n + 1
                button.lineBreakMode = .byTruncatingTail
                button.widthAnchor.constraint(equalToConstant: windowWidth - 24).isActive = true
                about.font = .systemFont(ofSize: 11)
                about.textColor = .secondaryLabelColor
                about.isSelectable = false
                about.preferredMaxLayoutWidth = windowWidth - 24
                return choice.about.isEmpty ? [button] : [button, about]
            }, in: .top)
            choices.isHidden = question?.choices.isEmpty ?? true
        }
        field.isHidden = !canType
        field.placeholderString = question == nil ? "Give \(session.project) a task" : question!.choices.isEmpty ? "Type your answer" : "Or type your own answer"
    }

    @objc private func pick(_ button: NSButton) {
        guard let question = session.question, let list = question.list, let tab = session.tty, replied != question else { return }
        replied = question
        update(session)
        choose(button.tag, in: list, tty: tab) { [weak self] worked in if !worked { self?.failed() } }
    }

    private func failed() {
        replied = nil
        flash("Not sent: it changed in Terminal. Click to look")
        update(session)
    }

    @objc private func submit() {
        let text = field.stringValue, old = editing
        guard !oneLine(text).isEmpty, let tab = session.tty, field.isEnabled else { return }
        if let old, oneLine(text) == old.text { return edit(nil) }
        field.isEnabled = false
        let question = old != nil || session.question == replied ? nil : session.question
        let done = { [weak self] (sent: Bool) in
            guard let self else { return }
            field.isEnabled = true
            guard sent else {
                flash("Not sent: its prompt is in use. Click to look")
                return
            }
            if question != nil { replied = question }
            edit(nil)
            flash("Sent")
        }
        if let question { answer(text, to: question, tty: tab, done: done) } else { send(old.map { Order.change($0.text, to: oneLine(text)) } ?? oneLine(text), tty: tab, done: done) }
    }

    func startTyping() { window?.makeFirstResponder(field) }

    @objc private func giveOK() {
        guard let prompt = session.prompt, let tab = session.tty, prompt != answered else { return }
        answered = prompt
        update(session)
        approve(prompt, tty: tab) { [weak self] worked in
            if !worked { self?.flash("Not sent: the prompt changed. Click to look") }
        }
    }

    // MARK: Opening

    private func open(saying text: String? = nil) {
        // A resumed session takes a few seconds to show up; a second click must not start it twice.
        guard !opening else { return }
        opening = true
        var target = session
        if let text { target.resume? += " " + shellQuote(text) }
        if session.resume != nil { setHint("Opening in Terminal") }
        openInTerminal(target) { [weak self] worked in
            guard let self else { return }
            if !worked { setHint("Could not find its Terminal tab") }
            let wait: TimeInterval = worked && session.resume == nil ? 0 : worked ? 15 : 4
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                guard let self else { return }
                opening = false
                setHint(session.hint)
            }
        }
    }

    /// Picks up the same session where it was cut off.
    @objc private func resume() { session.resume != nil ? open(saying: "continue") : tell("continue") }
    @objc private func dismissRoom() { onDismiss(session) }

    // The whole room is one click target, apart from the buttons and the text field.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return hit is NSButton || hit.isDescendant(of: field) ? hit : self
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { pressed = event }
    override func mouseDragged(with event: NSEvent) {
        let point = scene.convert(event.locationInWindow, from: nil)
        if dragged != nil { return drag(to: point.y) }
        // A few points of slack, so a shaky click still counts as a click.
        guard let start = pressed, hypot(event.locationInWindow.x - start.locationInWindow.x, event.locationInWindow.y - start.locationInWindow.y) > 4 else { return }
        let from = scene.convert(start.locationInWindow, from: nil)
        pressed = nil
        // A task goes up or down the list; anything else moves the window.
        if session.tasks.count > 1, let line = scene.line(at: from), job(line) != nil {
            dragged = (line, from.y - scene.labels[line].frame.minY)
            drag(to: point.y)
        } else {
            window?.performDrag(with: start)
        }
    }
    override func mouseUp(with event: NSEvent) {
        if dragged != nil { return drop() }
        guard pressed != nil, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        pressed = nil
        let point = scene.convert(event.locationInWindow, from: nil)
        if let job = scene.line(at: point).flatMap(job) {
            taskMenu(job).popUp(positioning: nil, at: convert(event.locationInWindow, from: nil), in: self)
        } else if session.state == .done, !session.summary.isEmpty, scene.bounds.contains(point) {
            showsSummary.toggle()
            update(session)
        } else {
            open()
        }
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func accessibilityPerformPress() -> Bool { open(); return true }
}

// MARK: - The window

/// Where the window was put. At the top and bottom the rooms stand in a row, elsewhere they are stacked.
enum Edge: String {
    case top, bottom, left, right, free, freeRow
    var isRow: Bool { self == .top || self == .bottom || self == .freeRow }

    /// The screen edge the pointer is at, or the same layout left floating.
    static func at(_ pointer: NSPoint, in screen: NSRect, was old: Edge) -> Edge {
        let distances: [(Edge, CGFloat)] = [(.left, pointer.x - screen.minX), (.right, screen.maxX - pointer.x),
                                            (.top, screen.maxY - pointer.y), (.bottom, pointer.y - screen.minY)]
        let nearest = distances.min { $0.1 < $1.1 }!
        return nearest.1 < 40 ? nearest.0 : old.isRow ? .freeRow : .free
    }
}

/// The building all offices are in, cut open at the front, with the limits of the plan above it.
final class FloorPlan: NSView {
    struct Office: Equatable { var frame: NSRect, picture: NSRect, wall: Int, height: Int }

    static let wall: CGFloat = 14, spacing: CGFloat = 12, barHeight: CGFloat = 34, roof: CGFloat = 54, ground: CGFloat = 18
    /// Below the name plates, so people fit under the stairs.
    static let entrance: CGFloat = 14
    /// A corridor with its two thin walls.
    static func hall(_ isRow: Bool) -> CGFloat { CGFloat((Hall.columns(hasLift: !isRow) + 4) * Scene.scale) }
    private(set) var offices: [Office] = [], halls: [Hall] = []
    private var hallViews: [SceneView] = []
    private var street: Int { Int((bounds.height - FloorPlan.ground) / 2) }

    func build(_ new: [Office], isRow: Bool) {
        let newHalls = FloorPlan.halls(new, isRow: isRow, street: street)
        guard new != offices || newHalls != halls else { return }
        (offices, halls) = (new, newHalls)
        needsDisplay = true
        while hallViews.count > halls.count { hallViews.removeLast().removeFromSuperview() }
        while hallViews.count < halls.count {
            let view = SceneView()
            view.setAccessibilityElement(false)
            addSubview(view)
            hallViews.append(view)
        }
        for (hall, view) in zip(halls, hallViews) { view.frame = NSRect(x: hall.x * 2, y: hall.y * 2, width: hall.size.columns * 2, height: hall.size.rows * 2) }
    }

    /// Every office has one on its right, with the stairs. In a row it is also the way to the next office; a pile has a lift.
    static func halls(_ offices: [Office], isRow: Bool, street: Int) -> [Hall] {
        offices.enumerated().map { i, office in
            let next = !isRow && i + 1 < offices.count ? Int(offices[i + 1].picture.minY / 2) : street
            return Hall(wall: office.wall, height: office.height, below: next - Int(office.picture.maxY / 2), hasLift: !isRow, hasRightDoor: isRow && i + 1 < offices.count,
                        number: i, floor: isRow ? 1 : offices.count - i, x: Int(office.frame.maxX / 2) + 2, y: Int(office.picture.minY / 2))
        }
    }

    private func lift(_ frame: Int) -> Lift.Moment? { halls.first?.hasLift == true ? Lift(stops: halls.count + 1).now(frame) : nil }

    /// `entering` is who is on the way to each office.
    func traffic(_ frame: Int, entering: [[(look: Int, shirt: Int, carries: Bool, t: Int)]]) -> [Traffic] {
        let lift = lift(frame)
        return zip(halls, entering).map { hall, entering in
            var now = hall.visit(frame)
            for one in entering {
                now.left = max(now.left, Hall.ajar(one.t))
                now.street = max(now.street, Hall.ajar(one.t + Hall.climb))
                guard var step = Hall.walk(hall.toOffice, one.t + Hall.climb) else { continue }
                step.carries = one.carries
                now.people.append(Person(look: one.look, shirt: one.shirt, step: step))
            }
            if let lift, lift.floor == hall.number, let (t, back) = lift.walks {
                now.street = max(now.street, Hall.ajar(back ? t - Hall.climb : t))
                if let step = Hall.walk(back ? hall.toLift.reversed() : hall.toLift, t) { now.people.append(Person(look: lift.look, shirt: lift.look / 60, step: step)) }
            }
            return now
        }
    }

    /// `walls` are the colours of the offices.
    func drawHalls(_ frame: Int, _ traffic: [Traffic], walls: [UInt32]) {
        // The floor of the lift at every stop; the street is out of sight.
        let stops = halls.map { $0.y + Scene.ceiling + $0.wall } + [street + 40], lift = lift(frame)
        var cabin = 0
        if let lift {
            let eased = lift.part * lift.part * (3 - 2 * lift.part), way = stops[lift.to] - stops[lift.from]
            cabin = stops[lift.from] + Int(Double(way) * eased)
        }
        for (i, (hall, view)) in zip(halls, hallViews).enumerated() where i < min(traffic.count, walls.count) {
            let isDown = !hall.hasLift || i == halls.count - 1, outside: UInt32 = !isDown ? 0x4A4652 : daylight == .night ? 0x27335C : 0xA9D8F0
            view.picture = Scene(hall, frame: frame, daylight: daylight, traffic: traffic[i], lift: lift, cabin: cabin - hall.y - Scene.ceiling,
                                 beyond: (walls[i], i + 1 < walls.count ? walls[i + 1] : 0), outside: outside)
        }
    }

    // Everything that is not an office moves the window.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return hit is SceneView || type(of: hit) == NSStackView.self ? self : hit
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }

    var daylight = Daylight.day { didSet { if daylight != oldValue { needsDisplay = true } } }
    var usage: Usage? { didSet { if usage != oldValue { needsDisplay = true } } }
    override var isFlipped: Bool { true }

    private func drawUsage() {
        let limits = [("Session", usage?.session), ("Week", usage?.week)], half = min(bounds.width / 2, windowWidth)
        for (i, (name, limit)) in limits.enumerated() {
            let x = CGFloat(i) * half + 12, width = half - 24
            // "Dec 7 at 3:50am": for the session the time is enough.
            let when = (limit?.resets ?? "").replacingOccurrences(of: i == 0 ? "^.* at " : "^$", with: "", options: .regularExpression)
            let text = limit.map { "\(name) \($0.percent)%" + (when.isEmpty ? "" : ", resets \(when)") } ?? "\(name): not known yet"
            (text as NSString).draw(at: NSPoint(x: x, y: 5), withAttributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium), .foregroundColor: NSColor.secondaryLabelColor])
            NSColor(white: 0.5, alpha: 0.3).setFill()
            NSRect(x: x, y: 21, width: width, height: 6).fill()
            guard let limit else { continue }
            (limit.percent >= 90 ? NSColor.systemRed : limit.percent >= 70 ? .systemOrange : .systemGreen).setFill()
            NSRect(x: x, y: 21, width: (width * CGFloat(min(100, limit.percent)) / 200).rounded() * 2, height: 6).fill()
        }
    }

    /// In the same 2 point pixels as the offices.
    private func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt32) {
        guard w > 0, h > 0 else { return }
        NSColor(srgbRed: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255, blue: CGFloat(c & 255) / 255, alpha: 1).setFill()
        NSRect(x: x * 2, y: y * 2, width: w * 2, height: h * 2).fill()
    }

    private func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt32) {
        fill(x - 1, y - 1, w + 2, h + 2, Scene.line)
        fill(x, y, w, h, c)
    }

    private func bricks(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        let tones: [UInt32] = daylight == .night ? [0x6E3F3A, 0x653833, 0x774640] : [0xA85B4C, 0x9C5244, 0xB56757]
        fill(x, y, w, h, daylight == .night ? 0x4E2C2A : 0x7E4338)
        for (row, top) in stride(from: y, to: y + h, by: 4).enumerated() {
            for (n, left) in stride(from: x - row % 2 * 4, to: x + w, by: 8).enumerated() {
                let from = max(x, left), to = min(x + w, left + 7), c = tones[(row * 5 + n * 3) % 7 % 3]
                fill(from, top, to - from, min(3, y + h - top), c)
                fill(from, top, to - from, 1, Scene.lighter(c, 0.12))
            }
        }
    }

    private func drawSky(_ width: Int, _ top: Int, _ bottom: Int) {
        let night = daylight == .night
        let sky: [UInt32] = night ? [0x141B3A, 0x1B2448, 0x26305C, 0x333E70] : daylight == .day ? [0x7CC4EE, 0x93D0F2, 0xADDDF6, 0xC8E9FA] : [0x7A5A9A, 0xC96A82, 0xEF9270, 0xFAC07C]
        let band = (bottom - top + 3) / 4
        for (i, c) in sky.enumerated() { fill(0, top + i * band, width, min(band, bottom - top - i * band), c) }
        if night {
            for i in 0..<width / 9 { fill((i * 37 + i * i * 11) % width, top + (i * 13) % (bottom - top - 8), 1, 1, i % 3 == 0 ? 0xFFFFFF : 0x9AA6D8) }
            fill(width - 34, top + 3, 5, 7, 0xF6EFC8)
            fill(width - 35, top + 4, 7, 5, 0xF6EFC8)
            fill(width - 33, top + 5, 2, 2, 0xD9D09E)
        } else {
            let low = daylight == .day ? 2 : 8
            fill(width - 36, top + low + 1, 9, 7, daylight == .day ? 0xFFE27A : 0xFF8A5C)
            fill(width - 35, top + low, 7, 9, daylight == .day ? 0xFFE27A : 0xFF8A5C)
            for x in stride(from: 52, to: width - 50, by: 97) {
                fill(x, top + 5, 20, 3, 0xFFFFFF)
                fill(x + 4, top + 3, 9, 2, 0xFFFFFF)
                fill(x + 2, top + 8, 14, 1, 0xDCEEF8)
            }
        }
        // The rest of the city.
        for (i, x) in stride(from: 0, to: width, by: 11).enumerated() {
            let h = 5 + (i * 7 + i * i * 3) % 9, c: UInt32 = night ? 0x10162E : daylight == .day ? 0x8FB9D2 : 0x8E5570
            fill(x, bottom - h, 11, h, c)
            for k in 0..<h / 3 where (i + k) % 2 == 0 { fill(x + 2 + k % 2 * 4, bottom - h + 2 + k * 3, 2, 1, night ? 0xFFD95A : Scene.lighter(c, 0.2)) }
        }
    }

    /// What stands on the roof, with its feet at `y`.
    private func drawRoof(_ width: Int, _ y: Int) {
        // A water tower
        for x in [15, 21, 27] { fill(x, y - 7, 1, 7, 0x3A2A22) }
        block(14, y - 16, 15, 9, 0x9E6439)
        for x in stride(from: 16, to: 29, by: 3) { fill(x, y - 16, 1, 9, 0x7A4828) }
        fill(14, y - 13, 15, 1, 0x5A6278)
        for i in 0..<4 { fill(14 + i * 2, y - 17 - i, 15 - i * 4, 1, i == 3 ? Scene.line : 0x6A7286) }
        // The air conditioning
        block(48, y - 7, 14, 7, 0xB9BFCA)
        fill(48, y - 7, 14, 1, 0xE0E4EA)
        for row in [4, 2] { fill(50, y - row - 1, 5, 1, 0x6A7286) }
        block(57, y - 5, 3, 3, 0x475066)
        // An aerial
        let mast = width / 2 + 8
        fill(mast, y - 18, 1, 18, 0x5A6278)
        for (i, w) in [9, 7, 5].enumerated() { fill(mast - w / 2, y - 15 + i * 3, w, 1, 0x8F98AE) }
        fill(mast - 1, y - 20, 3, 2, 0xFF4D4D)
        // A terrace
        let table = width - 62
        fill(table + 8, y - 12, 1, 12, 0xD9D5CA)
        for i in 0..<4 { fill(table + 5 - i * 2, y - 14 + i, 7 + i * 4, 1, i % 2 == 0 ? 0xE5484D : 0xF2EFE4) }
        fill(table + 4, y - 5, 9, 1, 0x9E6439)
        for x in [table - 2, table + 17] { block(x, y - 3, 3, 3, 0x2F8F83) }
        for x in [width - 22, width - 14] {
            block(x, y - 3, 5, 3, 0xC8643C)
            fill(x - 1, y - 7, 7, 3, 0x4FA85A)
            fill(x + 1, y - 9, 3, 2, 0x6DC06B)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        drawUsage()
        let width = Int(bounds.width / 2), top = Int(FloorPlan.barHeight / 2), roof = top + Int(FloorPlan.roof / 2)
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        drawSky(width, top, roof)
        bricks(0, roof, width, street - roof)
        for x in [0, width - 1] { fill(x, roof, 1, street - roof, Scene.line) }
        for office in offices {
            let x = Int(office.frame.minX / 2), w = Int(office.frame.width / 2), up = Int(office.picture.minY / 2), down = Int(office.picture.maxY / 2)
            let isLast = office.frame.maxY >= (offices.map(\.frame.maxY).max() ?? 0) - 1 || offices.allSatisfy { $0.frame.minY == office.frame.minY }
            let end = isLast ? street : Int(office.frame.maxY / 2)
            fill(x - 1, up - 1, w + 2, end - up + 1, Scene.line)
            // The name plate: plain, so it is easy to read.
            fill(x, down, w, end - down, dark ? 0x2B282D : 0xF3EEE8)
            fill(x, down, w, 1, Scene.line)
            fill(x, down + 1, w, 1, dark ? 0x57525C : 0xFFFFFF)
            if !isLast { slab(end, width) }
        }
        for hall in halls { fill(hall.x - 2, hall.y - 1, hall.size.columns + 4, hall.size.rows + 1, Scene.line) }
        slab(roof - 5, width)
        drawRoof(width, roof - 6)
        // The street
        fill(0, street, width, 1, Scene.line)
        let light = daylight == .night ? 0.55 : 1
        fill(0, street + 1, width, 3, Scene.shade(0xC3BEB4, light))
        for x in stride(from: 6, to: width, by: 14) { fill(x, street + 1, 1, 3, Scene.shade(0x9E998F, light)) }
        fill(0, street + 4, width, 1, Scene.shade(0x8A857C, light))
        fill(0, street + 5, width, 4, Scene.shade(0x4A4C55, light))
        for x in stride(from: 4, to: width, by: 16) { fill(x, street + 7, 8, 1, Scene.shade(0xE8E2CC, light)) }
    }

    /// The concrete between two floors, all the way through the building.
    private func slab(_ y: Int, _ width: Int) {
        let light = daylight == .night ? 0.7 : 1
        fill(0, y - 1, width, Int(FloorPlan.spacing / 2) + 1, Scene.line)
        fill(0, y, width, 4, Scene.shade(0xB4B2AE, light))
        fill(0, y, width, 1, Scene.shade(0xDAD8D2, light))
        fill(0, y + 3, width, 1, Scene.shade(0x8C8A88, light))
        for x in stride(from: 21, to: width, by: 42) { fill(x, y, 1, 4, Scene.shade(0x8C8A88, light)) }
    }
}

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: windowWidth, height: 100),
                        styleMask: [.titled, .closable, .miniaturizable, .resizable, .utilityWindow, .nonactivatingPanel], backing: .buffered, defer: false)
    private let rooms = NSStackView(), page = FloorPlan(), scroll = NSScrollView()
    private let empty = NSTextField(wrappingLabelWithString: "Nobody is in. Run claude in Terminal and a desk appears here.")
    private let scanner = Scanner(), queue = DispatchQueue(label: "scan", qos: .utility)
    private let counter = TokenCounter(), total = NSTextField(labelWithString: "")
    private var book: TokenBook?
    private var frameNumber = 0
    /// How much bigger or smaller than normal everything is drawn.
    private var zoom = UserDefaults.standard.object(forKey: "zoom") as? CGFloat ?? 1 {
        didSet {
            scroll.magnification = zoom
            if !demo { UserDefaults.standard.set(zoom, forKey: "zoom") }
        }
    }
    /// The part of the office that fits in the window, at normal size.
    private var shown = NSSize(width: windowWidth, height: 100)
    private var edge = Edge(rawValue: UserDefaults.standard.string(forKey: "edge") ?? "") ?? .right
    let demo: Bool

    init(demo: Bool) { self.demo = demo }

    private func dismissKey(_ s: Session) -> String { "\(s.id)@\(Int(s.since.timeIntervalSince1970))" }

    func applicationDidFinishLaunching(_ notification: Notification) {
        pin(UserDefaults.standard.bool(forKey: "pinned"))
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        NSApp.mainMenu = App.editMenu()
        panel.delegate = self

        arrange()
        rooms.translatesAutoresizingMaskIntoConstraints = false
        page.addSubview(rooms)
        NSLayoutConstraint.activate([rooms.topAnchor.constraint(equalTo: page.topAnchor, constant: FloorPlan.barHeight + FloorPlan.roof),
                                     rooms.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: FloorPlan.wall)])
        empty.alignment = .center
        empty.preferredMaxLayoutWidth = windowWidth - 60
        empty.heightAnchor.constraint(equalToConstant: 80).isActive = true
        empty.widthAnchor.constraint(equalToConstant: windowWidth).isActive = true
        scroll.documentView = page
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.magnification = zoom
        scroll.wantsLayer = true
        panel.contentView = scroll
        total.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        total.textColor = .secondaryLabelColor
        let corner = NSTitlebarAccessoryViewController()
        let write = NSButton(image: NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: "Give a task")!, target: self, action: #selector(togglePrompts))
        write.isBordered = false
        write.toolTip = "Give a task to a running session"
        pinButton.target = self
        pinButton.action = #selector(togglePin)
        pinButton.isBordered = false
        corner.view = NSStackView(views: [total, write, pinButton])
        (corner.view as! NSStackView).edgeInsets = NSEdgeInsets(top: 0, left: 4, bottom: 0, right: 8)
        corner.layoutAttribute = .right
        panel.addTitlebarAccessoryViewController(corner)

        show(demo ? App.demoSessions() : scanner.scan())
        if demo { page.usage = Usage("Current session: 38% used · resets Jan 7 at 3:50am\nCurrent week (all models): 72% used · resets Jan 9 at 7pm") }
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: screen.maxX - panel.frame.width, y: screen.maxY))
        }
        // Puts it back where it was last time, if there was one.
        if !demo { panel.setFrameAutosaveName("office") }
        fit()
        if let flag = arguments.firstIndex(of: "--snapshot"), arguments.count > flag + 1 {
            snapshot(to: arguments[flag + 1])
            NSApp.terminate(nil)
        }
        panel.orderFrontRegardless()

        Timer.scheduledTimer(withTimeInterval: 0.125, repeats: true) { [weak self] _ in self?.animate() }
        guard !demo else { return }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
        refreshUsage()
        Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.refreshUsage() }
    }

    /// `--snapshot file.png` saves what the window shows and quits, for checking the art without screen recording rights.
    func snapshot(to path: String) {
        page.wantsLayer = true
        panel.effectiveAppearance.performAsCurrentDrawingAppearance {
            page.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
        guard let bitmap = page.bitmapImageRepForCachingDisplay(in: page.bounds) else { return }
        page.cacheDisplay(in: page.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }

    /// A click on the Dock icon brings it back after the yellow button.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        panel.deminiaturize(nil)
        panel.orderFrontRegardless()
        return false
    }

    // MARK: Placing

    func windowDidMove(_ notification: Notification) {
        // Only when the user drags it, not when fit() or a changed display moves it.
        guard NSEvent.pressedMouseButtons & 1 == 1, !panel.inLiveResize else { return }
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        perform(#selector(dropped), with: nil, afterDelay: 0.1, inModes: [.common])
    }

    /// Dragging an edge or corner scales the office. The window keeps its proportions, so the width says it all.
    func windowDidResize(_ notification: Notification) {
        if panel.inLiveResize { zoom = scroll.frame.width / shown.width }
    }
    func windowDidEndLiveResize(_ notification: Notification) { DispatchQueue.main.async { self.fit() } }

    /// The green button: from normal to double size, or as big as the screen allows, and back.
    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool {
        if zoom == 1, let screen = panel.screen?.visibleFrame {
            let room = panel.contentRect(forFrameRect: screen).size
            zoom = max(0.5, min(2, room.width / page.frame.width, room.height / page.frame.height))
        } else {
            zoom = 1
        }
        fit()
        return false
    }

    @objc private func dropped() {
        guard NSEvent.pressedMouseButtons & 1 == 0 else {
            return perform(#selector(dropped), with: nil, afterDelay: 0.1, inModes: [.common])
        }
        let pointer = NSEvent.mouseLocation
        guard let screen = (NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? panel.screen)?.visibleFrame else { return }
        place(Edge.at(pointer, in: screen, was: edge), near: pointer, in: screen)
    }

    func place(_ new: Edge, near pointer: NSPoint, in screen: NSRect) {
        let turned = new.isRow != edge.isRow
        edge = new
        if !demo { UserDefaults.standard.set(new.rawValue, forKey: "edge") }
        arrange()
        var frame = NSRect(origin: panel.frame.origin, size: wantedSize(in: screen))
        frame.origin.y = panel.frame.maxY - frame.height
        // After turning, the window would no longer be under the pointer.
        if turned { frame.origin = NSPoint(x: pointer.x - frame.width / 2, y: pointer.y - frame.height / 2) }
        switch new {
        case .top: frame.origin.y = screen.maxY - frame.height
        case .bottom: frame.origin.y = screen.minY
        case .left: frame.origin.x = screen.minX
        case .right: frame.origin.x = screen.maxX - frame.width
        case .free, .freeRow: break
        }
        panel.setFrame(App.inside(screen, frame), display: true)
    }

    private static func inside(_ screen: NSRect, _ frame: NSRect) -> NSRect {
        var frame = frame
        frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - frame.width))
        frame.origin.y = max(screen.minY, min(frame.minY, screen.maxY - frame.height))
        return frame
    }

    private func arrange() {
        rooms.orientation = edge.isRow ? .horizontal : .vertical
        rooms.alignment = edge.isRow ? .top : .leading
        rooms.spacing = edge.isRow ? FloorPlan.hall(true) : FloorPlan.spacing
    }

    private func wantedSize(in screen: NSRect) -> NSSize {
        // macOS changes this by itself when a mouse is connected, and wide bars would cover part of the rooms.
        scroll.scrollerStyle = .overlay
        page.layoutSubtreeIfNeeded()
        let all = rooms.arrangedSubviews.compactMap { $0 as? RoomView }
        let office = rooms.fittingSize, beside = all.isEmpty ? 0 : FloorPlan.hall(edge.isRow)
        let size = NSSize(width: office.width + beside + 2 * FloorPlan.wall, height: office.height + FloorPlan.barHeight + FloorPlan.roof + FloorPlan.entrance + FloorPlan.ground)
        page.setFrameSize(size)
        page.layoutSubtreeIfNeeded()
        page.daylight = Daylight(hour: Calendar.current.component(.hour, from: Date()))
        page.build(all.map { .init(frame: $0.convert($0.bounds, to: page), picture: $0.pictureFrame(in: page), wall: $0.picture?.wall ?? 0, height: $0.picture?.height ?? 0) }, isRow: edge.isRow)
        drawHalls()
        let outer = panel.frameRect(forContentRect: NSRect(x: 0, y: 0, width: (size.width * zoom).rounded(), height: (size.height * zoom).rounded())).size
        let fitting = NSSize(width: min(outer.width, screen.width), height: min(outer.height, screen.height))
        let content = panel.contentRect(forFrameRect: NSRect(origin: .zero, size: fitting)).size
        shown = NSSize(width: content.width / zoom, height: content.height / zoom)
        panel.contentAspectRatio = content
        panel.contentMinSize = NSSize(width: shown.width * 0.5, height: shown.height * 0.5)
        panel.contentMaxSize = NSSize(width: shown.width * 3, height: shown.height * 3)
        return fitting
    }

    // MARK: Content

    private func refresh() {
        queue.async { [weak self] in
            guard let found = self?.scanner.scan() else { return }
            DispatchQueue.main.async { self?.show(found) }
            guard let book = self?.counter.count() else { return }
            DispatchQueue.main.async { self?.show(book) }
        }
    }

    private func show(_ new: TokenBook) {
        book = new
        total.stringValue = "Total \(new.total.short) tokens"
        // The title bar does not follow the size of the text by itself.
        if let corner = total.superview { corner.setFrameSize(NSSize(width: corner.fittingSize.width, height: corner.frame.height)) }
        total.toolTip = "Tokens of all projects: \(new.total.explained)\n" + new.list.joined(separator: "\n")
    }

    private func animate() {
        guard panel.occlusionState.contains(.visible), !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        frameNumber += 1
        chat()
        drawRooms()
    }

    /// Every half a minute one office asks another how it is going, or whether it is weekend yet.
    private func chat() {
        let part = frameNumber % 240, seed = stableHash("call \(frameNumber / 240)")
        if part == 100 {
            let able = rooms.arrangedSubviews.compactMap { $0 as? RoomView }.filter(\.canTalk)
            guard able.count > 1 else { return call = nil }
            let first = seed % able.count
            call = (able[first], able[(first + 1 + seed / 7 % (able.count - 1)) % able.count])
            guard let (a, b) = call else { return }
            // Not somebody who needs you or is stuck: that has to stay easy to see.
            weekend = seed / 13 % 8 == 0 && [.typing, .thinking, .done].contains(a.session.state) ? Talk.weekend(seed: seed / 17) : nil
            a.say(Talk.fill(weekend?[0] ?? Talk.hello[seed / 3 % Talk.hello.count], a.leadName, b.leadName))
        } else if part == 146, let (a, b) = call {
            guard b.canTalk, let replies = Talk.reply(b.session.state) else { return call = nil }
            b.say(Talk.fill(weekend?[1] ?? replies[seed / 11 % replies.count], a.leadName, b.leadName))
        } else if part == 192, let (a, _) = call {
            if let weekend, [.typing, .thinking, .done].contains(a.session.state) { a.say(weekend[2], mad: true) }
            call = nil
        }
    }
    private var call: (from: RoomView, to: RoomView)?, weekend: [String]?

    private func drawRooms() {
        let all = rooms.arrangedSubviews.compactMap { $0 as? RoomView }, traffic = page.traffic(frameNumber, entering: all.map(\.entering))
        // The fullest board decides how high they all are.
        let rows = max(Scene.boardRows, all.map(\.boardRows).max() ?? 0), isNew = all.contains { $0.rows != rows }
        for (i, room) in all.enumerated() {
            room.rows = rows
            room.doors = (edge.isRow && i > 0 ? i <= traffic.count ? traffic[i - 1].right : 0 : nil, i < traffic.count ? traffic[i].left : 0)
            room.guest = i > 0 && i <= traffic.count ? traffic[i - 1].guest : nil
            room.draw(frame: frameNumber)
        }
        if isNew { fit() } else { drawHalls() }
    }

    private func drawHalls() {
        let all = rooms.arrangedSubviews.compactMap { $0 as? RoomView }
        page.drawHalls(frameNumber, page.traffic(frameNumber, entering: all.map(\.entering)), walls: all.map { Scene.wall($0.session.state) })
    }

    func show(_ all: [Session]) {
        let dismissed = Set(UserDefaults.standard.stringArray(forKey: "dismissed") ?? [])
        // Once a session is done its list starts over, so the same task can be asked again.
        let over = all.filter { $0.state == .done }.map(\.id)
        if finished.contains(where: { key in over.contains(where: key.hasPrefix) }) { finished.removeAll { key in over.contains(where: key.hasPrefix) } }
        let sessions = all.filter { $0.resume == nil || !dismissed.contains(dismissKey($0)) }.map { session in
            var session = session
            session.tokens = book?.projects[session.folder] ?? session.tokens
            session.tasks = session.tasks.filter { !finished.contains(finishKey($0, session)) }
            return session
        }
        panel.title = summary(sessions)

        let old = Dictionary(uniqueKeysWithValues: rooms.arrangedSubviews.compactMap { $0 as? RoomView }.map { ($0.session.id, $0) })
        var names = old.values.map(\.leadName)
        let views: [NSView] = sessions.map { session in
            if let room = old[session.id] { room.update(session); return room }
            let room = RoomView(session, name: Talk.name(stableHash(session.id), not: names))
            names.append(room.leadName)
            room.prompting = prompting
            room.onDismiss = { [weak self] in self?.dismiss($0) }
            room.onFinish = { [weak self] in self?.finish($1, of: $0) }
            return room
        }
        let wanted = views.isEmpty ? [empty] : views
        if wanted != rooms.arrangedSubviews { rooms.setViews(wanted, in: .top) }
        drawRooms()
        fit()
    }

    /// Tasks the user took off the board.
    private var finished = UserDefaults.standard.stringArray(forKey: "finished") ?? [] {
        didSet { UserDefaults.standard.set(finished, forKey: "finished") }
    }
    private func finishKey(_ task: TeamTask, _ session: Session) -> String { session.id + "@" + task.text }
    private func finish(_ task: TeamTask, of session: Session) {
        finished = Array((finished + [finishKey(task, session)]).suffix(100))
        demo ? show(App.demoSessions()) : refresh()
    }

    private let pinButton = NSButton(title: "", target: nil, action: nil)
    @objc private func togglePin() {
        let on = panel.level == .normal
        if !demo { UserDefaults.standard.set(on, forKey: "pinned") }
        pin(on)
    }

    /// On top of every other program, or a window like any other.
    private func pin(_ on: Bool) {
        panel.isFloatingPanel = on
        panel.level = on ? .floating : .normal
        panel.collectionBehavior = on ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.managed]
        pinButton.image = NSImage(systemSymbolName: on ? "pin.fill" : "pin", accessibilityDescription: "Keep on top")
        pinButton.toolTip = on ? "Stays on top. Click to let it go behind other windows" : "Click to keep it on top of other windows"
    }

    private var prompting = false
    @objc private func togglePrompts() {
        prompting.toggle()
        let all = rooms.arrangedSubviews.compactMap { $0 as? RoomView }
        all.forEach { $0.prompting = prompting }
        fit()
        guard prompting, let first = all.first(where: { $0.session.tty != nil }) else { return }
        panel.makeKey()
        first.startTyping()
    }

    private func refreshUsage() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let usage = Usage.ask() else { return }
            DispatchQueue.main.async { self?.page.usage = usage }
        }
    }

    /// There is no menu bar to see, but without this menu copy and paste do not work in the text fields.
    static func editMenu() -> NSMenu {
        let main = NSMenu(), item = NSMenuItem(), edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        item.submenu = edit
        main.addItem(item)
        return main
    }

    private func dismiss(_ session: Session) {
        // Only the last 100: closed sessions leave by themselves after a day.
        let kept = (UserDefaults.standard.stringArray(forKey: "dismissed") ?? []) + [dismissKey(session)]
        UserDefaults.standard.set(Array(kept.suffix(100)), forKey: "dismissed")
        demo ? show(App.demoSessions()) : refresh()
    }

    /// Follows the content, growing away from the edge the window sits on.
    private func fit() {
        guard !panel.inLiveResize, !panel.isMiniaturized, NSEvent.pressedMouseButtons == 0, let screen = (panel.screen ?? NSScreen.main)?.visibleFrame else { return }
        let size = wantedSize(in: screen)
        guard size != panel.frame.size else { return }
        let frame = NSRect(x: edge == .right ? panel.frame.maxX - size.width : panel.frame.minX,
                           y: edge == .bottom ? panel.frame.minY : panel.frame.maxY - size.height, width: size.width, height: size.height)
        panel.setFrame(App.inside(screen, frame), display: true)
    }

    static func demoSessions() -> [Session] {
        let examples: [(State, String, String, String)] = [
            (.typing, "Writing code", "recipe-app", "Weekly menu planner"),
            (.thinking, "Thinking", "short-film", "Cut the opening scene"),
            (.waiting, "Needs your OK: Bash", "portfolio", "Compress the hero video"),
            (.stuck, "Stuck? Nothing is moving", "garden-shop", "Contact form"),
            (.cutoff, "Cut off, no connection", "boat-rental", "Booking page"),
            (.stopped, "Terminal closed mid-task", "price-calculator", "Show three price options next to each other"),
            (.failed, "Usage limit, resets 10:10pm", "museum-guide", "Gallery layout"),
            (.done, "Done", "pixel-theater", "Pixel office window"),
            (.waiting, "Has a question", "travel-blog", "Front page"),
        ]
        return examples.enumerated().map { i, e in
            let tasks = e.0 == .done ? [] : e.0 != .typing && e.0 != .cutoff ? [TeamTask(text: e.3, kind: .asked, since: Date(timeIntervalSinceNow: -900))] : [
                TeamTask(text: "Add a shopping list for each day of the week to the menu, and make it possible to tick off what is already in the kitchen so nobody buys milk twice", kind: .asked, since: Date(timeIntervalSinceNow: -2500)),
                TeamTask(text: "Make the shopping list printable", kind: .asked),
                TeamTask(text: "Compare three map libraries", kind: .helper, doing: "Searching the web"),
                TeamTask(text: "Change the login button", kind: .inLine),
            ]
            return Session(id: "demo-\(i * 37)", project: e.2, task: e.3, state: e.0, detail: e.1, since: Date(timeIntervalSinceNow: Double(-i * 190)),
                    resume: e.0 == .stopped ? "echo This is only a demo" : nil,
                    hint: e.0 == .cutoff ? continueHint : e.0 == .stopped ? resumeHint : nil, tasks: tasks, isOver: e.0 == .done, steps: 14 + i * 9,
                    summary: e.0 == .done ? ["The office window is finished and tested.", "Changed: Scene.swift, main.swift"] : [],
                    answers: e.0 == .done ? [Answer(question: "Does it also work on a second screen?", text: "Yes. Drag the window to any screen, and it stays there.")] : [],
                    items: Item.allCases.prefix(e.0 == .typing || e.0 == .done ? 99 : i + 3).map { Keepsake(item: $0, since: Date()) },
                    tokens: Tokens(written: 41_000 * (i + 1), read: 380_000 * (8 - i), reread: 0),
                    prompt: e.1.hasPrefix("Needs") ? Prompt(request: "Bash command\nCompress the hero video\nffmpeg -i hero.mov -crf 26 hero.mp4\nDo you want to proceed?", screen: "") : nil,
                    question: e.1 != "Has a question" ? nil : Question(text: "Which photo goes on the front page?", choices: [
                        .init(label: "The couple on the beach", about: "Warm light, works on phones."), .init(label: "The drone shot", about: "Wide, best on a big screen.")], list: nil))
        }
    }
}

// MARK: - Start

let arguments = CommandLine.arguments
if arguments.contains("--test") {
    selfTest()
} else if arguments.contains("--list") {
    for s in Scanner().scan() {
        print("\(s.state.rawValue)\t\(s.project)\t\(s.detail)\t\(age(s.since))\t\(s.task)\(s.resume.map { "\n\t" + $0 } ?? "")")
        if let p = s.prompt { print("\tasks: \(p.request)") }
        for t in s.tasks { print("\t- \(t.kind): \(t.text.prefix(100))") }
        for a in s.answers { print("\t? \(a.question.prefix(100))\n\t= \(shortened(a.text, to: 130))") }
    }
    let book = TokenCounter().count()
    print((book.list + ["Total: \(book.total.short) tokens (\(book.total.explained))"]).joined(separator: "\n"))
} else {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let delegate = App(demo: arguments.contains("--demo"))
    app.delegate = delegate
    app.run()
}
