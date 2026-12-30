import AppKit
import Foundation
import WebKit

private let serverPort: UInt16 = 8765

struct LocalConfig {
    let defaultIp: String
    let tvs: [[String: String]]
}

private func loadLocalConfig() -> LocalConfig {
    var defaultIp = ""
    var tvs: [[String: String]] = []

    if let url = Bundle.main.url(forResource: "config.local", withExtension: "json"),
       let data = try? Data(contentsOf: url),
       let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        if let ip = obj["defaultIp"] as? String {
            defaultIp = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let rawTVs = obj["tvs"] as? [[String: Any]] {
            for item in rawTVs {
                if let ipRaw = item["ip"] as? String {
                    let ip = ipRaw.trimmingCharacters(in: .whitespacesAndNewlines)
                    if isAllowedLocalIPv4(ip) {
                        let name = (item["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                        tvs.append(["name": (name?.isEmpty == false ? name! : ip), "ip": ip])
                    }
                }
            }
        }
    }
    if defaultIp.isEmpty, let first = tvs.first?["ip"] {
        defaultIp = first
    }
    return LocalConfig(defaultIp: defaultIp, tvs: tvs)
}

// MARK: - Helpers

private func getLANIP() -> String? {
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
    defer { freeifaddrs(ifaddr) }

    var fallback: String?
    var ptr: UnsafeMutablePointer<ifaddrs>? = first
    while let current = ptr {
        let iface = current.pointee
        if let addr = iface.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
            let name = String(cString: iface.ifa_name)
            if name != "lo0" {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: host)
                    if name == "en0" { return ip }
                    if fallback == nil && !ip.hasPrefix("169.254.") { fallback = ip }
                }
            }
        }
        ptr = iface.ifa_next
    }
    return fallback
}

private func isAllowedLocalIPv4(_ ip: String) -> Bool {
    let parts = ip.split(separator: ".")
    guard parts.count == 4 else { return false }
    let nums = parts.compactMap { Int($0) }
    guard nums.count == 4, nums.allSatisfy({ $0 >= 0 && $0 <= 255 }) else { return false }
    if nums[0] == 10 { return true }
    if nums[0] == 127 { return true }
    if nums[0] == 192 && nums[1] == 168 { return true }
    if nums[0] == 172 && (16...31).contains(nums[1]) { return true }
    if nums[0] == 169 && nums[1] == 254 { return true }
    return false
}

private func parseQueryParams(_ query: String?) -> [String: String] {
    guard let query = query, !query.isEmpty else { return [:] }
    var out: [String: String] = [:]
    for pair in query.split(separator: "&") {
        let kv = pair.split(separator: "=", maxSplits: 1)
        let k = String(kv[0]).removingPercentEncoding ?? String(kv[0])
        let v = kv.count > 1 ? (String(kv[1]).removingPercentEncoding ?? String(kv[1])) : ""
        out[k] = v
    }
    return out
}

