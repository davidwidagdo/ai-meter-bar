import Foundation

func testProfileNames() {
    let existing = ["Max", "My-Work"]
    T.eq(ProfileNames.check("Client", existing: existing), .ok, "free name")
    T.eq(ProfileNames.check("max", existing: existing), .taken, "taken ignores case")
    T.eq(ProfileNames.check("my work", existing: existing), .taken, "taken after spaces become hyphens")
    T.eq(ProfileNames.check("Default", existing: existing), .taken, "Default is reserved")
    T.eq(ProfileNames.check("   ", existing: existing), .empty, "blank")
    T.eq(ProfileNames.check("a/b", existing: existing), .invalid, "slash")
    T.eq(ProfileNames.check("Client\n", existing: existing), .invalid, "trailing newline")
    T.eq(ProfileNames.check("../x", existing: existing), .invalid, "path escape")
    T.eq(ProfileNames.check("\"; rm -rf", existing: existing), .invalid, "shell characters")
    T.eq(ProfileNames.check(String(repeating: "a", count: 33), existing: existing), .invalid, "too long")
    T.eq(ProfileNames.check(String(repeating: "a", count: 32), existing: existing), .ok, "longest allowed")

    T.eq(ProfileNames.folderName("My Work"), "Claude-My-Work", "folder name")
    T.eq(ProfileNames.launcherName("My Work"), "Claude - My Work.app", "launcher name")
    T.eq(ProfileNames.displayName(folder: "Claude"), "Default", "default profile")
    T.eq(ProfileNames.displayName(folder: "Claude-Max"), "Max", "named profile")
    T.eq(ProfileNames.displayName(folder: "Claude Code"), nil, "other folder")
    T.eq(ProfileNames.displayName(folder: "Claude-"), nil, "no suffix")

    let url = URL(fileURLWithPath: "/tmp/x")
    T.eq(ProfileNames.canHaveLauncher(ClaudeProfile(folder: "Claude-My-Work", name: "My-Work", url: url)), true, "hyphen folder can have a launcher")
    T.eq(ProfileNames.canHaveLauncher(ClaudeProfile(folder: "Claude-My Work", name: "My Work", url: url)), false, "space folder would map to another folder")
    T.eq(ProfileNames.canHaveLauncher(ClaudeProfile(folder: "Claude-a.b", name: "a.b", url: url)), false, "invalid name")
    let listed = [ClaudeProfile(folder: "Claude", name: "Default", url: url), ClaudeProfile(folder: "Claude-My-Work", name: "My-Work", url: url)]
    T.eq(ClaudeProfiles.find(name: "default", in: listed)?.folder, "Claude", "find the default profile")
    T.eq(ClaudeProfiles.find(name: "my work", in: listed)?.folder, "Claude-My-Work", "find through the folder name")
    T.eq(ClaudeProfiles.find(name: "other", in: listed), nil, "find nothing")

    T.eq(ProcessArgs.userDataDir(["/x/Claude", "--user-data-dir=/h/Library/Application Support/Claude-Max"]),
         "/h/Library/Application Support/Claude-Max", "flag with spaces")
    T.eq(ProcessArgs.userDataDir(["/x/Claude"]), nil, "no flag")

    let root = URL(fileURLWithPath: "/h/Library/Application Support")
    let folders = ["Claude", "Claude-Max"]
    T.eq(ClaudeProfiles.runningFolder(userDataDir: nil, root: root, folders: folders), "Claude", "no flag is the default profile")
    T.eq(ClaudeProfiles.runningFolder(userDataDir: "/h/Library/Application Support/Claude-Max", root: root, folders: folders),
         "Claude-Max", "exact folder")
    T.eq(ClaudeProfiles.runningFolder(userDataDir: "/h/Library/Application Support/claude-max/", root: root, folders: folders),
         "Claude-Max", "another case and a trailing slash map to the real folder")
    T.eq(ClaudeProfiles.runningFolder(userDataDir: "/tmp/Claude-Max", root: root, folders: folders), nil,
         "a same-named folder elsewhere is no profile")
    T.eq(ClaudeProfiles.runningFolder(userDataDir: "/h/Library/Application Support/x/../Claude-Max", root: root, folders: folders),
         "Claude-Max", "dot segments are resolved")
    T.eq(ProfileNames.check("Work Mac", existing: ["Work Mac"]), .taken, "a renamed profile with spaces is taken")
    T.eq(ProfileNames.check("work-mac", existing: ["Work Mac"]), .taken, "the same name with a hyphen is taken")
    T.expect(ProfileNames.sameName("Work Mac", "work-mac"), "case, spaces and hyphens do not make names differ")
    T.expect(!ProfileNames.sameName("Work", "Workshop"), "different names differ")
    T.eq(ClaudeProfiles.find(name: "MY WORK", in: [ClaudeProfile(folder: "Claude-Old", name: "My-Work", url: URL(fileURLWithPath: "/x"))])?.folder,
         "Claude-Old", "find matches names the same way the check does")

    var raw = Data([3, 0, 0, 0])
    for part in ["/x/Claude\0\0\0", "/x/Claude\0", "--a=1\0", "--user-data-dir=/h/C\0", "KEY=VALUE\0"] {
        raw.append(contentsOf: Array(part.utf8))
    }
    T.eq(ProcessArgs.parse(raw), ["/x/Claude", "--a=1", "--user-data-dir=/h/C"], "procargs layout, environment excluded")
    T.eq(ProcessArgs.parse(Data([9, 0])), [], "short buffer")
}

