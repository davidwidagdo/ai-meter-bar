import Foundation

private func data(_ s: String) -> Data { Data(s.utf8) }

func testQuotaMath() {
    T.eq(QuotaMath.fiveHourFreshness(age: 59 * 60), .fresh, "5h fresh under an hour")
    T.eq(QuotaMath.fiveHourFreshness(age: 3600), .stale, "5h stale at an hour")
    T.eq(QuotaMath.fiveHourFreshness(age: 5 * 3600 - 1), .stale, "5h stale before five hours")
    T.eq(QuotaMath.fiveHourFreshness(age: 5 * 3600), .expired, "5h expired at five hours")
    T.eq(QuotaMath.fiveHourFreshness(age: -60), .fresh, "small clock difference is fine")
    T.eq(QuotaMath.fiveHourFreshness(age: -3600), .expired, "reading from the future is not trusted")
    T.eq(QuotaMath.weekFreshness(age: -3600), .expired, "future week reading is not trusted")
    T.eq(QuotaMath.weekFreshness(age: 23 * 3600), .fresh, "week fresh under a day")
    T.eq(QuotaMath.weekFreshness(age: 86400), .stale, "week stale at a day")
    T.eq(QuotaMath.weekFreshness(age: 7 * 86400), .expired, "week expired at seven days")

    T.eq(QuotaMath.text(used: 38, freshness: .fresh, showLeft: true), "62%", "left when fresh")
    T.eq(QuotaMath.text(used: 38, freshness: .fresh, showLeft: false), "38%", "used when fresh")
    T.eq(QuotaMath.text(used: 60, freshness: .stale, showLeft: true), "~40%", "stale gets a tilde")
    T.eq(QuotaMath.text(used: 60, freshness: .expired, showLeft: true), "—", "expired shows a dash")
    T.eq(QuotaMath.text(used: nil, freshness: .fresh, showLeft: true), "—", "missing shows a dash")
    T.eq(QuotaMath.text(used: .nan, freshness: .fresh, showLeft: true), "—", "never NaN")
    T.eq(QuotaMath.text(used: 130, freshness: .fresh, showLeft: true), "0%", "clamped high")

    T.eq(QuotaMath.level(left: 62), .normal, "normal level")
    T.eq(QuotaMath.level(left: 29), .low, "low level")
    T.eq(QuotaMath.level(left: 14), .critical, "critical level")

    T.eq(RelativeAge.short(30), "now", "age now")
    T.eq(RelativeAge.short(12 * 60), "12m", "age minutes")
    T.eq(RelativeAge.short(3 * 3600), "3h", "age hours")
    T.eq(RelativeAge.short(22 * 86400), "22d", "age days")
    T.eq(RelativeAge.short(1e300), "365000d", "huge age is clamped")
    T.eq(RelativeAge.short(.infinity), "365000d", "infinite age is clamped")
    T.eq(RelativeAge.short(-1e300), "now", "huge negative age")
}

