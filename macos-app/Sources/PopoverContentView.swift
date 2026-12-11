import Cocoa

final class ProfileRowView: NSStackView {
    let folder: String
    private let tile: TileView
    private let name = UI.label("", weight: .semibold)
    private let status = UI.label("", size: 11.5, color: .secondaryLabelColor)
    private let dot = StatusDot(filled: false)
    private let five = QuotaColumn(), week = QuotaColumn()
    private let action: ClosureButton

    init(folder: String, model: ProfileRowModel, letter: String, hex: String, showLeft: Bool, onAction: @escaping () -> Void) {
        self.folder = folder
        tile = TileView(letter: letter, hex: hex)
        action = ClosureButton(symbol: "play", label: "", onClick: onAction)
        super.init(frame: .zero)
        orientation = .horizontal
        alignment = .centerY
        distribution = .fill
        spacing = 10
        edgeInsets = UI.insets()
        UI.fix(self, height: UI.rowHeight)
        status.lineBreakMode = .byTruncatingTail
        let names = UI.column([name, UI.row([dot, status], spacing: 5)], spacing: 1)
        UI.flexible(names)
        for view in [tile, names, five, week, action] as [NSView] {
            addArrangedSubview(view)
        }
        update(model: model, letter: letter, hex: hex, showLeft: showLeft)
    }

    required init?(coder: NSCoder) { nil }

    // In place, so a refresh neither flickers nor takes keyboard focus off the row's button.
    func update(model: ProfileRowModel, letter: String, hex: String, showLeft: Bool) {
        tile.set(letter: letter, hex: hex)
        name.stringValue = model.name
        name.toolTip = model.name
        status.stringValue = model.status
        status.toolTip = model.sameAccountAs.map { "Same account as \($0)" }
        dot.filled = model.isRunning
        five.set(model.fiveHour, spoken: QuotaColumn.spoken(owner: model.name, window: "5 hour", cell: model.fiveHour, showLeft: showLeft))
        week.set(model.week, spoken: QuotaColumn.spoken(owner: model.name, window: "weekly", cell: model.week, showLeft: showLeft))
        five.toolTip = model.fiveHourReset.isEmpty ? nil : model.fiveHourReset
        week.toolTip = model.weekReset.isEmpty ? nil : model.weekReset
        let running = model.action == .bringToFront
        let label = running ? "Bring \(model.name) to front" : "Open \(model.name)"
        action.image = UI.symbol(running ? "arrow.up.forward" : "play", description: label)
        action.toolTip = label
        action.setAccessibilityLabel(label)
    }
}

// The button shows the action and the line under the name shows the state.
final class VPNRowView: NSStackView {
    let id: String
    private let name = UI.label("", weight: .semibold)
    private let status = UI.label("", size: 11.5, color: .secondaryLabelColor)
    private let dot = StatusDot(filled: false)
    private let button = ClosureButton(symbol: "play", label: "")

    init(_ row: VPNPanelRow, onAction: @escaping (String) -> Void) {
        id = row.id
        super.init(frame: .zero)
        orientation = .horizontal
        alignment = .centerY
        distribution = .fill
        spacing = 10
        edgeInsets = UI.insets()
        UI.fix(self, height: UI.rowHeight)
        name.lineBreakMode = .byTruncatingTail
        status.lineBreakMode = .byTruncatingTail
        let names = UI.column([name, UI.row([dot, status], spacing: 5)], spacing: 1)
        UI.flexible(names)
        let id = row.id
        button.onClick = { onAction(id) }
        for view in [TileView(symbol: "lock.shield", hex: ProfileTint.graphite), names, button] as [NSView] {
            addArrangedSubview(view)
        }
        update(row)
    }

    required init?(coder: NSCoder) { nil }

