import Foundation
import Network
import NetworkExtension
import TracelightCore

/// On-device DNS filter. Only the tunnel's fake DNS address is routed here, so the extension sees DNS and nothing else.
/// For each lookup it either answers locally (ad/tracker) or forwards to the upstream resolver, and logs the hostname to
/// the App Group container for the app to read. Nothing leaves the device except the forwarded lookup itself.
final class PacketTunnelProvider: NEPacketTunnelProvider {
    private var filter: DNSFilter?
    private var store: QueryLogStore?
    private var flushTimer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "app.tracelight.tunnel")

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
            completionHandler(nil)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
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

    /// One short-lived UDP exchange with the upstream resolver per lookup, with a 5 second timeout.
    private func forward(_ request: UDPPacket) {
        let connection = NWConnection(host: NWEndpoint.Host(TracelightShared.defaultUpstream), port: 53, using: .udp)
        connection.stateUpdateHandler = { [weak self] state in
            guard case .ready = state else { return }
            connection.send(content: Data(request.payload), completion: .contentProcessed { error in
                if error != nil { connection.cancel(); return }
                connection.receiveMessage { data, _, _, _ in
                    if let data = data { self?.write(IPPacket.reply(to: request, payload: [UInt8](data))) }
                    connection.cancel()
                }
            })
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 5) { connection.cancel() }
    }
}
