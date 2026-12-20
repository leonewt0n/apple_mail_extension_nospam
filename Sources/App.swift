import SwiftUI
import ServiceManagement

struct Account: Codable, Identifiable {
    let id, name: String
    let paths: [[String]]
}
struct Route: Codable, Equatable, Identifiable {
    let id: String
    var source, target: [String]
}
struct Attempt: Codable { let key: String; let time: Double }
struct Request: Codable {
    var discover = false, preview = false
    var routes: [Route] = []
    var history: [Attempt] = []
}
struct Report: Codable {
    let history: [Attempt]
    let moved, held, errors, remaining: Int
}
enum Failure: Error { case denied, unavailable }

func execute(_ request: Request) throws -> Data {
    let script = try String(contentsOf: Bundle.main.url(forResource:"Mail", withExtension:"js")!, encoding:.utf8)
    let json = String(decoding:try JSONEncoder().encode(request), as:UTF8.self)
    let input = script + "\nfunction run(){return JSON.stringify(perform(Application('Mail'), \(json), Date.now()/1000))}"
    let process = Process(), output = Pipe(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath:"/usr/bin/osascript")
    process.arguments = ["-l","JavaScript","-"]
    process.standardInput = pipe
    process.standardOutput = output
    process.standardError = output
    try process.run()
    DispatchQueue.global().asyncAfter(deadline:.now()+120) {
        if process.isRunning { process.terminate() }
    }
    try pipe.fileHandleForWriting.write(contentsOf: Data(input.utf8))
    try pipe.fileHandleForWriting.close()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    if process.terminationStatus != 0 {
        throw String(decoding:data,as:UTF8.self).contains("-1743") ? Failure.denied : Failure.unavailable
    }
    return data
}

@MainActor final class Model: ObservableObject {
    @Published var accounts: [Account] = []
    @Published var routes: [Route] = [] { didSet { previewed = false } }
    @Published var previewed = false
    @Published var busy = false
    @Published var status = "Connect Mail to choose your folders."
    @Published var enabled = UserDefaults.standard.bool(forKey:"active")
    @Published var total = UserDefaults.standard.integer(forKey:"total")
    @Published var login = SMAppService.mainApp.status == .enabled
    private var history: [Attempt] = []
    private var failures = 0
    private var next = Date.distantPast
    private let prefs = UserDefaults.standard

