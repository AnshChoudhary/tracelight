import Foundation

/// The DNS servers the system is using right now (the current network's resolvers).
/// Must be read BEFORE the tunnel's own DNS settings are applied: afterwards the system reports our fake address instead.
enum SystemDNS {
    static func servers() -> [String] {
        // res_state is a pointer type in the C API, so the state lives on the heap.
        let state = UnsafeMutablePointer<__res_9_state>.allocate(capacity: 1)
        state.initialize(to: __res_9_state())
        defer { state.deinitialize(count: 1); state.deallocate() }
        guard res_9_ninit(state) == 0 else { return [] }
        defer { res_9_nclose(state) }

        var found = [res_9_sockaddr_union](repeating: res_9_sockaddr_union(), count: 3)
        let count = Int(res_9_getservers(state, &found, 3))
        var out: [String] = []
        for i in 0..<max(0, min(count, found.count)) {
            let u = found[i]
            guard u.sin.sin_family == sa_family_t(AF_INET) else { continue }   // IPv6 resolvers are not supported yet
            var addr = u.sin.sin_addr
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            if inet_ntop(AF_INET, &addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil {
                out.append(String(cString: buffer))
            }
        }
        return out
    }
}