    func update(_ row: VPNPanelRow) {
        name.stringValue = row.name
        name.toolTip = row.name
        status.stringValue = row.model.detail
        status.textColor = row.model.warns ? UI.warn : .secondaryLabelColor
        dot.filled = row.model.isUp
        let symbol: String, label: String
        switch row.model.action {
        case .connect:    (symbol, label) = ("play", "Connect \(row.name)")
        case .disconnect: (symbol, label) = ("stop", "Disconnect \(row.name)")
        case .wait:       (symbol, label) = ("ellipsis", "\(row.name) is changing, please wait")
        case .openApp:    (symbol, label) = ("arrow.up.forward.app", "Open the VPN app for \(row.name)")
        }
        button.image = UI.symbol(symbol, description: label)
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.isEnabled = row.model.action != .wait
    }
}

// The stack is the scroll view's document, so the panel can grow up to its limit and then scroll.
// One named window under a profile or tool row.
final class QuotaLineRowView: NSStackView {
    private let name = UI.label("", size: 12)
    private let reset = UI.label("", size: 10.5, color: .secondaryLabelColor)
    private let column = QuotaColumn()

    init(_ quota: QuotaLine, owner: String, showLeft: Bool) {
        super.init(frame: .zero)
        orientation = .horizontal
        alignment = .centerY
        distribution = .fill
        spacing = 10
        edgeInsets = UI.insets()
        UI.fix(self, height: UI.subRowHeight)
        name.lineBreakMode = .byTruncatingTail
        UI.flexible(name)
        reset.alignment = .right
        UI.fix(reset, width: 78)
        for view in [UI.gap(width: UI.tileSize), name, reset, column, UI.gap(width: UI.actionWidth)] as [NSView] {
            addArrangedSubview(view)
        }
        update(quota, owner: owner, showLeft: showLeft)
    }

    required init?(coder: NSCoder) { nil }

    func update(_ quota: QuotaLine, owner: String, showLeft: Bool) {
        name.stringValue = quota.name
        name.toolTip = quota.fullName
        reset.stringValue = quota.reset
        column.set(quota.cell, spoken: QuotaColumn.spoken(owner: owner, window: quota.fullName, cell: quota.cell, showLeft: showLeft))
    }
}

final class PopoverContentView: NSStackView {
    var onRefresh: (() -> Void)?
    var onSettings: ((SettingsTab?) -> Void)?
    var onSetUp: (() -> Void)?
    var onOpenApp: ((String) -> Void)?
    var onUsageHistory: (() -> Void)?
    var onActivityMonitor: (() -> Void)?
    var onSignIn: (() -> Void)?
    var onNewProfile: (() -> Void)?
    var onOpenProfile: ((String) -> Void)?
    var onShowSessions: (() -> Void)?
    var onVPNAction: ((String) -> Void)?
    var onHeightChange: (() -> Void)?