    init() {
        routes = (try? JSONDecoder().decode([Route].self,from:prefs.data(forKey:"routes") ?? Data())) ?? []
        history = (try? JSONDecoder().decode([Attempt].self,from:prefs.data(forKey:"history") ?? Data())) ?? []
        if routes.isEmpty { pause() }
        if !enabled { status = "Connect Mail to review your folders." }
    }
    func pause() {
        enabled = false
        prefs.set(false,forKey:"active")
        status = busy ? "Pausing after current batch…" : "Paused"
    }
    func start() {
        guard previewed, valid else { return }
        prefs.set(try? JSONEncoder().encode(selected),forKey:"routes")
        enabled = true
        prefs.set(true,forKey:"active")
        scan(force:true)
    }
    var selected: [Route] { routes.filter { !$0.source.isEmpty } }
    var valid: Bool {
        !selected.isEmpty && selected.allSatisfy { !$0.target.isEmpty && $0.source != $0.target }
    }
    func scan(force: Bool = false) {
        if enabled && valid && (force || Date() >= next) {
            run(Request(routes:selected,history:history))
        }
    }
    func arrival() {
        guard enabled, !busy, failures == 0 else { return }
        // Coalesce download bursts and allow Mail to finish filing.
        next = min(next, Date().addingTimeInterval(6))
    }
    func run(_ request: Request) {
        guard !busy else { return }
        busy = true
        previewed = false
        status = "Checking Mail…"
        Task {
            defer { busy = false }
            do {
                let data = try await Task.detached { try execute(request) }.value
                if request.discover {
                    let list = try JSONDecoder().decode([Account].self,from:data)
                    let old = routes
                    accounts = list
                    routes = list.map { a in
                        let saved = old.first { $0.id == a.id }
                        func pick(_ saved: [String]?, _ names: [String]) -> [String] {
                            if let saved { return a.paths.contains(saved) ? saved : [] }
                            let matches = a.paths.filter { names.contains($0.last?.lowercased() ?? "") }
                            return matches.count == 1 ? matches[0] : []
                        }
                        return Route(id:a.id,source:pick(saved?.source,["junk","spam","junk email"]),
                                     target:pick(saved?.target,["inbox"]))
                    }
                    status = list.isEmpty ? "No enabled accounts found." : "Check every folder pair before previewing."
                    return
                }
                let r = try JSONDecoder().decode(Report.self,from:data)
                if request.preview {
                    previewed = r.errors == 0
                    status = previewed ? "\(r.remaining) messages ready across \(selected.count) accounts." : "Folder check failed. Reconnect Mail."
                    return
                }
                history = r.history
                prefs.set(try JSONEncoder().encode(history),forKey:"history")
                total += r.moved
                prefs.set(total,forKey:"total")
                failures = r.errors == 0 ? 0 : min(4,failures+1)
                status = "\(Date().formatted(date:.omitted,time:.shortened)) • \(r.moved) verified, \(r.held) held, \(r.errors) errors"
            } catch {
                failures = min(4,failures+1)
                if case Failure.denied = error {
                    pause()
                    status = "Allow Mail in System Settings → Privacy & Security → Automation."
                } else { status = "Mail unavailable or timed out. Check access and folders." }
            }
            next = Date().addingTimeInterval(60 * pow(2,Double(failures)))
        }
    }
    func toggleLogin() {
        do {
            if login { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
            login = SMAppService.mainApp.status == .enabled
            if !login && SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch { status = "Check Login Items in System Settings." }
    }
}

struct Panel: View {
    @ObservedObject var model: Model
    var body: some View {
        VStack(alignment:.leading, spacing:16) {
            Label("SpamReturn", systemImage:"tray.and.arrow.down.fill").font(.title.bold())
            Text(model.enabled ? "Automatic recovery on • \(model.total) moves verified" : "Automatic recovery off • \(model.total) moves verified")
            Text("Mail may open automatically. Every message in the selected source folders will move to Inbox, including phishing and manually marked spam. Changes may sync to other devices.").foregroundStyle(.secondary)
            ScrollView {
                ForEach($model.routes) { $route in
                    VStack(alignment:.leading) {
                        if let account = model.accounts.first(where: { $0.id == route.id }) {
                            Text(account.name).bold()
                            Picker("Junk",selection:$route.source) {
                                Text("Skip account").tag([String]())
                                ForEach(account.paths,id:\.self) { Text($0.joined(separator:" › ")).tag($0) }
                            }
                            Picker("Inbox",selection:$route.target) {
                                Text("Choose folder").tag([String]())
                                ForEach(account.paths,id:\.self) { Text($0.joined(separator:" › ")).tag($0) }
                            }
                        } else {
                            Text(route.source.joined(separator:" › ") + " → " + route.target.joined(separator:" › "))
                        }
                        Divider()
                    }
                }
            }.disabled(model.enabled || model.busy)
            Text(model.status).font(.callout).textSelection(.enabled)
            HStack {
                if model.enabled {
                    Button("Pause") { model.pause() }
                    Button("Check now") { model.scan(force:true) }.disabled(model.busy)
                } else {
                    Button("Connect Mail") { model.run(Request(discover:true)) }.disabled(model.busy)
                    Button("Preview") { model.run(Request(preview:true,routes:model.selected)) }
                        .disabled(model.busy || !model.valid || model.accounts.isEmpty)
                    Button("Enable & move all") { model.start() }.buttonStyle(.borderedProminent)
                        .disabled(!model.previewed || model.busy)
                }
            }
            Divider()
            HStack {
                Toggle("Open at login",isOn:Binding(get:{model.login},set:{_ in model.toggleLogin()}))
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.disabled(model.busy)
            }
        }.padding(22).frame(width:480,height:520)
    }
}

@main @MainActor class App: NSObject, NSApplicationDelegate {
    static func main() {
        _ = NSApplication.shared
        let delegate = App()
        NSApplication.shared.delegate = delegate
        withExtendedLifetime(delegate) { NSApp.run() }
    }
    let model = Model()
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    var window: NSWindow!
    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.image = NSImage(systemSymbolName:"tray.and.arrow.down.fill",accessibilityDescription:"SpamReturn")
        item.button?.target = self
        item.button?.action = #selector(show)
        window = NSWindow(contentViewController:NSHostingController(rootView:Panel(model:model)))
        window.title = "SpamReturn"
        window.styleMask = [.titled,.closable]
        window.isReleasedWhenClosed = false
        window.center()
        if !model.enabled { show() }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake),name:NSWorkspace.didWakeNotification,object:nil)
        Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.model.scan() }
        }
        DistributedNotificationCenter.default().addObserver(self, selector:#selector(arrived(_:)),
            name:.init("local.spamreturn.mac.arrival"), object:nil, suspensionBehavior:.coalesce)
        model.scan()
    }
    @objc func arrived(_ notification: Notification) { model.arrival() }
    @objc func wake() { model.scan(force:true) }
    @objc func show() {
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
    }
}
