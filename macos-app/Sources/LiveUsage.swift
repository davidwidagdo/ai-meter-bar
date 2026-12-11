import Foundation

private final class LineReader<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private let done = DispatchSemaphore(value: 0)
    private var buffer = Data()
    private var result: LiveRead<Value> = .unavailable
    private var finished = false
    private var step: (Data) -> LiveRead<Value>?
    private let maxBytes = 1_000_000

    // The step returns nil for a line that does not end the wait.
    init(step: @escaping (Data) -> LiveRead<Value>?) { self.step = step }

    func consume(_ chunk: Data) {
        lock.lock()
        defer { lock.unlock() }
        guard !finished else { return }
        if chunk.isEmpty || buffer.count + chunk.count > maxBytes {
            finish()
            return
        }
        buffer.append(chunk)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer.subdata(in: buffer.startIndex..<newline)
            buffer.removeSubrange(buffer.startIndex...newline)
            if let verdict = step(line) {
                result = verdict
                finish()
                return
            }
        }
    }

    private func finish() {
        finished = true
        done.signal()
    }

    func wait(timeout: TimeInterval) -> LiveRead<Value> {
        _ = done.wait(timeout: .now() + timeout)
        lock.lock()
        defer { lock.unlock() }
        return result
    }
}

// Starts a tool's own command once, asks over its standard input and ends it.
enum ToolSession {
    private static let timeout: TimeInterval = 8

    static func ask<Value>(path: String, arguments: [String], environment edit: (inout [String: String]) -> Void = { _ in },
                           requests: [String], step: @escaping (Data) -> LiveRead<Value>?) -> LiveRead<Value> {
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        // The caller's folder could hold project settings the tool would load.
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        // An npm install starts with env node, and a login item gets only the system PATH.
        var environment = ProcessInfo.processInfo.environment
        let folder = (path as NSString).deletingLastPathComponent
        environment["PATH"] = ([folder, "/opt/homebrew/bin", "/usr/local/bin"] + [environment["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")
        edit(&environment)
        process.environment = environment
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let reader = LineReader(step: step)
        output.fileHandleForReading.readabilityHandler = { reader.consume($0.availableData) }
        guard (try? process.run()) != nil else {
            output.fileHandleForReading.readabilityHandler = nil
            return .unavailable
        }
        // A tool that exits early must not take this app down with SIGPIPE.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try? input.fileHandleForWriting.write(contentsOf: Data((requests.joined(separator: "\n") + "\n").utf8))
        let reading = reader.wait(timeout: timeout)
        output.fileHandleForReading.readabilityHandler = nil
        try? input.fileHandleForWriting.close()
        LocalCommand.stop(process)
        return reading
    }

    static func firstExecutable(_ candidates: [String]) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return candidates.map { $0.hasPrefix("~/") ? home + $0.dropFirst(1) : $0 }.first(where: FileManager.default.isExecutableFile(atPath:))
    }
}

// Starts Codex's own tool once and ends it, so the bar never touches the Codex login.
enum CodexAppServer {
    private static let candidates = [
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex",
        "/Applications/Codex.app/Contents/Resources/codex",
        "/opt/homebrew/bin/codex",
        "/usr/local/bin/codex",
        "~/.local/bin/codex",
    ]

    static func read(now: Date = Date()) -> LiveRead<CodexReading> {
        guard let path = ToolSession.firstExecutable(candidates) else { return .unavailable }
        let requests = [
            #"{"method":"initialize","id":1,"params":{"clientInfo":{"name":"ai_meter_bar","title":"AI Meter Bar","version":"2.0.0"}}}"#,
            #"{"method":"initialized","params":{}}"#,
            #"{"method":"account/rateLimits/read","id":\#(CodexAppServerParser.requestID)}"#,
        ]
        return ToolSession.ask(path: path, arguments: ["app-server"], requests: requests) { line in
            if let reading = CodexAppServerParser.reading(fromLine: line, now: now) { return .reading(reading) }
            guard CodexAppServerParser.isReply(line) else { return nil }
            return CodexAppServerParser.isEmptyResult(line) ? .empty : .unavailable
        }
    }
}

// Starts Claude Code once per folder and ends it, so the bar never touches a Claude login.
enum ClaudeCodeCLI {
    private static let candidates = ["~/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "~/.claude/local/claude"]
    // Safe mode runs no hooks, plugins or MCP servers; bare mode would also drop the sign-in.
    private static let arguments = ["--safe-mode", "--print", "--input-format", "stream-json", "--output-format", "stream-json",
                                    "--verbose", "--no-session-persistence"]
    private static let inherited = ["CLAUDE_CONFIG_DIR", "CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT"]

    static var isInstalled: Bool { ToolSession.firstExecutable(candidates) != nil }

    static func read(_ folder: ClaudeCodeFolder, now: Date = Date()) -> LiveRead<ClaudeCodeAccount> {
        guard let path = ToolSession.firstExecutable(candidates) else { return .unavailable }
        let requests = [
            #"{"type":"control_request","request_id":"\#(ClaudeCodeReplies.accountRequest)","request":{"subtype":"initialize"}}"#,
            #"{"type":"control_request","request_id":"\#(ClaudeCodeReplies.usageRequest)","request":{"subtype":"get_usage","skip_behaviors":true}}"#,
        ]
        var replies = ClaudeCodeReplies(label: folder.label, now: now)
        return ToolSession.ask(path: path, arguments: arguments, environment: { environment in
            inherited.forEach { environment[$0] = nil }
            if let dir = folder.configDir { environment["CLAUDE_CONFIG_DIR"] = dir.path }
        }, requests: requests) { replies.consume($0) }
    }

    // One process per folder at the same time; a folder that does not answer keeps its last reading.
    static func readAll(keeping last: [ClaudeCodeAccount], now: Date = Date()) -> [ClaudeCodeAccount] {
        let folders = ClaudeCodeFolders.found()
        let lock = NSLock()
        var results = [ClaudeCodeAccount?](repeating: nil, count: folders.count)
        DispatchQueue.concurrentPerform(iterations: folders.count) { index in
            let folder = folders[index]
            let next = read(folder, now: now).next(keeping: last.first { $0.label == folder.label })
            lock.lock()
            results[index] = next
            lock.unlock()
        }
        return results.compactMap { $0 }
    }
}

// Asks the server Antigravity already runs on this Mac; nothing leaves the loopback address.
enum AntigravityServer {
    private static let binarySuffix = "/Antigravity.app/Contents/Resources/bin/language_server"
    private static let route = "/exa.language_server_pb.LanguageServerService/GetUserStatus"
    private static let maxBytes = 4_000_000

