import SwiftUI
import Foundation
import CryptoKit
import Network
import Darwin

// Experimental, one VM per host launch. No guest disk, network, shared folders,
// JIT entitlement, or simulated output. All displayed guest bytes arrive on UART.
@MainActor
final class Phase6VM: ObservableObject {
    static let shared = Phase6VM()
    @Published private(set) var status = "Not started"
    @Published private(set) var console = ""
    @Published private(set) var active = false
    @Published private(set) var spent = false
    @Published private(set) var downloading = false
    @Published private(set) var ready = false
    @Published private(set) var stopping = false
    @Published private(set) var assetsPresent = false
    private var serial: NWConnection?
    private var monitor: NWConnection?
    private var qmpBuffer = Data()
    private var serialReady = false
    private var capabilities = false
    private var resumed = false
    private var directory: URL?
    private let queue = DispatchQueue(label: "os.thompsons.vm.sockets")
    private let assetBase = "https://dl-cdn.alpinelinux.org/alpine/v3.23/releases/aarch64/netboot-3.23.1/"
    // Pinned to the exact files independently retrieved from the official
    // Alpine 3.23.1 release directory. The ARM64 kernel is an EFI zboot
    // executable (MZ/zimg with a gzip payload), supported by QEMU 9.1.2.
    private let assetSpecs: [String: (size: Int, sha256: String)] = [
        "vmlinuz-virt": (10_236_416, "7bb44b5d23d22f371564a7cf97726748a38290f5dae18cc8f97045b09405081e"),
        "initramfs-virt": (9_098_082, "90b26c3043b9b6d9721ea4b08a10c5c127daea8a3309805d7dc0d666a965c923")
    ]