func testLiveParsers() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let good = #"{"id":2,"result":{"accountId":"x","rateLimits":{"primary":{"usedPercent":79,"windowDurationMins":300,"resetsAt":1000600},"secondary":{"usedPercent":58,"windowDurationMins":10080}}}}"#
    let codex = CodexAppServerParser.reading(fromLine: data(good), now: now)
    T.eq(codex?.primary?.usedPercent, 79, "codex live 5 hour")
    T.eq(codex?.primary?.windowMinutes, 300, "codex live window")
    T.eq(codex?.primary?.resetsAt, Date(timeIntervalSince1970: 1_000_600), "codex live reset")
    T.eq(codex?.secondary?.usedPercent, 58, "codex live week")
    T.eq(codex?.date, now, "a live reading is dated now")
    T.expect(CodexAppServerParser.reading(fromLine: data(#"{"id":1,"result":{"rateLimits":{"primary":{"usedPercent":1}}}}"#), now: now) == nil, "another reply is ignored")
    T.expect(CodexAppServerParser.reading(fromLine: data(#"{"id":2,"error":{"code":1}}"#), now: now) == nil, "an error is ignored")
    T.expect(CodexAppServerParser.reading(fromLine: data(#"{"id":2,"result":{"rateLimits":{}}}"#), now: now) == nil, "no windows")
    T.expect(CodexAppServerParser.reading(fromLine: data("garbage"), now: now) == nil, "garbage")
    T.expect(CodexAppServerParser.isReply(data(#"{"id":2,"error":{"code":1}}"#)), "an error reply ends the wait")
    T.expect(!CodexAppServerParser.isReply(data(#"{"id":1,"result":{}}"#)), "another reply does not end the wait")
    T.expect(!CodexAppServerParser.isReply(data(#"{"method":"x"}"#)), "a notification does not end the wait")
    T.expect(!CodexAppServerParser.isReply(data("garbage")), "garbage does not end the wait")
    T.expect(CodexAppServerParser.isEmptyResult(data(#"{"id":2,"result":{"rateLimits":{}}}"#)), "a result without limits means no numbers")
    T.expect(!CodexAppServerParser.isEmptyResult(data(#"{"id":2,"error":{"code":1}}"#)), "an error reply does not clear the last reading")
    T.expect(!CodexAppServerParser.isEmptyResult(data(#"{"id":1,"result":{}}"#)), "another request's result is not ours")

    let old = CodexReading(primary: nil, secondary: nil, date: now.addingTimeInterval(-60))
    let fresh = CodexReading(primary: nil, secondary: nil, date: now)
    T.eq(CodexReading.newest(old, fresh), fresh, "newer reading wins")
    T.eq(CodexReading.newest(fresh, old), fresh, "newer reading wins either way")
    T.eq(CodexReading.newest(nil, old), old, "file only")
    T.eq(CodexReading.newest(old, nil), old, "live only")

    let status = #"""
    {"userStatus":{"email":"dummy@example.com","name":"Dummy","planStatus":{"planInfo":{"planName":"Pro"}},"cascadeModelConfigData":{"clientModelConfigs":[
    {"label":"Gemini 4 (High)","quotaInfo":{"remainingFraction":0.25,"resetTime":"1970-01-13T00:00:00Z"}},
    {"label":"Gemini 4 (Low)","quotaInfo":{"remainingFraction":0.25,"resetTime":"1970-01-13T00:00:00Z"}},
    {"label":"Flash (Low)","quotaInfo":{"remainingFraction":1.7,"resetTime":"1970-01-13T00:00:00.500Z"}},
    {"label":"Opus (Low)","quotaInfo":{"resetTime":"1970-01-14T00:00:00Z"}},
    {"label":"Sonnet (Low)","quotaInfo":{"resetTime":"1970-01-14T00:00:00Z"}},
    {"label":"GPT (Low)","quotaInfo":{"resetTime":"1970-01-14T00:00:00Z"}},
    {"label":"No quota (Low)"},
    {"quotaInfo":{"remainingFraction":0.5}}
    ]}}}
    """#
    let live = AntigravityStatusParser.live(from: data(status), now: now)
    T.eq(live?.plan, "Pro", "antigravity plan")
    T.eq(live?.quotas.map(\.name), ["Gemini 4", "Flash", "Opus +2"], "models with one quota are grouped")
    T.eq(live?.quotas.map(\.left), [0.25, 1, 0], "a missing fraction is zero and a big one clamps")
    T.eq(live?.quotas.last?.fullName, "Opus, Sonnet, GPT", "the full list stays for the tooltip")
    T.expect(live?.quotas.first?.resetsAt != nil, "reset date parses")
    T.expect(live?.quotas[1].resetsAt != nil, "reset date with fractions parses")
    T.expect(AntigravityStatusParser.live(from: data(#"{"userStatus":{"cascadeModelConfigData":{"clientModelConfigs":[{"label":"A","quotaInfo":{"remainingFraction":0.5,"resetTime":"bad"}}]}}}"#), now: now)?.quotas.first?.resetsAt == nil, "a bad reset is unknown")
    T.expect(AntigravityStatusParser.live(from: data("garbage"), now: now) == nil, "garbage status")
    func reply(_ labels: [String]) -> Data {
        let models = labels.map { ["label": $0, "quotaInfo": ["remainingFraction": 0.5]] as [String: Any] }
        return (try? JSONSerialization.data(withJSONObject: ["userStatus": ["cascadeModelConfigData": ["clientModelConfigs": models]]])) ?? Data()
    }
    var started = Date()
    let spaces = AntigravityStatusParser.live(from: reply([String(repeating: " ", count: 64_000) + "x"]), now: now)
    let brackets = AntigravityStatusParser.live(from: reply([String(repeating: "(", count: 64_000)]), now: now)
    T.expect(Date().timeIntervalSince(started) < 1, "a long label parses quickly")
    T.expect((spaces?.quotas.first?.name.count ?? 99) <= 48 && (brackets?.quotas.first?.name.count ?? 99) <= 48, "a long label is capped")
    started = Date()
    let many = AntigravityStatusParser.live(from: reply(Array(repeating: String(repeating: " ", count: 511), count: 7000)), now: now)
    T.expect(Date().timeIntervalSince(started) < 3, "many long labels parse quickly")
    T.expect(many != nil, "many long labels still parse")
    T.expect(AntigravityStatusParser.live(from: data(#"{"other":1}"#), now: now) == nil, "no user status")

    T.eq(LoopbackPorts.parse("p99\nf1\nn127.0.0.1:54785\nf2\nn127.0.0.1:54786\nn*:80\nn10.0.0.2:81\nn127.0.0.1:99999\nn127.0.0.1:x\n"), [54785, 54786], "only loopback ports")
    T.eq(ProcessArgs.value(of: "--t", in: ["a", "--t", "v", "--u=1"]), "v", "flag then value")
    T.eq(ProcessArgs.value(of: "--u", in: ["a", "--t", "v", "--u=1"]), "1", "flag with equals")
    T.eq(ProcessArgs.value(of: "--t", in: ["a", "--t"]), nil, "flag with no value")
    T.eq(ProcessArgs.value(of: "--z", in: ["a"]), nil, "absent flag")

    let quota = AntigravityQuota(name: "A", fullName: "A", left: 0.2, resetsAt: now.addingTimeInterval(600))
    func model(_ age: TimeInterval, _ item: AntigravityQuota = quota) -> AntigravityRowModel {
        AntigravityRowModel.make(AntigravityStatus(lastActive: now, model: "m", live: AntigravityLive(plan: "Pro", quotas: [item], date: now.addingTimeInterval(-age))), showLeft: true, now: now)
    }
    T.eq(model(0).detail, "Pro plan", "live detail needs no age")
    T.eq(model(0).quotas.first?.cell.text, "20%", "live quota left")
    T.eq(model(0).quotas.first?.reset, "Resets in 10m", "live quota reset")
    T.eq(model(7200).quotas.first?.cell.text, "~20%", "older live quota is marked")
    T.eq(model(7200).detail, "Pro plan · 2h ago", "older live detail")
    func liveDetail(plan: String?, age: TimeInterval) -> String {
        AntigravityRowModel.make(AntigravityStatus(lastActive: now, model: nil, live: AntigravityLive(plan: plan, quotas: [], date: now.addingTimeInterval(-age))), showLeft: true, now: now).detail
    }
    T.eq(liveDetail(plan: "Team Plan", age: 0), "Team Plan", "a plan name that says plan is not doubled")
    T.eq(liveDetail(plan: nil, age: 0), "Updated now", "no plan, fresh")
    T.eq(liveDetail(plan: nil, age: 7200), "Updated 2h ago", "no plan, older")
    T.eq(model(6 * 3600).quotas.first?.cell.text, "—", "expired live quota")
    let passed = AntigravityQuota(name: "A", fullName: "A", left: 0.2, resetsAt: now.addingTimeInterval(-60))
    T.eq(model(0, passed).quotas.first?.cell.text, "100%", "a passed reset is full")
    T.eq(model(0, passed).quotas.first?.reset, "Reset", "a passed reset is named")
    T.eq(AntigravityRowModel.make(AntigravityStatus(lastActive: now.addingTimeInterval(-60), model: "m"), showLeft: true, now: now).detail, "Last active 1m ago · m", "no live numbers")

    T.eq(LastActive.line(now.addingTimeInterval(-13 * 3600), now: now), "Last active 13h ago", "tool row second line")
    T.eq(LastActive.line(now, now: now), "Last active now", "tool row second line, just used")

    let stale = CodexReading(primary: CodexWindow(usedPercent: 5, windowMinutes: 300, resetsAt: now.addingTimeInterval(3600)),
                             secondary: CodexWindow(usedPercent: 17, windowMinutes: 10080, resetsAt: now.addingTimeInterval(86400)),
                             date: now.addingTimeInterval(-11 * 3600))
    T.eq(CodexRowModel.make(stale, showLeft: true, now: now).fiveHour.text, "—", "an 11 hour old 5h value is not trusted")
    T.eq(CodexRowModel.make(stale, showLeft: true, now: now).week.text, "83%", "a weekly value is fresh for a day")
    let older = CodexReading(primary: stale.primary, secondary: stale.secondary, date: now.addingTimeInterval(-2 * 86400))
    T.eq(CodexRowModel.make(older, showLeft: true, now: now).week.text, "~83%", "an older weekly value is marked")

    func profile(_ running: Bool, _ age: TimeInterval) -> AISnapshot.Profile {
        .init(folder: "F", name: "N", usage: .reading(ClaudeUsageReading(date: now.addingTimeInterval(-age), fiveHourUsed: nil, weekUsed: 1)), isRunning: running)
    }
    T.eq(AISnapshot.hasPausedProfile([profile(true, 3600)], now: now), true, "a running profile with an old reading is paused")
    T.eq(AISnapshot.hasPausedProfile([profile(true, 600)], now: now), false, "a recent reading is not paused")
    T.eq(AISnapshot.hasPausedProfile([profile(false, 3600)], now: now), false, "a closed profile is not paused")
}

func testAccountUsage() {
    func reading(_ seconds: Double, _ account: String?, week: Double) -> ClaudeUsageResult {
        .reading(ClaudeUsageReading(date: Date(timeIntervalSince1970: seconds), fiveHourUsed: nil, weekUsed: week, account: account))
    }
    let merged = AccountUsage.merged([reading(100, "a", week: 1), reading(300, "a", week: 3), reading(200, "b", week: 2),
                                      reading(50, nil, week: 9), .noData, .unreadable, reading(10, nil, week: 8)])
    T.eq(merged[0], reading(300, "a", week: 3), "older folder takes the account's newest reading")
    T.eq(merged[1], reading(300, "a", week: 3), "newest folder keeps its reading")
    T.eq(merged[2], reading(200, "b", week: 2), "another account is untouched")
    T.eq(merged[3], reading(50, nil, week: 9), "no account stays on its own")
    T.eq(merged[4], .noData, "no data stays")
    T.eq(merged[5], .unreadable, "unreadable stays")
    T.eq(merged[6], reading(10, nil, week: 8), "readings with no account never merge")
}

func testLocalTools() {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.appendingPathComponent("ai-meter-tools-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: home) }
    T.eq(LocalTools.read(home: home), [], "no tools on this Mac")
    let copilotLogs = home.appendingPathComponent(".copilot/logs")
    try? fm.createDirectory(at: copilotLogs, withIntermediateDirectories: true)
    T.eq(LocalTools.read(home: home), [], "Copilot logs alone are not use")
    let db = home.appendingPathComponent(".local/share/opencode/opencode.db")
    try? fm.createDirectory(at: db.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? Data().write(to: db)
    let when = Date(timeIntervalSince1970: 1_000_000)
    try? fm.setAttributes([.modificationDate: when], ofItemAtPath: db.path)
    try? fm.setAttributes([.modificationDate: when], ofItemAtPath: db.deletingLastPathComponent().appendingPathComponent("log").path)
    let found = LocalTools.read(home: home)
    T.eq(found.map(\.tool), [.openCode], "a tool appears only when found")
    T.eq(found.first?.lastActive, when, "last active is the file date")
    let status = LocalToolStatus(tool: .openCode, lastActive: when)
    T.eq(status.isRecent(now: when.addingTimeInterval(29 * 86400)), true, "used within 30 days")
    T.eq(status.isRecent(now: when.addingTimeInterval(31 * 86400)), false, "unused for over 30 days")
}

func testClaudeUsageParser() {
    let good = #"{"version":2,"samples":[{"t":1000,"org":"a","u":{"fh":10,"sd":20}},{"t":2000,"org":"a","u":{"fh":38,"sd":43}}]}"#
    if case .reading(let r) = ClaudeUsageParser.parse(data(good)) {
        T.eq(r.date, Date(timeIntervalSince1970: 2), "milliseconds become seconds")
        T.eq(r.fiveHourUsed, 38, "latest 5h")
        T.eq(r.weekUsed, 43, "latest week")
    } else { T.expect(false, "valid file parses") }

    if case .reading(let r) = ClaudeUsageParser.parse(data(#"{"samples":[{"t":5000,"u":{"sd":12}}]}"#)) {
        T.eq(r.fiveHourUsed, nil, "fh is optional")
        T.eq(r.weekUsed, 12, "sd read without fh")
    } else { T.expect(false, "missing fh still parses") }

    let mixed = #"{"samples":[{"t":1000,"org":"a","u":{"fh":5,"sd":6}},{"t":2000,"org":"b","u":{"sd":7}},{"t":2500,"org":"b","u":{}}]}"#
    if case .reading(let r) = ClaudeUsageParser.parse(data(mixed)) {
        T.eq(r.date, Date(timeIntervalSince1970: 2), "empty sample is skipped")
        T.eq(r.account, "b", "account comes from the same sample")
        T.eq(r.fiveHourUsed, nil, "a weekly-only sample has no 5h")
        T.eq(r.weekUsed, 7, "weekly-only value")
    } else { T.expect(false, "mixed samples parse") }
    let switched = #"{"samples":[{"t":1000,"org":"b","u":{"fh":5,"sd":7}},{"t":3000,"org":"c","u":{}}]}"#
    if case .reading(let r) = ClaudeUsageParser.parse(data(switched)) {
        T.eq(r.account, "c", "a new account keeps its own id")
        T.eq(r.date, Date(timeIntervalSince1970: 3), "a new account keeps its own date")
        T.eq(r.weekUsed, nil, "a new account never shows the old account's values")
    } else { T.expect(false, "account switch parses") }
    if case .reading(let r) = ClaudeUsageParser.parse(data(#"{"samples":[{"t":4000,"u":{}}]}"#)) {
        T.eq(r.date, Date(timeIntervalSince1970: 4), "only empty samples keep the last date")
        T.eq(r.weekUsed, nil, "only empty samples have no value")
    } else { T.expect(false, "only empty samples parse") }

    if case .reading(let r) = ClaudeUsageParser.parse(data(#"{"samples":[{"t":1000,"org":"","u":{"sd":1}}]}"#)) {
        T.eq(r.account, nil, "an empty account is no account")
    } else { T.expect(false, "empty account parses") }

    T.eq(ClaudeUsageParser.parse(data(#"{"samples":[]}"#)), .noData, "empty samples")
    T.eq(ClaudeUsageParser.parse(data(#"[1,2]"#)), .unreadable, "array root is a format change")
    T.eq(ClaudeUsageParser.parse(data(#"{"other":1}"#)), .unreadable, "no samples key")
    T.eq(ClaudeUsageParser.parse(data("not json")), .unreadable, "garbage")
    T.eq(ClaudeUsageParser.parse(data(#"{"samples":[{"t":"x","u":{"fh":1}}]}"#)), .unreadable, "bad timestamp")

    if case .reading(let r) = ClaudeUsageParser.parse(data(#"{"samples":[{"t":1,"u":{"fh":150,"sd":-4}}]}"#)) {
        T.eq(r.fiveHourUsed, 100, "above 100 clamps")
        T.eq(r.weekUsed, nil, "negative is dropped")
    } else { T.expect(false, "out of range still parses") }
}

func testCodexUsageParser() {
    let line = #"{"timestamp":"t","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":18.0,"window_minutes":300,"resets_at":1700000000},"secondary":{"used_percent":41.5,"window_minutes":10080,"resets_at":1700100000}}}}"#
    let empty = #"{"type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":null,"secondary":null}}}"#
    let noise = #"{"type":"response_item","payload":{"text":"rate_limits appears in text"}}"#

    var r = CodexUsageParser.lastReading(tail: data(line + "\n" + noise + "\n"), dropFirstLine: false)
    T.eq(r?.primary?.usedPercent, 18, "primary used")
    T.eq(r?.primary?.windowMinutes, 300, "primary window")
    T.eq(r?.primary?.resetsAt, Date(timeIntervalSince1970: 1_700_000_000), "reset in epoch seconds")
    T.eq(r?.secondary?.usedPercent, 41.5, "secondary used")

    r = CodexUsageParser.lastReading(tail: data(line + "\n" + empty + "\n"), dropFirstLine: false)
    T.eq(r?.primary?.usedPercent, 18, "null limits fall back to the earlier event")

    T.eq(CodexUsageParser.lastReading(tail: data(empty), dropFirstLine: false), nil, "only null limits")
    T.eq(CodexUsageParser.lastReading(tail: data(noise), dropFirstLine: false), nil, "no limits")
    T.eq(CodexUsageParser.lastReading(tail: data(String(line.dropFirst(12)) + "\n"), dropFirstLine: true), nil, "partial first line skipped")
    T.eq(CodexUsageParser.lastReading(tail: data(line + "\n{\"broken"), dropFirstLine: false)?.primary?.usedPercent, 18, "truncated last line skipped")
    T.eq(CodexUsageParser.lastReading(tail: data(line), dropFirstLine: false)?.date, nil, "an unreadable time falls back to the file date")
    let timed = line.replacingOccurrences(of: #""timestamp":"t""#, with: #""timestamp":"2026-11-11T03:04:05.678Z""#)
    T.eq(CodexUsageParser.lastReading(tail: data(timed + "\n" + noise + "\n"), dropFirstLine: false)?.date,
         Date(timeIntervalSince1970: 1_794_366_245.678), "the event's own time dates the reading")
    let plain = line.replacingOccurrences(of: #""timestamp":"t""#, with: #""timestamp":"2026-11-11T03:04:05Z""#)
    T.eq(CodexUsageParser.lastReading(tail: data(plain), dropFirstLine: false)?.date,
         Date(timeIntervalSince1970: 1_794_366_245), "a time without fractions also parses")
    T.eq(TokenFormat.short(999_949), "999.9K", "just under a million stays in K")
    T.eq(TokenFormat.short(999_960), "1.0M", "a value that rounds to 1000K becomes 1.0M")
    T.eq(TokenFormat.short(1_500), "1.5K", "thousands")
}

func testCodexFiles() {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ai-meter-tests-\(UUID().uuidString)")
    let nested = dir.appendingPathComponent("2026/11/05")
    try? FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let withLimits = #"{"payload":{"rate_limits":{"primary":{"used_percent":7,"window_minutes":300,"resets_at":1}}}}"# + "\n"
    let older = nested.appendingPathComponent("a.jsonl"), newer = nested.appendingPathComponent("b.jsonl")
    try? Data(withLimits.utf8).write(to: older)
    try? Data("{\"payload\":{}}\n".utf8).write(to: newer)
    try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -600)], ofItemAtPath: older.path)

    T.eq(CodexProvider.read(root: dir)?.primary?.usedPercent, 7, "walks back past a session without limits")
    T.eq(CodexProvider.read(root: dir.appendingPathComponent("missing")), nil, "missing folder")

    let link = nested.appendingPathComponent("c.jsonl")
    try? FileManager.default.createSymbolicLink(at: link, withDestinationURL: older)
    T.expect(SafeFile.tail(link, maxBytes: 100) == nil, "symlink refused")
    T.eq(SafeFile.tail(older, maxBytes: 8)?.data.count, 8, "tail reads the end only")
    T.eq(SafeFile.tail(older, maxBytes: 8)?.truncated, true, "tail reports truncation")
}

func testAntigravityParser() {
    T.eq(AntigravityParser.model(from: "x: 1\nlast_selected_agent_model: MODEL_ONE\ny: 2\n"), "MODEL_ONE", "bare value")
    T.eq(AntigravityParser.model(from: #"last_selected_agent_model: "Model Two""#), "Model Two", "quoted value")
    T.eq(AntigravityParser.model(from: "nothing here"), nil, "absent")
    T.eq(AntigravityParser.model(from: "last_selected_agent_model: MODEL_PLACEHOLDER_M1"), nil, "an internal id is not shown")
}

func testSessionParser() {
    let tail = #"{"cwd":"/tmp/one"}"# + "\n"
        + #"{"cwd":"/work/two","message":{"usage":{"input_tokens":10,"cache_read_input_tokens":20,"cache_creation_input_tokens":30,"output_tokens":40}}}"# + "\n"
        + #"{"broken"#
    let r = SessionTail.claude(data(tail), dropFirstLine: false)
    T.eq(r.project, "two", "last cwd wins")
    T.eq(r.tokens, 100, "last usage summed")
    let codex = #"{"payload":{"cwd":"/work/three"}}"# + "\n" + #"{"payload":{"info":{"total_token_usage":{"total_tokens":55}}}}"# + "\n"
    let c = SessionTail.codex(data(codex), dropFirstLine: false)
    T.eq(c.project, "three", "codex cwd")
    T.eq(c.tokens, 55, "codex total")
    T.eq(SessionTail.claude(data("{}"), dropFirstLine: false).tokens, nil, "tokens optional")
    let overflow = #"{"message":{"usage":{"input_tokens":9223372036854775807,"output_tokens":1}}}"#
    T.eq(SessionTail.claude(data(overflow), dropFirstLine: false).tokens, Int.max, "token sum saturates")

    let hugePast = #"{"samples":[{"t":-1e300,"u":{"fh":10,"sd":20}}]}"#
    let hugeNow = Date(timeIntervalSince1970: 100_000)
    let oldRow = ProfileRowModel.make(name: "Max", usage: ClaudeUsageParser.parse(data(hugePast)), running: false, showLeft: true, now: hugeNow)
    T.expect(oldRow.status.contains("365000d"), "huge past sample builds a clamped row")
    let hugeReset = CodexReading(primary: CodexWindow(usedPercent: 7, windowMinutes: 300, resetsAt: Date(timeIntervalSince1970: 1e300)), secondary: nil)
    T.eq(CodexRowModel.make(hugeReset, showLeft: true, now: hugeNow).detail, "5h resets in 365000d", "huge reset date builds a clamped row")
}

func testClaudeCode() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let account = #"{"type":"control_response","response":{"subtype":"success","request_id":"account","response":{"account":{"email":"someone@example.com"},"stored_login_organization_uuid":"org-1"}}}"#
    let usage = #"{"type":"control_response","response":{"subtype":"success","request_id":"usage","response":{"subscription_type":"max","rate_limits_available":true,"rate_limits":{"limits":[{"kind":"session","percent":28,"resets_at":"1970-01-12T14:46:40.402020+00:00"},{"kind":"weekly_all","percent":4,"resets_at":"1970-01-13T13:46:40+00:00"},{"kind":"weekly_scoped","percent":150,"resets_at":null,"scope":{"model":{"display_name":"Sample"}}},{"kind":"weekly_scoped","percent":9,"scope":null},{"kind":"other","percent":77}]}}}}"#

    var replies = ClaudeCodeReplies(label: ".sample", now: now)
    T.expect(replies.consume(data("garbage")) == nil, "garbage does not end the wait")
    T.expect(replies.consume(data(#"{"type":"system","subtype":"init"}"#)) == nil, "another message does not end the wait")
    T.expect(replies.consume(data(#"{"type":"control_response","response":{"subtype":"success","request_id":"else","response":{}}}"#)) == nil, "another reply does not end the wait")
    T.expect(replies.consume(data(account)) == nil, "the sign-in reply waits for the usage reply")
    guard case .reading(let read)? = replies.consume(data(usage)) else { return T.expect(false, "claude code usage is read") }
    T.eq(read.label, ".sample", "claude code keeps its folder label")
    T.eq(read.plan, "max", "claude code plan")
    T.eq(read.reading.account, "org-1", "claude code account comes from the sign-in reply")
    T.eq(read.reading.date, now, "a live reading is dated now")
    T.eq(read.reading.fiveHourUsed, 28, "claude code session window")
    T.expect(abs((read.reading.fiveHourResetsAt?.timeIntervalSince1970 ?? 0) - 1_003_600) < 1, "a six-digit fraction still parses")
    T.eq(read.reading.weekUsed, 4, "claude code weekly window")
    T.eq(read.reading.weekResetsAt, Date(timeIntervalSince1970: 1_086_400), "claude code weekly reset")
    T.eq(read.reading.scoped, [ScopedQuota(name: "Sample", used: 100, resetsAt: nil)], "a scoped window needs a name and is clamped")
    T.expect(!String(describing: read).contains("example.com"), "the email in the sign-in reply is never kept")

    var named = ClaudeCodeReplies(label: "", now: now)
    let older = #"{"type":"control_response","response":{"subtype":"success","request_id":"usage","response":{"rate_limits":{"seven_day":{"utilization":31,"resets_at":"1970-01-13T13:46:40+00:00"},"five_hour":null}}}}"#
    guard case .reading(let fallback)? = named.consume(data(older)) else { return T.expect(false, "named windows are read without a list") }
    T.eq(fallback.reading.weekUsed, 31, "named weekly window")
    T.expect(fallback.reading.fiveHourUsed == nil && fallback.reading.account == nil, "no session window and no account")

    func verdict(_ line: String) -> String {
        var fresh = ClaudeCodeReplies(label: "", now: now)
        switch fresh.consume(data(line)) {
        case .reading?: return "reading"
        case .empty?: return "empty"
        case .unavailable?: return "unavailable"
        case nil: return "waiting"
        }
    }
    T.eq(verdict(#"{"type":"control_response","response":{"subtype":"success","request_id":"usage","response":{"rate_limits_available":false,"rate_limits":null}}}"#), "empty", "signed out clears the reading")
    T.eq(verdict(#"{"type":"control_response","response":{"subtype":"success","request_id":"usage","response":{"rate_limits":{"limits":[]}}}}"#), "empty", "no windows clears the reading")
    T.eq(verdict(#"{"type":"control_response","response":{"subtype":"error","request_id":"usage","error":"x"}}"#), "unavailable", "an error keeps the last reading")
    T.eq(verdict(#"{"type":"control_response","response":{"subtype":"error","request_id":"account","error":"x"}}"#), "unavailable", "a failed start keeps the last reading")
    T.eq(verdict(#"{"type":"control_response","response":{"subtype":"success","request_id":"usage","response":{"rate_limits":{"limits":[{"kind":"session","percent":"28"},{"kind":"weekly_all","percent":-1}]}}}}"#), "empty", "bad numbers are not windows")

    func file(_ account: String?, minutesAgo: Double, week: Double) -> ClaudeUsageResult {
        .reading(ClaudeUsageReading(date: now.addingTimeInterval(-minutesAgo * 60), fiveHourUsed: 10, weekUsed: week, account: account))
    }
    func live(_ account: String?, minutesAgo: Double, label: String = "") -> ClaudeCodeAccount {
        ClaudeCodeAccount(label: label, plan: "pro", reading: ClaudeUsageReading(
            date: now.addingTimeInterval(-minutesAgo * 60), fiveHourUsed: 50, weekUsed: 60, account: account,
            fiveHourResetsAt: now.addingTimeInterval(3600), weekResetsAt: now.addingTimeInterval(-60),
            scoped: [ScopedQuota(name: "Sample", used: 20, resetsAt: now.addingTimeInterval(86400))]))
    }
    func week(_ result: ClaudeUsageResult) -> Double? {
        if case .reading(let reading) = result { return reading.weekUsed }
        return nil
    }
    let files = [file("a", minutesAgo: 2, week: 1), file("b", minutesAgo: 30, week: 2), .noData, file(nil, minutesAgo: 1, week: 3)]
    let mixed = AccountUsage.withLive(files: files, live: [live("a", minutesAgo: 5).reading, live("b", minutesAgo: 40).reading, live("c", minutesAgo: 0).reading], now: now)
    T.eq(mixed.count, files.count, "one result per profile, live readings add none")
    T.eq(week(mixed[0]), 60, "a young live reading beats a newer file sample")
    T.eq(week(mixed[1]), 2, "an old live reading loses to a newer file sample")
    T.eq(mixed[2], .noData, "a profile without data stays so")
    T.eq(week(mixed[3]), 3, "a reading without an account takes no one else's")
    T.eq(week(AccountUsage.withLive(files: [file("b", minutesAgo: 90, week: 2)], live: [live("b", minutesAgo: 40).reading], now: now)[0]), 60, "an old live reading still beats an older file")

    let rest = AccountUsage.unmatched([live("a", minutesAgo: 0), live("c", minutesAgo: 0, label: ".one"), live("c", minutesAgo: 0, label: ".two"), live(nil, minutesAgo: 0, label: ".three")], files: files)
    T.eq(rest.map(\.label), [".one", ".three"], "a row only for accounts no profile shows, once each")

    let cells = QuotaCells.make(live("a", minutesAgo: 0).reading, showLeft: true, now: now)
    T.eq(cells.fiveHour.text, "50%", "live session cell")
    T.eq(cells.fiveHourReset, "Resets in 1h", "session reset text")
    T.eq(cells.week.text, "100%", "a passed reset reads as full")
    T.eq(cells.weekReset, "Reset", "passed reset text")
    T.eq(cells.extras.map(\.name), ["Sample"], "a scoped window becomes a line")
    T.eq(cells.extras.first?.cell.text, "80%", "scoped line value")
    T.eq(cells.extras.first?.reset, "Resets in 1d", "scoped line reset")
    T.eq(QuotaCells.make(ClaudeUsageReading(date: now, fiveHourUsed: nil, weekUsed: 5), showLeft: true, now: now).fiveHour, .noFiveHour, "a plan without a session window says so")
    let plain = ProfileRowModel.make(name: "One", usage: file("a", minutesAgo: 2, week: 1), running: true, showLeft: true, now: now)
    T.expect(plain.fiveHourReset.isEmpty && plain.extras.isEmpty, "a file reading has no reset and no extra line")
    let twin = ProfileRowModel.make(name: "Two", usage: .reading(live("a", minutesAgo: 0).reading), running: false, showLeft: true, now: now, sameAccountAs: "One")
    T.expect(twin.extras.isEmpty, "a profile on the same account does not repeat the extra lines")

    T.eq(ClaudeCodeRowModel.make(live("c", minutesAgo: 0), showLeft: true, now: now).detail, "Pro plan", "claude code row with the default folder")
    T.eq(ClaudeCodeRowModel.make(live("c", minutesAgo: 12, label: ".sample"), showLeft: true, now: now).detail, "Pro plan · .sample · 12m ago", "claude code row with a folder and an age")
    T.eq(ClaudeCodeRowModel.make(ClaudeCodeAccount(label: "", plan: nil, reading: live("c", minutesAgo: 0).reading), showLeft: true, now: now).detail, "Current account", "claude code row with nothing to say")

    guard let work = ProcessInfo.processInfo.environment["AIMETERBAR_TEST_DIR"] else { return }
    let home = URL(fileURLWithPath: work).appendingPathComponent("claude-code-home")
    let manager = FileManager.default
    for folder in [".claude", ".second", ".third", ".plain", "Visible"] {
        try? manager.createDirectory(at: home.appendingPathComponent(folder), withIntermediateDirectories: true)
    }
    for folder in [".claude", ".third", ".second", "Visible"] {
        manager.createFile(atPath: home.appendingPathComponent(folder).appendingPathComponent(".claude.json").path, contents: Data("{}".utf8))
    }
    let found = ClaudeCodeFolders.found(home: home)
    T.eq(found.map(\.label), ["", ".second", ".third"], "the default folder, then hidden folders Claude Code wrote into")
    T.expect(found[0].configDir == nil, "the default folder is never named to Claude Code")
    T.eq(found[1].configDir?.lastPathComponent, ".second", "another folder is named by its path")
    T.eq(ClaudeCodeFolders.found(home: home.appendingPathComponent("missing")), [], "no Claude Code, no folder")
}