    static func read(now: Date = Date()) -> LiveRead<AntigravityLive> {
        guard let pid = serverPID(), let started = startTime(pid),
              let token = ProcessArgs.value(of: "--csrf_token", in: ProcessArgs.read(pid: pid)),
              let listing = LocalCommand.output("/usr/sbin/lsof", ["-nP", "-a", "-p", "\(pid)", "-iTCP", "-sTCP:LISTEN", "-Fn"]) else { return .unavailable }
        var answered = false
        for port in LoopbackPorts.parse(String(decoding: listing, as: UTF8.self)) {
            guard let data = request(port: port, token: token) else { continue }
            // If the server ended meanwhile, another process may hold its port and have answered.
            guard startTime(pid) == started else { return .unavailable }
            if let live = AntigravityStatusParser.live(from: data, now: now) { return .reading(live) }
            answered = true
        }
        return answered ? .empty : .unavailable
    }

    // Tells one process from a later one with the same pid; another user's process is never asked.
    private static func startTime(_ pid: pid_t) -> UInt64? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_uid == getuid() else { return nil }
        return info.pbi_start_tvsec &* 1_000_000 &+ info.pbi_start_tvusec
    }

    private static func serverPID() -> pid_t? {
        let capacity = proc_listallpids(nil, 0)
        guard capacity > 0 else { return nil }
        var pids = [pid_t](repeating: 0, count: Int(capacity) * 2)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard count > 0 else { return nil }
        var path = [CChar](repeating: 0, count: 4096)
        return pids.prefix(Int(count)).first { pid in
            proc_pidpath(pid, &path, UInt32(path.count)) > 0 && String(cString: path).hasSuffix(binarySuffix)
        }
    }

    private static func request(port: Int, token: String) -> Data? {
        guard let url = URL(string: "http://127.0.0.1:\(port)\(route)") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 2)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
        request.setValue(token, forHTTPHeaderField: "X-Codeium-Csrf-Token")
        request.httpBody = Data(#"{"metadata":{"ideName":"antigravity","extensionName":"antigravity","locale":"en"}}"#.utf8)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        configuration.timeoutIntervalForResource = 3
        let fetcher = CappedFetcher(configuration: configuration)
        defer { fetcher.invalidate() }
        let box = ReplyBox()
        fetcher.fetch(request, maxBytes: maxBytes) { result in
            box.finish(result.status == 200 ? result.data : nil)
        }
        return box.wait(timeout: 3)
    }
}

private final class ReplyBox: @unchecked Sendable {
    private let lock = NSLock()
    private let done = DispatchSemaphore(value: 0)
    private var data: Data?

    func finish(_ value: Data?) {
        lock.lock()
        data = value
        lock.unlock()
        done.signal()
    }

    func wait(timeout: TimeInterval) -> Data? {
        _ = done.wait(timeout: .now() + timeout)
        lock.lock()
        defer { lock.unlock() }
        return data
    }
}

enum LocalCommand {
    static func output(_ path: String, _ arguments: [String], timeout: TimeInterval = 2) -> Data? {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
            if process.isRunning { process.terminate() }
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }

    static func stop(_ process: Process) {
        guard process.isRunning else {
            process.waitUntilExit()
            return
        }
        process.terminate()
        for _ in 0..<20 where process.isRunning { usleep(100_000) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
    }
}

struct LiveUsage {
    var codex: CodexReading?
    var antigravity: AntigravityLive?
    var claudeCode: [ClaudeCodeAccount] = []

    mutating func update() {
        // A hidden tool is not asked, so the bar handles no session value it will not show.
        if Settings.shared.showCodex { codex = CodexAppServer.read().next(keeping: codex) }
        if Settings.shared.showAntigravity { antigravity = AntigravityServer.read().next(keeping: antigravity) }
    }

    mutating func updateClaudeCode() {
        claudeCode = Settings.shared.showClaudeCode ? ClaudeCodeCLI.readAll(keeping: claudeCode) : []
    }
}