    private var engine: URL {
        Bundle.main.bundleURL.appendingPathComponent("Frameworks/qemu-aarch64-softmmu.framework/qemu-aarch64-softmmu")
    }
    private var firmware: URL { Bundle.main.bundleURL.appendingPathComponent("qemu") }
    var enginePresent: Bool {
        FileManager.default.fileExists(atPath: engine.path)
    }
    private var assets: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Phase6Alpine-3.23.1", isDirectory: true)
    }
    private var kernel: URL { assets.appendingPathComponent("vmlinuz-virt") }
    private var initrd: URL { assets.appendingPathComponent("initramfs-virt") }
    private init() {
        assetsPresent = cachedAssetsValid()
    }

    private func downloadError(_ description: String) -> NSError {
        NSError(domain: "ThompsonsOS.Phase6.Alpine", code: 1,
                userInfo: [NSLocalizedDescriptionKey: description])
    }

    private func validateAsset(_ name: String, at url: URL) throws {
        guard let spec = assetSpecs[name] else {
            throw downloadError("Unknown Alpine asset: \(name).")
        }
        let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size == spec.size else {
            throw downloadError("\(name): received \(size) bytes; expected \(spec.size).")
        }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == spec.sha256 else {
            throw downloadError("\(name): SHA-256 does not match the official Alpine 3.23.1 file.")
        }
    }

    private func cachedAssetsValid() -> Bool {
        do {
            try validateAsset("vmlinuz-virt", at: kernel)
            try validateAsset("initramfs-virt", at: initrd)
            return true
        } catch {
            return false
        }
    }

    func download() {
        guard !active, !downloading else { return }
        downloading = true
        status = "Downloading official Alpine ARM64 boot files…"
        Task {
            defer { downloading = false }
            do {
                let fm = FileManager.default
                try fm.createDirectory(at: assets, withIntermediateDirectories: true)
                for name in ["vmlinuz-virt", "initramfs-virt"] {
                    let destination = assets.appendingPathComponent(name)
                    let url = URL(string: assetBase + name)!
                    let (temporary, response) = try await URLSession.shared.download(from: url)
                    guard let http = response as? HTTPURLResponse else {
                        throw downloadError("\(name): no HTTP response.")
                    }
                    guard http.statusCode == 200 else {
                        throw downloadError("\(name): HTTP \(http.statusCode).")
                    }
                    try validateAsset(name, at: temporary)
                    let staging = assets.appendingPathComponent(name + ".partial")
                    if fm.fileExists(atPath: staging.path) { try fm.removeItem(at: staging) }
                    try fm.moveItem(at: temporary, to: staging)
                    if fm.fileExists(atPath: destination.path) {
                        _ = try fm.replaceItemAt(destination, withItemAt: staging)
                    } else { try fm.moveItem(at: staging, to: destination) }
                }
                assetsPresent = true
                status = "Alpine boot files ready (RAM-only)"
            } catch {
                assetsPresent = cachedAssetsValid()
                status = "Download failed: \(error.localizedDescription)"
            }
        }
    }

    func start() {
        guard enginePresent, assetsPresent, !active, !spent, !downloading else { return }
        let fm = FileManager.default
        // UNIX socket paths on Darwin are limited to 103 bytes.
        let root = fm.temporaryDirectory.appendingPathComponent("p6-" + String(UUID().uuidString.prefix(5)), isDirectory: true)
        let uart = root.appendingPathComponent("s").path
        let qmp = root.appendingPathComponent("q").path
        guard uart.utf8.count < 104, qmp.utf8.count < 104,
              !uart.contains(","), !qmp.contains(",") else {
            status = "Host temporary path is incompatible with UNIX sockets."
            return
        }
        do { try fm.createDirectory(at: root, withIntermediateDirectories: true) }
        catch { status = error.localizedDescription; return }
        directory = root
        console = ""
        active = true
        spent = true
        stopping = false
        ready = false
        serialReady = false
        capabilities = false
        resumed = false
        qmpBuffer = Data()
        status = "Loading the embedded UTM SE interpreter…"

        let arguments = ["qemu-system-aarch64", "-L", firmware.path,
            "-machine", "virt,gic-version=2", "-cpu", "cortex-a57",
            "-accel", "tcg,thread=single,tb-size=32", "-smp", "1", "-m", "384",
            "-nodefaults", "-display", "none", "-monitor", "none", "-nic", "none",
            "-no-reboot", "-S",
            "-kernel", kernel.path, "-initrd", initrd.path,
            "-append", "console=ttyAMA0 rdinit=/bin/sh panic=0",
            "-chardev", "socket,id=guest,path=\(uart),server=on,wait=off",
            "-serial", "chardev:guest",
            "-qmp", "unix:\(qmp),server=on,wait=off"]
        let path = engine.path
        P6QemuRunner.start(path, arguments: arguments) { result in
            Task { @MainActor in self.finished(result) }
        }
        Task {
            // The guest starts paused; wait for both serial and QMP before cont.
            for _ in 0..<300 {
                if !active { return }
                if fm.fileExists(atPath: uart) && fm.fileExists(atPath: qmp) {
                    connect(uart, control: false)
                    connect(qmp, control: true)
                    return
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            if active { status = "QEMU did not expose its sockets within 30 seconds. Close and reopen Thompsons OS if stuck." }
        }
    }

    private func connect(_ path: String, control: Bool) {
        let session = NWConnection(to: .unix(path: path), using: .tcp)
        if control { monitor = session } else { serial = session }
        session.stateUpdateHandler = { [weak self, weak session] state in
            DispatchQueue.main.async {
                guard let self, let session, self.active,
                      (control ? self.monitor === session : self.serial === session) else { return }
                switch state {
                case .ready:
                    if !control { self.serialReady = true; self.resumeIfReady() }
                    self.receive(session, control: control)
                case .failed(let error):
                    self.status = "VM socket failed: \(error.localizedDescription)"
                default: break
                }
            }
        }
        session.start(queue: queue)
    }
    private func receive(_ connection: NWConnection, control: Bool) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self, weak connection] bytes, _, complete, error in
            DispatchQueue.main.async {
                guard let self, let connection, self.active,
                      (control ? self.monitor === connection : self.serial === connection) else { return }
                if let bytes, !bytes.isEmpty {
                    if control { self.readQMP(bytes) }
                    else {
                        self.console += String(decoding: bytes, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
                        if self.console.count > 80_000 { self.console = String(self.console.suffix(60_000)) }
                    }
                }
                if !complete && error == nil { self.receive(connection, control: control) }
            }
        }
    }
    private func readQMP(_ data: Data) {
        qmpBuffer.append(data)
        while let newline = qmpBuffer.firstIndex(of: 10) {
            let line = qmpBuffer.prefix(upTo: newline)
            qmpBuffer.removeSubrange(...newline)
            guard let message = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any] else { continue }
            if message["QMP"] != nil { qmp("qmp_capabilities", id: "caps") }
            if message["id"] as? String == "caps", message["return"] != nil {
                capabilities = true
                if stopping { qmp("quit", id: "quit") } else { resumeIfReady() }
            }
            if message["id"] as? String == "boot", message["return"] != nil {
                ready = true
                if !stopping { status = "Guest executing — wait for the Linux shell" }
            }
            if let error = message["error"] { status = "QMP error: \(error)" }
        }
        if qmpBuffer.count > 64 * 1024 { qmpBuffer.removeAll() }
    }
    private func resumeIfReady() {
        guard capabilities, serialReady, !resumed, !stopping else { return }
        resumed = true
        qmp("cont", id: "boot")
    }
    private func qmp(_ command: String, id: String) {
        guard let data = try? JSONSerialization.data(withJSONObject: ["execute": command, "id": id]) else { return }
        monitor?.send(content: data + Data([10]), completion: .contentProcessed { _ in })
    }
    func send(_ input: String) {
        guard active, ready, !stopping else { return }
        serial?.send(content: Data(input.utf8), completion: .contentProcessed { _ in })
    }
    func stop() {
        guard active, !stopping else { return }
        stopping = true
        ready = false
        status = "Stop requested — waiting for QEMU to exit"
        if capabilities { qmp("quit", id: "quit") }
    }
    private func finished(_ result: String) {
        serial?.cancel()
        monitor?.cancel()
        serial = nil
        monitor = nil
        active = false
        ready = false
        stopping = false
        status = result
        if let directory { try? FileManager.default.removeItem(at: directory) }
        directory = nil
    }
}