    static let width: CGFloat = 380
    private static let timeFormat: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private let statusIcon = NSImageView()
    private let titleLabel = UI.label("Checking…", size: 14, weight: .semibold)
    private let subtitleLabel = UI.label("", size: 11.5, color: .secondaryLabelColor)
    private let downLabel = UI.label("", size: 11.5, weight: .medium, color: .secondaryLabelColor)
    private let upLabel = UI.label("", size: 11.5, weight: .medium, color: .secondaryLabelColor)
    private lazy var refreshButton = ClosureButton(symbol: "arrow.clockwise", label: "Refresh") { [weak self] in self?.onRefresh?() }
    private let refreshSpinner: NSProgressIndicator = {
        let spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.setAccessibilityLabel("Refreshing")
        return spinner
    }()
    private lazy var todayButton = ClosureButton(title: "") { [weak self] in self?.onUsageHistory?() }
    private lazy var alertCard = makeAlertCard()
    private let fiveHeader = UI.label("5h left", size: 11.5, color: .secondaryLabelColor)
    private let weekHeader = UI.label("Week left", size: 11.5, color: .secondaryLabelColor)
    private let profileRows = UI.column([], spacing: 0)
    private lazy var pausedHint: NSStackView = {
        let icon = NSImageView(image: UI.symbol("info.circle", size: 12) ?? NSImage())
        icon.contentTintColor = .secondaryLabelColor
        icon.setAccessibilityElement(false)
        let text = "Claude paused updates: open its menu, then Refresh."
        let label = UI.label(text, size: 11.5, color: .secondaryLabelColor)
        label.lineBreakMode = .byTruncatingTail
        label.toolTip = text
        UI.flexible(label)
        let row = UI.row([icon, label], spacing: 6)
        row.edgeInsets = NSEdgeInsets(top: 4, left: UI.rowSide, bottom: 2, right: UI.rowSide)
        return row
    }()
    private lazy var profilesCard: CardView = {
        let header = makeProfilesHeader()
        let column = UI.column([header, profileRows, pausedHint], spacing: 2)
        for view in [header, profileRows] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
        }
        return CardView(column)
    }()
    private let vpnRows = UI.column([], spacing: 0)
    private lazy var vpnCard = Self.sectionCard("VPN", rows: vpnRows)
    private let otherRows = UI.column([], spacing: 0)
    private var otherRowsShown = ""
    private var profileRowsShown = ""
    private lazy var otherCard = Self.sectionCard("Other Tools", rows: otherRows)
    private let emptyLabel = UI.label("No local AI sessions detected yet", color: .secondaryLabelColor)
    private let cpuValue = UI.label("—", weight: .semibold)
    private let ramValue = UI.label("—", weight: .semibold)
    private let pressureValue = UI.label("—", weight: .semibold)
    private lazy var sessionsToggle = ClosureButton(symbol: "chevron.right", label: "Recent Sessions") { [weak self] in self?.toggleSessions() }
    private lazy var sessionsHeader: CardView = {
        let title = UI.sectionTitle("Recent Sessions")
        UI.flexible(title)
        let row = UI.row([title, sessionsToggle])
        row.edgeInsets = UI.insets()
        let card = CardView(row)
        card.clickTarget = sessionsToggle
        return card
    }()
    private let sessionRows = UI.column([], spacing: 6)
    private lazy var sessionsCard: CardView = {
        sessionRows.edgeInsets = UI.insets(vertical: 4)
        return CardView(sessionRows)
    }()
    private var sessionsOpen = false
    var sessionsAreOpen: Bool { sessionsOpen }

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 10
        edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        translatesAutoresizingMaskIntoConstraints = false

        let header = makeHeader(), system = makeSystemCard()
        let parts: [NSView] = [header, alertCard, vpnCard, profilesCard, otherCard, emptyLabel, system, sessionsHeader, sessionsCard]
        parts.forEach { addArrangedSubview($0) }
        for part in [alertCard, vpnCard, profilesCard, otherCard, sessionsCard, header, system, sessionsHeader] as [NSView] {
            part.translatesAutoresizingMaskIntoConstraints = false
            part.widthAnchor.constraint(equalToConstant: Self.width - 28).isActive = true
        }
        alertCard.isHidden = true
        vpnCard.isHidden = true
        sessionsCard.isHidden = true
        emptyLabel.isHidden = true
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Building

    // A titled card whose rows line up under the profile rows.
    private static func sectionCard(_ text: String, rows: NSStackView) -> CardView {
        let title = UI.sectionTitle(text)
        UI.flexible(title)
        let header = UI.row([UI.gap(width: UI.tileSize), title])
        header.edgeInsets = UI.insets()
        let column = UI.column([header, rows], spacing: 2)
        for view in [header, rows] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
        }
        return CardView(column)
    }

    private func makeHeader() -> NSView {
        statusIcon.contentTintColor = .controlAccentColor
        statusIcon.setAccessibilityElement(false)
        UI.fix(statusIcon, width: UI.tileSize, height: 28)
        let titles = UI.column([titleLabel, subtitleLabel], spacing: 1)
        UI.flexible(titles)
        let speeds = UI.column([downLabel, upLabel], spacing: 1)
        speeds.alignment = .trailing
        let top = UI.row([statusIcon, titles, speeds])
        top.edgeInsets = NSEdgeInsets(top: 0, left: UI.panelInset, bottom: 0, right: UI.panelInset)

        todayButton.isBordered = false
        todayButton.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        todayButton.contentTintColor = .secondaryLabelColor
        todayButton.toolTip = "Open Usage History"
        // The spinner takes the button's place, so the header does not move while a refresh runs.
        let refresh = NSView()
        UI.fix(refresh, width: UI.actionWidth, height: UI.actionWidth)
        for view in [refreshButton, refreshSpinner] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            refresh.addSubview(view)
            view.centerXAnchor.constraint(equalTo: refresh.centerXAnchor).isActive = true
            view.centerYAnchor.constraint(equalTo: refresh.centerYAnchor).isActive = true
        }
        let tools = UI.row([
            refresh,
            ClosureButton(symbol: "gearshape", label: "Settings") { [weak self] in self?.onSettings?(nil) },
        ], spacing: 2)
        let bottom = UI.row([todayButton, UI.spacer(), tools], spacing: 8)
        // A borderless button keeps 2pt around its title, so its text still starts on the grid.
        bottom.edgeInsets = NSEdgeInsets(top: 0, left: UI.panelInset - 2, bottom: 0, right: UI.panelInset)
        let header = UI.column([top, bottom], spacing: 6)
        for row in [top, bottom] {
            row.translatesAutoresizingMaskIntoConstraints = false
            row.widthAnchor.constraint(equalTo: header.widthAnchor).isActive = true
        }
        return header
    }

    private enum AlertAction { case signIn, openSettings, setUp }

    private let alertText = UI.label("", weight: .medium)
    private var alertAction = AlertAction.signIn
    private lazy var alertButton = ClosureButton(title: "Sign in Now") { [weak self] in
        guard let self = self else { return }
        switch self.alertAction {
        case .signIn:       self.onSignIn?()
        case .openSettings: self.onSettings?(.portal)
        case .setUp:        self.onSetUp?()
        }
    }

    private func makeAlertCard() -> CardView {
        let icon = NSImageView(image: UI.symbol("exclamationmark.triangle", description: "Warning") ?? NSImage())
        icon.contentTintColor = UI.warn
        UI.fix(icon, width: UI.tileSize)
        alertText.lineBreakMode = .byTruncatingTail
        UI.flexible(alertText)
        let row = UI.row([icon, alertText, alertButton])
        row.edgeInsets = UI.insets()
        return CardView(row)
    }

    private func makeProfilesHeader() -> NSView {
        let title = UI.sectionTitle("Claude Profiles")
        UI.flexible(title)
        let mark = NSImageView(image: ProviderMark.claude.symbol(size: 16))
        mark.setAccessibilityElement(false)
        UI.fix(mark, width: UI.tileSize, height: 16)
        UI.fix(fiveHeader, width: QuotaColumn.width)
        UI.fix(weekHeader, width: QuotaColumn.width)
        let add = ClosureButton(symbol: "plus.circle.fill", label: "New profile", tint: .controlAccentColor) { [weak self] in self?.onNewProfile?() }
        let row = UI.row([mark, title, fiveHeader, weekHeader, add])
        row.edgeInsets = UI.insets()
        return row
    }

    private func makeSystemCard() -> NSView {
        func metric(_ name: String, _ value: NSTextField) -> NSView {
            UI.column([UI.label(name, size: 11.5, color: .secondaryLabelColor), value], spacing: 1)
        }
        let monitor = ClosureButton(symbol: "waveform.path.ecg", label: "Open Activity Monitor") { [weak self] in self?.onActivityMonitor?() }
        let row = UI.row([metric("CPU", cpuValue), metric("RAM", ramValue), metric("Pressure", pressureValue), UI.spacer(), monitor], spacing: 28)
        row.alignment = .centerY
        row.edgeInsets = UI.insets(vertical: 2)
        return CardView(row)
    }

    // MARK: - Updates

    func setStatus(_ state: PortalState, text: String, lastLogin: Date?, autoLogin: Bool) {
        titleLabel.stringValue = text
        subtitleLabel.stringValue = lastLogin.map { "Last login \(Self.timeFormat.string(from: $0))" } ?? ""
        subtitleLabel.isHidden = lastLogin == nil
        let symbol: String
        switch state {
        case .connected:  symbol = "wifi"
        case .idle:       symbol = "wifi"
        case .working:    symbol = "arrow.triangle.2.circlepath"
        case .needsLogin, .needsSettings, .needsSetup: symbol = "wifi.exclamationmark"
        }
        statusIcon.image = UI.symbol(symbol, size: 15, weight: .medium)
        // The header names what happened; the card says what to do, with one button.
        let alert: (text: String, action: AlertAction)?
        switch state {
        case .needsLogin:    alert = ("This Wi-Fi needs a sign-in", .signIn)
        case .needsSettings: alert = ("Check your sign-in details", .openSettings)
        case .needsSetup:    alert = ("This Wi-Fi has a login page", .setUp)
        // With auto-login off nothing else can sign in, so the button stays while the Mac is offline.
        case .idle where !autoLogin: alert = ("Auto-login is off", .signIn)
        default: alert = nil
        }
        let wantsAlert = alert != nil
        if let alert = alert {
            alertText.stringValue = alert.text
            alertText.toolTip = alert.text
            alertAction = alert.action
            switch alert.action {
            case .signIn:       alertButton.title = "Sign in Now"
            case .openSettings: alertButton.title = "Open Settings"
            case .setUp:        alertButton.title = "Set up"
            }
        }
        if alertCard.isHidden == wantsAlert {
            alertCard.isHidden = !wantsAlert
            onHeightChange?()
        }
    }

    func setRefreshing(_ refreshing: Bool) {
        refreshButton.isHidden = refreshing
        if refreshing { refreshSpinner.startAnimation(nil) } else { refreshSpinner.stopAnimation(nil) }
    }

    func setSpeed(down: Double, up: Double, today: DayUsage, binary: Bool) {
        downLabel.stringValue = "↓ \(ByteFormatter.speed(down, binary: binary))"
        upLabel.stringValue = "↑ \(ByteFormatter.speed(up, binary: binary))"
        todayButton.title = "Today ↓ \(ByteFormatter.total(today.rx, binary: binary)) ↑ \(ByteFormatter.total(today.tx, binary: binary))"
    }

    func setSystem(cpu: String, ram: String, pressure: String) {
        cpuValue.stringValue = cpu
        ramValue.stringValue = ram
        pressureValue.stringValue = pressure
    }

    func setSnapshot(_ snapshot: AISnapshot, settings: Settings, now: Date) {
        let showLeft = settings.usageShowLeft
        fiveHeader.stringValue = showLeft ? "5h left" : "5h used"
        weekHeader.stringValue = showLeft ? "Week left" : "Week used"

        var entries: [(folder: String, model: ProfileRowModel, letter: String, hex: String)] = []
        var firstOnAccount: [String: String] = [:]
        for profile in snapshot.profiles where !settings.hiddenProfiles.contains(profile.folder) {
            let name = settings.alias(forFolder: profile.folder) ?? profile.name
            var sameAs: String?
            if case .reading(let reading) = profile.usage, let account = reading.account {
                sameAs = firstOnAccount[account]
                if sameAs == nil { firstOnAccount[account] = name }
            }
            let model = ProfileRowModel.make(name: name, usage: profile.usage, running: profile.isRunning, showLeft: showLeft, now: now, sameAccountAs: sameAs)
            entries.append((profile.folder, model, Monogram.letter(for: name), settings.tint(forFolder: profile.folder)))
        }
        // The lines under a profile are part of the layout; their values update in place.
        let layout = entries.map { "\($0.folder):\($0.model.extras.map(\.name))" }.joined(separator: "|")
        if layout == profileRowsShown {
            var views = profileRows.arrangedSubviews.makeIterator()
            for entry in entries {
                (views.next() as? ProfileRowView)?.update(model: entry.model, letter: entry.letter, hex: entry.hex, showLeft: showLeft)
                for quota in entry.model.extras {
                    (views.next() as? QuotaLineRowView)?.update(quota, owner: entry.model.name, showLeft: showLeft)
                }
            }
        } else {
            profileRowsShown = layout
            profileRows.arrangedSubviews.forEach { $0.removeFromSuperview() }
            for entry in entries {
                let folder = entry.folder
                let row = ProfileRowView(folder: folder, model: entry.model, letter: entry.letter, hex: entry.hex, showLeft: showLeft) { [weak self] in
                    self?.onOpenProfile?(folder)
                }
                Self.add(row, to: profileRows)
                for quota in entry.model.extras { Self.add(QuotaLineRowView(quota, owner: entry.model.name, showLeft: showLeft), to: profileRows) }
            }
        }

        let visible = snapshot.profiles.filter { !settings.hiddenProfiles.contains($0.folder) }
        pausedHint.isHidden = !AISnapshot.hasPausedProfile(visible, now: now)

        let claudeCode = snapshot.claudeCode.map { ClaudeCodeRowModel.make($0, showLeft: showLeft, now: now) }
        let codex = (settings.showCodex ? snapshot.codex : nil).map { CodexRowModel.make($0, showLeft: showLeft, now: now) }
        let antigravity = (settings.showAntigravity ? snapshot.antigravity : nil).map { AntigravityRowModel.make($0, showLeft: showLeft, now: now) }
        let tools = snapshot.tools.filter { $0.isRecent(now: now) && !settings.hiddenTools.contains($0.tool.rawValue) }
            .map { (tool: $0.tool, detail: LastActive.line($0.lastActive, now: now)) }
        // Rebuilt only when what they show changed, so an unchanged refresh costs nothing.
        let shown = "\(showLeft)|\(claudeCode)|\(String(describing: codex))|\(String(describing: antigravity))|\(tools.map { "\($0.tool.rawValue):\($0.detail)" })"
        if shown != otherRowsShown {
            otherRowsShown = shown
            otherRows.arrangedSubviews.forEach { $0.removeFromSuperview() }
            for model in claudeCode {
                addOtherRow(makeWindowsRow(.claude, name: Self.claudeCodeName, detail: model.detail, cells: model.cells, showLeft: showLeft, app: ClaudeInstances.bundleID))
                for quota in model.cells.extras { addOtherRow(QuotaLineRowView(quota, owner: Self.claudeCodeName, showLeft: showLeft)) }
            }
            if let codex = codex { addOtherRow(makeCodexRow(codex, showLeft: showLeft)) }
            if let antigravity = antigravity {
                addOtherRow(makeToolRow(.antigravity, name: "Antigravity", detail: antigravity.detail, app: ToolApps.antigravity))
                for quota in antigravity.quotas { addOtherRow(QuotaLineRowView(quota, owner: "Antigravity", showLeft: showLeft)) }
            }
            for entry in tools {
                addOtherRow(makeToolRow(entry.tool.mark, name: entry.tool.displayName, detail: entry.detail, app: entry.tool.appBundleID))
            }
        }
        otherCard.isHidden = otherRows.arrangedSubviews.isEmpty
        emptyLabel.isHidden = !(profileRows.arrangedSubviews.isEmpty && otherRows.arrangedSubviews.isEmpty)
        onHeightChange?()
    }

    // The action column opens the tool's app when it is installed, like a profile row opens Claude.
    private func makeToolRow(_ mark: ProviderMark, name: String, detail: String, quotas: [QuotaColumn] = [], app: String) -> NSView {
        let names = UI.column([UI.label(name, weight: .semibold), UI.label(detail, size: 11.5, color: .secondaryLabelColor)], spacing: 1)
        UI.flexible(names)
        var parts: [NSView] = [TileView(mark: mark), names] + quotas
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) {
            // Named after the app that really opens.
            let label = "Open \(url.deletingPathExtension().lastPathComponent)"
            parts.append(ClosureButton(symbol: "arrow.up.forward.app", label: label) { [weak self] in self?.onOpenApp?(app) })
        } else if !quotas.isEmpty {
            parts.append(UI.gap(width: UI.actionWidth))
        }
        let row = UI.row(parts)
        row.edgeInsets = UI.insets()
        UI.fix(row, height: UI.rowHeight)
        return row
    }

    private static let claudeCodeName = "Claude Code"

    private static func add(_ row: NSView, to rows: NSStackView) {
        rows.addArrangedSubview(row)
        row.translatesAutoresizingMaskIntoConstraints = false
        row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
    }

    private func addOtherRow(_ row: NSView) {
        Self.add(row, to: otherRows)
    }

    private func makeWindowsRow(_ mark: ProviderMark, name: String, detail: String, cells: QuotaCells, showLeft: Bool, app: String) -> NSView {
        let five = QuotaColumn(), week = QuotaColumn()
        five.set(cells.fiveHour, spoken: QuotaColumn.spoken(owner: name, window: "5 hour", cell: cells.fiveHour, showLeft: showLeft))
        week.set(cells.week, spoken: QuotaColumn.spoken(owner: name, window: "weekly", cell: cells.week, showLeft: showLeft))
        five.toolTip = cells.fiveHourReset.isEmpty ? nil : cells.fiveHourReset
        week.toolTip = cells.weekReset.isEmpty ? nil : cells.weekReset
        return makeToolRow(mark, name: name, detail: detail, quotas: [five, week], app: app)
    }

    private func makeCodexRow(_ model: CodexRowModel, showLeft: Bool) -> NSView {
        let cells = QuotaCells(fiveHour: model.fiveHour, week: model.week, fiveHourReset: "", weekReset: "", extras: [])
        return makeWindowsRow(.openAI, name: "Codex", detail: model.detail, cells: cells, showLeft: showLeft, app: ToolApps.codex)
    }

    private func toggleSessions() {
        sessionsOpen.toggle()
        sessionsToggle.image = UI.symbol(sessionsOpen ? "chevron.down" : "chevron.right", description: "Recent Sessions")
        sessionsCard.isHidden = !sessionsOpen
        if sessionsOpen { onShowSessions?() }
        onHeightChange?()
    }

    func setVPN(_ rows: [VPNPanelRow]) {
        let current = vpnRows.arrangedSubviews.compactMap { $0 as? VPNRowView }
        // The same accounts are updated in place, so a focused button keeps its focus.
        if current.map(\.id) == rows.map(\.id) {
            zip(current, rows).forEach { $0.update($1) }
            return
        }
        vpnRows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for row in rows {
            let view = VPNRowView(row) { [weak self] id in self?.onVPNAction?(id) }
            vpnRows.addArrangedSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalTo: vpnRows.widthAnchor).isActive = true
        }
        vpnCard.isHidden = rows.isEmpty
        onHeightChange?()
    }

    func setSessions(_ sessions: [RecentSession], binary: Bool, now: Date) {
        sessionRows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if sessions.isEmpty {
            sessionRows.addArrangedSubview(UI.label("No recent sessions", size: 12, color: .secondaryLabelColor))
        }
        for session in sessions {
            var detail = "\(session.provider) · \(RelativeAge.short(now.timeIntervalSince(session.date)))"
            if let tokens = session.tokens { detail += " · \(TokenFormat.short(tokens)) tokens" }
            let project = UI.label(session.project, size: 12, weight: .medium)
            sessionRows.addArrangedSubview(UI.column([project, UI.label(detail, size: 11.5, color: .secondaryLabelColor)], spacing: 1))
        }
        onHeightChange?()
    }
}
