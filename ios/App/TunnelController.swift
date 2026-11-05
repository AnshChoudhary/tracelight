import Foundation
import NetworkExtension
import TracelightCore

/// Installs and starts or stops the on-device filter (a local packet tunnel). iOS asks the user to allow the VPN configuration the first time.
@MainActor
final class TunnelController: ObservableObject {
    @Published var status: NEVPNStatus = .invalid
    @Published var errorMessage: String?
    private var manager: NETunnelProviderManager?
    private var observer: NSObjectProtocol?

    var isOn: Bool { return status == .connected || status == .connecting || status == .reasserting }

    func load() async {
        do {
            let all = try await NETunnelProviderManager.loadAllFromPreferences()
            let m = all.first ?? NETunnelProviderManager()
            manager = m
            status = m.connection.status
            observer = NotificationCenter.default.addObserver(forName: .NEVPNStatusDidChange, object: m.connection, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.status = self?.manager?.connection.status ?? .invalid }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setEnabled(_ on: Bool) async {
        errorMessage = nil
        guard let m = manager else { return }
        do {
            if on {
                let proto = NETunnelProviderProtocol()
                proto.providerBundleIdentifier = TracelightShared.tunnelBundleID
                proto.serverAddress = "On this device"
                m.protocolConfiguration = proto
                m.localizedDescription = "Tracelight"
                m.isEnabled = true
                // Start again by itself after a network change (the extension stops itself so it can re-read the network's DNS).
                m.onDemandRules = [NEOnDemandRuleConnect()]
                m.isOnDemandEnabled = true
                try await m.saveToPreferences()
                try await m.loadFromPreferences()
                try m.connection.startVPNTunnel()
            } else {
                m.isOnDemandEnabled = false              // otherwise iOS would start it again
                try await m.saveToPreferences()
                m.connection.stopVPNTunnel()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension TunnelController {
    /// Apply a new resolver choice: save it, and restart the tunnel if it is running so the extension re-reads it.
    func changeResolver(_ choice: ResolverChoice) async {
        TracelightShared.resolverChoice = choice
        guard isOn else { return }
        await setEnabled(false)
        try? await Task.sleep(nanoseconds: 800_000_000)
        await setEnabled(true)
    }
}