struct Phase6Panel: View {
    @ObservedObject private var vm = Phase6VM.shared
    @State private var command = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Alpine Linux · ARM64").font(.headline)
                Text("Experimental · UTM SE 4.6.5 · no JIT · 384 MB RAM").font(.caption).foregroundStyle(.secondary)
                Text(vm.enginePresent ? vm.status : "Interpreter framework is not packaged in this build.").font(.caption)
                if !vm.assetsPresent {
                    Text("Download the official Alpine kernel and initramfs (about 20 MB). This boots a temporary recovery shell, not a full installed desktop.").font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Button(vm.downloading ? "Downloading…" : vm.assetsPresent ? "Refresh Alpine" : "Get Alpine") { vm.download() }
                        .disabled(vm.downloading || vm.active)
                    Spacer()
                    Button("Start Linux") { vm.start() }
                        .disabled(!vm.enginePresent || !vm.assetsPresent || vm.active || vm.spent || vm.downloading)
                    Button("Stop", role: .destructive) { vm.stop() }.disabled(!vm.active || vm.stopping)
                }.buttonStyle(.bordered)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    Text(vm.console.isEmpty ? "Guest UART output will appear here." : vm.console)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(vm.console.isEmpty ? Color.secondary : Color.green)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(8).background(Color.black, in: RoundedRectangle(cornerRadius: 8))
                .onChange(of: vm.console) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
            }
            HStack {
                TextField("Linux command", text: $command)
                    .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .onSubmit { submit() }
                Button("Send") { submit() }.disabled(!vm.ready)
                Button("Ctrl-C") { vm.send("\u{03}") }.disabled(!vm.ready)
            }
            Text("RAM-only guest. No shared files or networking. Stop before leaving FlekDeck; restart the host app for a new VM. Windows and Android are not enabled.").font(.caption2).foregroundStyle(.secondary)
            Link("Upstream source and licence information", destination: URL(string: "https://github.com/Benjaminthompson-cpu/Thompsons-OS/tree/experimental/phase6-emulation/Phase6")!).font(.caption2)
        }.padding(12)
    }
    private func submit() {
        guard vm.ready else { return }
        vm.send(command + "\r")
        command = ""
    }
}