func testProfileScan() {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("ai-meter-profiles-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: root) }
    for name in ["Claude", "Claude-Max", "Claude-Alpha", "Claude Code", "Other"] {
        try? fm.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true)
    }
    try? Data().write(to: root.appendingPathComponent("Claude-File"))
    try? fm.createSymbolicLink(at: root.appendingPathComponent("Claude-Link"),
                               withDestinationURL: root.appendingPathComponent("Claude-Max"))
    T.eq(ClaudeProfiles.scan(root: root).map(\.name), ["Default", "Alpha", "Max"], "directories only, Default first")
    T.eq(ClaudeProfiles.scan(root: root.appendingPathComponent("none")).count, 0, "missing root")

    let usageFile = root.appendingPathComponent("Claude-Max/plan-usage-history.json")
    try? Data(#"{"samples":[{"t":60000,"u":{"fh":10,"sd":20}}]}"#.utf8).write(to: usageFile)
    let profiles = ClaudeProfiles.scan(root: root)
    let cache = ClaudeUsageCache()
    let max = profiles.first { $0.name == "Max" }!
    if case .reading(let r) = cache.read(profile: max) { T.eq(r.weekUsed, 20, "reads usage file") } else { T.expect(false, "usage readable") }
    T.eq(cache.read(profile: profiles[0]), .noData, "no usage file means no data yet")
    try? Data(count: SafeFile.maxConfigBytes + 1).write(to: usageFile)
    T.eq(cache.read(profile: max), .unreadable, "oversized file refused")
}

func testProfileTrash() {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("ai-meter-trash-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: root) }
    for name in ["Claude", "Claude-Work"] {
        try? fm.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true)
    }
    func profile(_ folder: String, url: URL? = nil) -> ClaudeProfile {
        ClaudeProfile(folder: folder, name: folder, url: url ?? root.appendingPathComponent(folder))
    }
    func attempt(_ target: ClaudeProfile, running: Set<String> = []) -> (error: ProfileTrashError?, trashed: [URL]) {
        var trashed: [URL] = []
        do {
            try ClaudeProfiles.moveToTrash(target, running: running, root: root) { trashed.append($0) }
            return (nil, trashed)
        } catch {
            return (error as? ProfileTrashError, trashed)
        }
    }
    let work = profile("Claude-Work")
    let done = attempt(work)
    T.expect(done.error == nil, "a closed profile can be moved")
    T.eq(done.trashed, [work.url], "only its own folder is moved")
    let scanned = ClaudeProfiles.scan(root: root).first { $0.folder == "Claude-Work" }!
    T.expect(attempt(scanned).error == nil, "a scanned profile can be moved")
    T.expect(attempt(profile("Claude-Work", url: root.appendingPathComponent("Claude-Work", isDirectory: false))).error == nil, "a trailing slash does not matter")
    T.expect(attempt(profile("Claude-Work", url: root.appendingPathComponent("Claude-Work", isDirectory: true))).error == nil, "with a trailing slash too")
    T.eq(attempt(profile("Claude")).error, .protected, "Default is refused")
    T.eq(attempt(profile("Other")).error, .protected, "a folder that is not a profile is refused")
    T.eq(attempt(profile("Claude-Work", url: fm.temporaryDirectory)).error, .protected, "a path outside the root is refused")
    T.eq(attempt(profile("Claude-../Claude")).error, .protected, "a folder with a path is refused")
    T.eq(attempt(work, running: ["Claude-Work"]).error, .running, "a running profile is refused")
    T.eq(attempt(profile("Claude-Gone")).error, .failed, "a missing folder fails")

    let link = root.appendingPathComponent("Claude-Link")
    try? fm.createSymbolicLink(at: link, withDestinationURL: root.appendingPathComponent("Claude"))
    let linked = attempt(profile("Claude-Link"))
    T.eq(linked.error, .failed, "a link is refused")
    T.eq(linked.trashed, [], "a link is never moved")

    do {
        try ClaudeProfiles.moveToTrash(work, running: [], root: root) { _ in throw CocoaError(.fileWriteUnknown) }
        T.expect(false, "a failed move throws")
    } catch {
        T.expect(error as? ProfileTrashError == .failed, "a failed move is reported")
    }
    T.expect(fm.fileExists(atPath: work.url.path), "the folder stays after a failed move")

    let apps = root.appendingPathComponent("Apps")
    func launcher(_ name: String, identifier: String) {
        let contents = apps.appendingPathComponent(ProfileNames.launcherName(name)).appendingPathComponent("Contents")
        try? fm.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = try? PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": identifier], format: .xml, options: 0)
        try? plist?.write(to: contents.appendingPathComponent("Info.plist"))
    }
    launcher("Work", identifier: ProfileNames.launcherIdentifier("Work"))
    launcher("Mine", identifier: "com.example.other")
    var moved: [String] = []
    T.eq(ClaudeLauncher.moveToTrash(name: "Work", in: apps) { moved.append($0.lastPathComponent) }, true, "our launcher is moved")
    T.eq(ClaudeLauncher.moveToTrash(name: "Mine", in: apps) { moved.append($0.lastPathComponent) }, false, "another app with the name stays")
    T.eq(ClaudeLauncher.moveToTrash(name: "None", in: apps) { moved.append($0.lastPathComponent) }, false, "no launcher, nothing to move")
    T.eq(moved, ["Claude - Work.app"], "only our launcher went")
    launcher("My Team", identifier: ProfileNames.launcherIdentifier("My Team"))
    moved = []
    T.eq(ClaudeLauncher.moveToTrash(name: "My-Team", in: apps) { moved.append($0.lastPathComponent) }, true, "a multi-word launcher is found from its folder name")
    launcher("My Crew", identifier: ProfileNames.launcherIdentifier("My Crew"))
    T.eq(ClaudeLauncher.exists(name: "My-Crew", in: [apps]), true, "a multi-word launcher counts as built")
    T.eq(ClaudeLauncher.exists(name: "Nobody", in: [apps]), false, "no launcher, none built")
    let automator = root.appendingPathComponent("Automator")
    try? fm.createDirectory(at: automator.appendingPathComponent("Claude - Side Job.app"), withIntermediateDirectories: true)
    T.eq(ClaudeLauncher.exists(name: "Side-Job", in: [apps, automator]), true, "a hand-made launcher in another folder counts")
    T.eq(ClaudeLauncher.exists(name: "Side-Job", in: [apps]), false, "a folder not searched is not seen")
    T.eq(ClaudeLauncher.moveToTrash(name: "Side-Job", in: automator) { _ in }, false, "a hand-made launcher is never trashed")
    T.eq(moved, ["Claude - My Team.app"], "the multi-word launcher went")
}

func testProfileRowModel() {
    let now = Date(timeIntervalSince1970: 100_000)
    func model(_ usage: ClaudeUsageResult, running: Bool, left: Bool = true) -> ProfileRowModel {
        ProfileRowModel.make(name: "Max", usage: usage, running: running, showLeft: left, now: now)
    }
    let weeklyOnly = model(.reading(ClaudeUsageReading(date: now.addingTimeInterval(-720), fiveHourUsed: nil, weekUsed: 20)), running: true)
    T.eq(weeklyOnly.fiveHour, .noFiveHour, "no 5h value is named, not shown as a failure")
    T.eq(weeklyOnly.fiveHour.notReported, true, "no 5h is named as not reported")
    T.eq(weeklyOnly.week.text, "80%", "weekly value still shows")
    T.eq(ProfileRowModel.menuBarValue(fiveHour: weeklyOnly.fiveHour, week: weeklyOnly.week), "80%", "menu bar falls back to weekly")
    let shared = ProfileRowModel.make(name: "Second", usage: .reading(ClaudeUsageReading(date: now.addingTimeInterval(-720), fiveHourUsed: 10, weekUsed: 20)), running: false, showLeft: true, now: now, sameAccountAs: "First")
    T.eq(shared.status, "Same as First", "a shared account is named")
    T.eq(AITooltip.lines(profile: weeklyOnly, codex: nil), ["Max: week 80% left"], "tooltip names the profile and window")
    let both = model(.reading(ClaudeUsageReading(date: now.addingTimeInterval(-60), fiveHourUsed: 40, weekUsed: 20)), running: true)
    T.eq(AITooltip.lines(profile: both, codex: nil), ["Max: 5h 60% left, week 80% left"], "tooltip lists both windows")
    let codexRow = CodexRowModel.make(CodexReading(primary: CodexWindow(usedPercent: 34, windowMinutes: 300, resetsAt: nil), secondary: nil), showLeft: true, now: now)
    T.eq(AITooltip.lines(profile: nil, codex: codexRow), ["Codex: 5h 66% left"], "tooltip covers Codex")
    T.eq(AITooltip.lines(profile: nil, codex: nil), [], "tooltip without readings")
    let neither = model(.reading(ClaudeUsageReading(date: now.addingTimeInterval(-720), fiveHourUsed: nil, weekUsed: nil)), running: true)
    T.eq(neither.fiveHour.text, "—", "nothing reported stays unknown")
    let fresh = ClaudeUsageReading(date: now.addingTimeInterval(-720), fiveHourUsed: 38, weekUsed: 43)
    var m = model(.reading(fresh), running: true)
    T.eq(m.status, "Running · 12m ago", "running status")
    T.eq(m.fiveHour.text, "62%", "five hour text")
    T.eq(m.week.text, "57%", "week text")
    T.eq(m.action, .bringToFront, "running brings to front")
    T.eq(m.fiveHour.fraction, 0.62, "meter fraction follows left")

    m = model(.reading(fresh), running: true, left: false)
    T.eq(m.fiveHour.text, "38%", "used text")
    T.eq(m.fiveHour.fraction, 0.38, "meter fraction follows used")

    let old = ClaudeUsageReading(date: now.addingTimeInterval(-3 * 3600), fiveHourUsed: 60, weekUsed: 29)
    m = model(.reading(old), running: false)
    T.eq(m.status, "Closed · 3h ago", "closed status")
    T.eq(m.fiveHour.text, "~40%", "stale five hour")
    T.eq(m.fiveHour.isStale, true, "stale flag")
    T.eq(m.week.text, "71%", "week still fresh")
    T.eq(m.action, .open, "closed opens")

    let lapsed = ClaudeUsageReading(date: now.addingTimeInterval(-6 * 3600), fiveHourUsed: 91, weekUsed: 80)
    m = model(.reading(lapsed), running: false)
    T.eq(m.fiveHour.text, "—", "expired five hour")
    T.eq(m.fiveHour.fraction, 0, "expired meter empty")
    T.eq(m.week.level, .low, "week level from left")

    T.eq(model(.noData, running: true).status, "No usage yet", "no data status")
    T.eq(model(.unreadable, running: false).status, "Usage unavailable", "format change status")
    T.eq(ProfileRowModel.menuBarValue(fiveHour: m.fiveHour, week: m.week), "20%", "menu bar falls back to week")
    T.eq(ProfileRowModel.menuBarValue(fiveHour: model(.reading(fresh), running: true).fiveHour,
                                      week: model(.reading(fresh), running: true).week), "62%", "menu bar prefers five hour")
}

func testProfileSelection() {
    let reading = { (seconds: Double) in ClaudeUsageResult.reading(ClaudeUsageReading(date: Date(timeIntervalSince1970: seconds), fiveHourUsed: 1, weekUsed: 1)) }
    let a = AISnapshot.Profile(folder: "a", name: "A", usage: reading(100), isRunning: false)
    let b = AISnapshot.Profile(folder: "b", name: "B", usage: reading(50), isRunning: true)
    let c = AISnapshot.Profile(folder: "c", name: "C", usage: .noData, isRunning: true)
    T.eq(AISnapshot.active([a, b, c])?.name, "B", "running profile with data wins")
    T.eq(AISnapshot.active([a, c])?.name, "A", "falls back to newest data")
    T.eq(AISnapshot.active([c]), nil, "no data at all")

    let now = Date(timeIntervalSince1970: 10_000)
    let soon = CodexReading(primary: CodexWindow(usedPercent: 18, windowMinutes: 300, resetsAt: now.addingTimeInterval(3600)),
                            secondary: CodexWindow(usedPercent: 41, windowMinutes: 10080, resetsAt: now.addingTimeInterval(86400)))
    var row = CodexRowModel.make(soon, showLeft: true, now: now)
    T.eq(row.detail, "5h resets in 1h", "codex reset countdown names its window")
    T.eq(row.fiveHour.text, "82%", "codex short window left")
    T.eq(row.week.text, "59%", "codex long window left")
    let weeklyFirst = CodexReading(primary: CodexWindow(usedPercent: 41, windowMinutes: 10080, resetsAt: now.addingTimeInterval(86400)),
                                   secondary: CodexWindow(usedPercent: 18, windowMinutes: 300, resetsAt: now.addingTimeInterval(3600)),
                                   date: now.addingTimeInterval(-720))
    row = CodexRowModel.make(weeklyFirst, showLeft: true, now: now)
    T.eq(row.fiveHour.text, "82%", "window length decides the 5 hour column")
    T.eq(row.week.text, "59%", "window length decides the week column")
    T.eq(row.detail, "5h resets in 1h · 12m ago", "codex shows its age")
    let unknownLength = CodexReading(primary: CodexWindow(usedPercent: 18, windowMinutes: nil, resetsAt: nil), secondary: nil)
    T.eq(CodexRowModel.make(unknownLength, showLeft: true, now: now).fiveHour.text, "82%", "no length falls back to position")
    T.eq(CodexRowModel.make(unknownLength, showLeft: true, now: now).detail, "Current account", "no reset and no age")
    let passed = CodexReading(primary: CodexWindow(usedPercent: 90, windowMinutes: 300, resetsAt: now.addingTimeInterval(-5)), secondary: nil)
    row = CodexRowModel.make(passed, showLeft: true, now: now)
    T.eq(row.detail, "5h reset", "codex reset passed")
    T.eq(row.fiveHour.text, "100%", "passed window counts as unused")
    T.eq(row.week.text, "—", "missing window shows a dash")
    let weeklyOnly = CodexReading(primary: nil, secondary: CodexWindow(usedPercent: 10, windowMinutes: 10080, resetsAt: now.addingTimeInterval(7200)),
                                  date: now.addingTimeInterval(-30))
    T.eq(CodexRowModel.make(weeklyOnly, showLeft: true, now: now).detail, "Week resets in 2h", "a weekly-only reading names its window, fresh has no age")
}

func testProfileCreate() {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("ai-meter-create-\(UUID().uuidString)")
    try? fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    do {
        let profile = try ClaudeProfiles.create(name: " My Work ", root: root)
        T.eq(profile.folder, "Claude-My-Work", "folder follows the name")
        T.eq(profile.name, "My Work", "name trimmed")
        let mode = (try fm.attributesOfItem(atPath: profile.url.path))[.posixPermissions] as? Int
        T.eq(mode, 0o700, "folder is private to the user")
    } catch {
        T.expect(false, "profile folder created: \(error)")
    }
    do {
        _ = try ClaudeProfiles.create(name: "My Work", root: root)
        T.expect(false, "existing folder must refuse")
    } catch {
        T.eq(error as? ProfileCreateError, .exists, "existing folder refused")
    }
    do {
        _ = try ClaudeProfiles.create(name: "../evil", root: root)
        T.expect(false, "path escape must refuse")
    } catch {
        T.eq(error as? ProfileCreateError, .invalidName, "path escape refused")
    }
}

func testLauncher() {
    let script = ClaudeLauncher.script(folder: "Claude-My-Work")
    T.expect(script.contains("/usr/bin/open -n -a"), "script opens a new instance")
    T.expect(script.contains("--args"), "script passes arguments")
    T.expect(script.contains("Library/Application Support/Claude-My-Work"), "script names the folder")

    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("ai-meter-launcher-\(UUID().uuidString)")
    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: dir) }
    do {
        let app = try ClaudeLauncher.build(name: "QA Test", into: dir)
        T.eq(app.lastPathComponent, "Claude - QA Test.app", "launcher name")
        let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        T.eq(info?["LSUIElement"] as? Bool, true, "launcher has no Dock icon")
        T.eq(info?["CFBundleIdentifier"] as? String, "com.davidwidagdo.aimeterbar.launcher.qa-test", "launcher bundle id")
        let verify = Process()
        verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        verify.arguments = ["--verify", "--strict", app.path]
        verify.standardError = FileHandle.nullDevice
        try verify.run()
        verify.waitUntilExit()
        T.eq(verify.terminationStatus, 0, "launcher signature verifies")
        T.eq(fm.contentsOfDirectory(atPath: dir.path, default: []).count, 1, "no temporary files left")
        do {
            _ = try ClaudeLauncher.build(name: "QA Test", into: dir)
            T.expect(false, "second build must refuse")
        } catch {
            T.eq(error as? LauncherError, .exists, "existing launcher is never replaced")
        }
    } catch {
        T.expect(false, "launcher builds: \(error)")
    }
}

private extension FileManager {
    func contentsOfDirectory(atPath path: String, default fallback: [String]) -> [String] {
        (try? contentsOfDirectory(atPath: path)) ?? fallback
    }
}