private func xmlValue(in xml: String, tag: String) -> String {
    guard let openRange = xml.range(of: "<\(tag)>"),
          let closeRange = xml.range(of: "</\(tag)>", range: openRange.upperBound..<xml.endIndex) else {
        return ""
    }
    return String(xml[openRange.upperBound..<closeRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
}

// MARK: - SSDP Discovery & Roku Queries

private func discoverRokus(config: LocalConfig) -> [[String: String]] {
    var ips = Set<String>()
    if isAllowedLocalIPv4(config.defaultIp) {
        ips.insert(config.defaultIp)
    }
    for tv in config.tvs {
        if let ip = tv["ip"], isAllowedLocalIPv4(ip) {
            ips.insert(ip)
        }
    }

    let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
    if sock >= 0 {
        defer { close(sock) }
        var reuse: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        var tv = timeval(tv_sec: 0, tv_usec: 350_000)
        setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        let msg = "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nST: roku:ecp\r\nMX: 1\r\n\r\n"
        var dest = sockaddr_in()
        dest.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        dest.sin_family = sa_family_t(AF_INET)
        dest.sin_port = in_port_t(1900).bigEndian
        inet_pton(AF_INET, "239.255.255.250", &dest.sin_addr)

        msg.withCString { cstr in
            withUnsafePointer(to: &dest) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    _ = sendto(sock, cstr, strlen(cstr), 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }

        let deadline = Date().addingTimeInterval(1.6)
        var buf = [UInt8](repeating: 0, count: 4096)
        while Date() < deadline {
            var sender = sockaddr_in()
            var senderLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let n = withUnsafeMutablePointer(to: &sender) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    recvfrom(sock, &buf, buf.count, 0, sa, &senderLen)
                }
            }
            if n <= 0 { continue }
            let text = String(bytes: buf.prefix(n), encoding: .utf8) ?? ""
            if let range = text.range(of: "LOCATION:\\s*http://([^:/\\s]+)", options: [.regularExpression, .caseInsensitive]) {
                let match = String(text[range])
                if let urlStart = match.range(of: "http://", options: .caseInsensitive) {
                    let hostPart = match[urlStart.upperBound...].split(separator: ":").first.map(String.init) ?? ""
                    let ip = hostPart.split(separator: "/").first.map(String.init) ?? ""
                    if isAllowedLocalIPv4(ip) { ips.insert(ip) }
                }
            } else {
                var host = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                inet_ntop(AF_INET, &sender.sin_addr, &host, socklen_t(INET_ADDRSTRLEN))
                let ip = String(cString: host)
                if isAllowedLocalIPv4(ip) { ips.insert(ip) }
            }
        }
    }

    let group = DispatchGroup()
    let lock = NSLock()
    var devices: [[String: String]] = []

    let cfg = URLSessionConfiguration.ephemeral
    cfg.timeoutIntervalForRequest = 1.5
    cfg.timeoutIntervalForResource = 2.0
    let session = URLSession(configuration: cfg)

    for ip in ips {
        guard let url = URL(string: "http://\(ip):8060/query/device-info") else { continue }
        group.enter()
        session.dataTask(with: url) { data, resp, _ in
            defer { group.leave() }
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let data = data, let xml = String(data: data, encoding: .utf8) else { return }
            let name = [
                xmlValue(in: xml, tag: "user-device-name"),
                xmlValue(in: xml, tag: "friendly-device-name"),
                xmlValue(in: xml, tag: "model-name"),
                "Roku TV"
            ].first(where: { !$0.isEmpty }) ?? "Roku TV"
            let osVer = [xmlValue(in: xml, tag: "software-version"), xmlValue(in: xml, tag: "software-build")]
                .filter { !$0.isEmpty }
                .joined(separator: ".")
            let info: [String: String] = [
                "ip": ip,
                "name": name,
                "model": xmlValue(in: xml, tag: "model-name"),
                "vendor": xmlValue(in: xml, tag: "vendor-name"),
                "os": osVer,
                "power": xmlValue(in: xml, tag: "power-mode"),
                "serial": xmlValue(in: xml, tag: "serial-number"),
            ]
            lock.lock()
            devices.append(info)
            lock.unlock()
        }.resume()
    }
    group.wait()
    session.invalidateAndCancel()
    return devices.sorted { ($0["name"]?.lowercased() ?? "", $0["ip"] ?? "") < ($1["name"]?.lowercased() ?? "", $1["ip"] ?? "") }
}

// MARK: - Embedded Local HTTP Server

final class LocalRokuServer {
    private var listenFD: Int32 = -1
    private let htmlData: Data
    private let localConfig: LocalConfig
    private let queue = DispatchQueue(label: "roku.http.server", attributes: .concurrent)
    private let session: URLSession

    init(htmlData: Data, localConfig: LocalConfig) {
        self.htmlData = htmlData
        self.localConfig = localConfig
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 3.0
        cfg.timeoutIntervalForResource = 4.0
        cfg.waitsForConnectivity = false
        self.session = URLSession(configuration: cfg)
    }

    func start() -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }

        var reuse: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = serverPort.bigEndian
        addr.sin_addr.s_addr = INADDR_ANY

        let bound = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                bind(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 else {
            close(fd)
            return false
        }

        guard listen(fd, 64) == 0 else {
            close(fd)
            return false
        }

        listenFD = fd
        queue.async { [weak self] in
            self?.acceptLoop()
        }
        return true
    }

    func stop() {
        let fd = listenFD
        listenFD = -1
        if fd >= 0 {
            Darwin.shutdown(fd, SHUT_RDWR)
            close(fd)
        }
        session.invalidateAndCancel()
    }

    private func acceptLoop() {
        while listenFD >= 0 {
            var clientAddr = sockaddr_in()
            var clientLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    accept(listenFD, sa, &clientLen)
                }
            }
            if clientFD < 0 { continue }
            queue.async { [weak self] in
                self?.handleClient(clientFD)
            }
        }
    }

    private func handleClient(_ fd: Int32) {
        defer { close(fd) }
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var buffer = [UInt8](repeating: 0, count: 16384)
        let bytesRead = recv(fd, &buffer, buffer.count, 0)
        guard bytesRead > 0 else { return }

        let requestStr = String(bytes: buffer.prefix(bytesRead), encoding: .utf8) ?? ""
        guard let firstLine = requestStr.split(separator: "\r\n", maxSplits: 1).first else { return }
        let parts = firstLine.split(separator: " ")
        guard parts.count >= 2 else { return }

        let method = String(parts[0])
        let rawTarget = String(parts[1])
        let comps = URLComponents(string: "http://localhost\(rawTarget)")
        let path = comps?.path ?? rawTarget
        let qs = parseQueryParams(comps?.percentEncodedQuery)

        if method == "GET" && (path == "/" || path == "/index.html") {
            send(fd, status: 200, reason: "OK", contentType: "text/html; charset=utf-8", body: currentHTML())
        } else if method == "GET", let asset = staticAsset(path) {
            send(fd, status: 200, reason: "OK", contentType: asset.type, body: asset.data)
        } else if method == "GET" && path == "/health" {
            sendJSON(fd, status: 200, object: ["ok": true])
        } else if method == "GET" && path == "/config" {
            var payload: [String: Any] = [
                "defaultIp": localConfig.defaultIp,
                "tvs": localConfig.tvs,
                "port": Int(serverPort),
                "native": true,
            ]
            if let lanIP = getLANIP() {
                payload["lanUrl"] = "http://\(lanIP):\(serverPort)"
            }
            sendJSON(fd, status: 200, object: payload)
        } else if method == "GET" && path == "/discover" {
            let devices = discoverRokus(config: localConfig)
            sendJSON(fd, status: 200, object: ["devices": devices])
        } else if path.hasPrefix("/roku/") && (method == "GET" || method == "POST") {
            let extra = qs.filter { $0.key != "ip" }
                .map { k, v in
                    let ek = k.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? k
                    let ev = v.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? v
                    return "\(ek)=\(ev)"
                }
                .joined(separator: "&")
            proxyRoku(
                fd,
                method: method,
                path: path,
                extraQuery: extra,
                ip: (qs["ip"] ?? localConfig.defaultIp).trimmingCharacters(in: .whitespaces)
            )
        } else {
            send(fd, status: 404, reason: "Not Found", contentType: "text/plain; charset=utf-8", body: Data("Not found".utf8))
        }
    }

    private func proxyRoku(_ fd: Int32, method: String, path: String, extraQuery: String, ip: String) {
        guard isAllowedLocalIPv4(ip) else {
            sendJSON(fd, status: 400, object: ["error": "Invalid TV IP address"])
            return
        }
        var rokuPath = String(path.dropFirst("/roku".count))
        if !extraQuery.isEmpty {
            rokuPath += "?\(extraQuery)"
        }
        guard let url = URL(string: "http://\(ip):8060\(rokuPath)") else {
            sendJSON(fd, status: 400, object: ["error": "Invalid Roku request path"])
            return
        }

        var req = URLRequest(url: url)
        req.httpMethod = method
        let sem = DispatchSemaphore(value: 0)
        var respStatus = 502
        var respReason = "Bad Gateway"
        var respType = "text/plain; charset=utf-8"
        var respData = Data()

        session.dataTask(with: req) { data, response, error in
            defer { sem.signal() }
            if let http = response as? HTTPURLResponse {
                respStatus = http.statusCode
                respReason = HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
                respType = http.value(forHTTPHeaderField: "Content-Type") ?? "application/octet-stream"
                respData = data ?? Data()
            } else {
                let msg = error?.localizedDescription ?? "Connection failed"
                respStatus = 502
                respReason = "Bad Gateway"
                respType = "text/plain; charset=utf-8"
                respData = Data(msg.utf8)
            }
        }.resume()

        _ = sem.wait(timeout: .now() + 4.5)
        send(fd, status: respStatus, reason: respReason, contentType: respType, body: respData)
    }

    private func repoRoot() -> URL? {
        let parent = Bundle.main.bundleURL.deletingLastPathComponent()
        let marker = parent.appendingPathComponent("build.sh")
        let html = parent.appendingPathComponent("index.html")
        guard FileManager.default.fileExists(atPath: marker.path),
              FileManager.default.fileExists(atPath: html.path) else { return nil }
        return parent
    }

    private func currentHTML() -> Data {
        if let root = repoRoot(), let data = try? Data(contentsOf: root.appendingPathComponent("index.html")) {
            return data
        }
        return htmlData
    }

    private func staticAsset(_ path: String) -> (data: Data, type: String)? {
        let rel = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard !rel.isEmpty, !rel.split(separator: "/").contains("..") else { return nil }
        let allowed = rel == "manifest.webmanifest" || rel.hasPrefix("assets/")
        guard allowed else { return nil }
        let root = repoRoot() ?? Bundle.main.resourceURL
        guard let root else { return nil }
        let url = root.appendingPathComponent(rel)
        let resolved = url.standardizedFileURL
        guard resolved.path.hasPrefix(root.standardizedFileURL.path) else { return nil }
        guard let data = try? Data(contentsOf: resolved) else { return nil }
        let ext = resolved.pathExtension.lowercased()
        let types = [
            "css": "text/css; charset=utf-8",
            "js": "text/javascript; charset=utf-8",
            "svg": "image/svg+xml",
            "png": "image/png",
            "woff2": "font/woff2",
            "webmanifest": "application/manifest+json",
            "json": "application/json; charset=utf-8",
            "ico": "image/x-icon",
        ]
        return (data, types[ext] ?? "application/octet-stream")
    }

    private func sendJSON(_ fd: Int32, status: Int, object: Any) {
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8)
        send(fd, status: status, reason: status == 200 ? "OK" : "Error", contentType: "application/json; charset=utf-8", body: data)
    }

    private func send(_ fd: Int32, status: Int, reason: String, contentType: String, body: Data) {
        let header = "HTTP/1.1 \(status) \(reason)\r\nContent-Type: \(contentType)\r\nCache-Control: no-store\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        var packet = Data(header.utf8)
        packet.append(body)
        packet.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var sent = 0
            while sent < packet.count {
                let n = Darwin.send(fd, base.advanced(by: sent), packet.count - sent, 0)
                if n <= 0 { break }
                sent += n
            }
        }
    }
}

// MARK: - App Delegate

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var webView: WKWebView!
    private var server: LocalRokuServer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenus()

        let htmlURL = Bundle.main.url(forResource: "index", withExtension: "html")
        let htmlData = htmlURL.flatMap { try? Data(contentsOf: $0) } ?? Data("<h1>Missing index.html</h1>".utf8)
        let configData = loadLocalConfig()

        let srv = LocalRokuServer(htmlData: htmlData, localConfig: configData)
        if srv.start() {
            self.server = srv
        }

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")

        let rect = NSRect(x: 0, y: 0, width: 1180, height: 820)
        window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Roku Remote"
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(srgbRed: 0.059, green: 0.059, blue: 0.063, alpha: 1.0)
        window.minSize = NSSize(width: 420, height: 600)
        window.contentView = webView
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("RokuRemoteMainWindow")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        if let url = URL(string: "http://127.0.0.1:\(serverPort)/") {
            webView.load(URLRequest(url: url))
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func windowWillClose(_ notification: Notification) {
        server?.stop()
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        server?.stop()
        exit(0)
    }

    private func setupMenus() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Reload", action: #selector(reloadPage), keyEquivalent: "r")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit Roku Remote", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
    }

    @objc private func reloadPage() {
        webView?.reload()
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
