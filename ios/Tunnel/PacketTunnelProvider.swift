import Foundation
import Network
import NetworkExtension
import TracelightCore

/// On-device DNS filter. Only the tunnel's fake DNS address is routed here, so the extension sees DNS and nothing else.
/// For each lookup it either answers locally (ad/tracker) or forwards to the upstream resolver the user chose (default: the
/// network's own DNS), and logs the hostname to the App Group container for the app to read. Nothing leaves the device
/// except the forwarded lookup itself.
///
/// NOT VERIFIED ON A DEVICE: reading the network's resolvers, restarting on a network change, and DoH forwarding.
/// See docs/IOS.md ("First device test").
final class PacketTunnelProvider: NEPacketTunnelProvider {
    private var filter: DNSFilter?
    private var store: QueryLogStore?
    private var flushTimer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "app.tracelight.tunnel")
    private var upstreams: [Upstream] = []
    private var choice: ResolverChoice = .network
    private var pathMonitor: NWPathMonitor?
    private var lastInterfaces: String?
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 3
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        guard let blocklistURL = Bundle(for: PacketTunnelProvider.self).url(forResource: "blocklist", withExtension: "json"),
              let data = try? Data(contentsOf: blocklistURL),
              let domains = try? JSONDecoder().decode([String].self, from: data),
              let logURL = TracelightShared.logURL() else {
            completionHandler(NSError(domain: "Tracelight", code: 1, userInfo: [NSLocalizedDescriptionKey: "missing blocklist or App Group"]))
            return
        }
        filter = DNSFilter(dnsAddress: TracelightShared.tunnelDNSAddress, blocklist: Blocklist(domains: domains))
        store = QueryLogStore(url: logURL)

        // Choose the upstream BEFORE our DNS settings are applied (afterwards the system reports our own fake resolver).
        choice = TracelightShared.resolverChoice
        let network = choice == .network ? SystemDNS.servers() : []
        upstreams = Resolvers.upstreams(for: choice, networkServers: network)
        if upstreams.isEmpty {
            // Never fall back silently to a third-party resolver: the user picked "your network's DNS".
            completionHandler(NSError(domain: "Tracelight", code: 2, userInfo: [NSLocalizedDescriptionKey:
                "Couldn’t find your network’s DNS. Choose a resolver in Tracelight > Settings, or try again on another network."]))
            return
        }

        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: TracelightShared.tunnelDNSString)
        let ipv4 = NEIPv4Settings(addresses: [TracelightShared.tunnelLocalAddress], subnetMasks: ["255.255.255.0"])
        ipv4.includedRoutes = [NEIPv4Route(destinationAddress: TracelightShared.tunnelDNSString, subnetMask: "255.255.255.255")]
        settings.ipv4Settings = ipv4
        let dns = NEDNSSettings(servers: [TracelightShared.tunnelDNSString])
        dns.matchDomains = [""]
        settings.dnsSettings = dns

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self = self else { return }
            if let error = error { completionHandler(error); return }
            self.startFlushTimer()
            self.readPackets()
            self.watchNetwork()
            completionHandler(nil)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        pathMonitor?.cancel()
        flushTimer?.cancel()
        store?.flush()
        completionHandler()
    }

    private func startFlushTimer() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 3, repeating: 3)
        timer.setEventHandler { [weak self] in self?.store?.flush() }
        timer.resume()
        flushTimer = timer
    }

    private func readPackets() {
        packetFlow.readPackets { [weak self] packets, _ in
            guard let self = self else { return }
            for p in packets { self.handle([UInt8](p)) }
            self.readPackets()
        }
    }

    private func handle(_ bytes: [UInt8]) {
        guard let filter = filter else { return }
        switch filter.handle(packet: bytes) {
        case .block(let reply, let entry):
            store?.append(entry)
            write(reply)
        case .forward(let request, let entry):
            if let entry = entry { store?.append(entry) }
            forward(request)
        case .pass:
            break
        }
    }

    private func write(_ packet: [UInt8]) {
        queue.async { [weak self] in
            self?.packetFlow.writePackets([Data(packet)], withProtocols: [NSNumber(value: AF_INET)])
        }
    }

    // MARK: network changes
    /// The network's resolvers change when the phone moves between Wi-Fi and mobile data, and cannot be re-read while our own
    /// DNS settings are active. So with "your network's DNS", stop the tunnel when the network changes; the app's on-demand
    /// rule starts it again and it re-reads the resolvers.
    private func watchNetwork() {
        guard choice == .network else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self = self else { return }
            let now = path.status == .satisfied ? path.availableInterfaces.map { $0.name }.sorted().joined(separator: ",") : "none"
            defer { self.lastInterfaces = now }
            guard let before = self.lastInterfaces, before != now, now != "none" else { return }
            self.store?.flush()
            self.cancelTunnelWithError(nil)
        }
        monitor.start(queue: queue)
        pathMonitor = monitor
    }

    // MARK: forwarding
    /// Try each upstream in turn (3 second timeout each). If all fail the lookup is dropped and the app retries, as it would
    /// on any lossy network.
    private func forward(_ request: UDPPacket, attempt: Int = 0) {
        guard attempt < upstreams.count else { return }
        let next: (Bool) -> Void = { [weak self] ok in
            if !ok { self?.forward(request, attempt: attempt + 1) }
        }
        switch upstreams[attempt] {
        case .udp(let host): forwardUDP(host, request, done: next)
        case .doh(let url): forwardDoH(url, request, done: next)
        }
    }

    private func forwardUDP(_ host: String, _ request: UDPPacket, done: @escaping (Bool) -> Void) {
        let connection = NWConnection(host: NWEndpoint.Host(host), port: 53, using: .udp)
        var finished = false
        let finish: (Bool) -> Void = { ok in
            if finished { return }
            finished = true
            connection.cancel()
            done(ok)
        }
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                connection.send(content: Data(request.payload), completion: .contentProcessed { error in
                    if error != nil { finish(false); return }
                    connection.receiveMessage { data, _, _, _ in
                        if let data = data, !data.isEmpty {
                            self?.write(IPPacket.reply(to: request, payload: [UInt8](data)))
                            finish(true)
                        } else { finish(false) }
                    }
                })
            case .failed: finish(false)
            default: break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 3) { finish(false) }
    }

    private func forwardDoH(_ url: String, _ request: UDPPacket, done: @escaping (Bool) -> Void) {
        guard let u = URL(string: url) else { done(false); return }
        var req = URLRequest(url: u, timeoutInterval: 3)
        req.httpMethod = "POST"
        req.setValue("application/dns-message", forHTTPHeaderField: "Content-Type")
        req.setValue("application/dns-message", forHTTPHeaderField: "Accept")
        req.httpBody = Data(request.payload)
        session.dataTask(with: req) { [weak self] data, response, _ in
            if let http = response as? HTTPURLResponse, http.statusCode == 200, let data = data, data.count >= 12 {
                self?.write(IPPacket.reply(to: request, payload: [UInt8](data)))
                done(true)
            } else { done(false) }
        }.resume()
    }
}
