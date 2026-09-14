import Foundation
import Darwin

public protocol NetworkInterfaceProvider: Sendable {
    func getLocalIPv4AddressBytes() -> Data?
    func getLocalIPv4AddressString() -> String
}

public final class DefaultNetworkInterfaceProvider: NetworkInterfaceProvider {
    public init() {}
    
    public func getLocalIPv4AddressBytes() -> Data? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0 else { return nil }
        defer { freeifaddrs(ifaddr) }
        
        var ptr = ifaddr
        while let current = ptr {
            defer { ptr = current.pointee.ifa_next }
            let interface = current.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family
            
            // Check for IPv4
            if addrFamily == UInt8(AF_INET) {
                let flags = Int32(interface.ifa_flags)
                let isUp = (flags & IFF_UP) != 0
                let isRunning = (flags & IFF_RUNNING) != 0
                let isLoopback = (flags & IFF_LOOPBACK) != 0
                
                if isUp && isRunning && !isLoopback {
                    var addr = interface.ifa_addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                    let data = withUnsafeBytes(of: &addr) { Data($0) }
                    if data.count == 4 {
                        return data
                    }
                }
            }
        }
        return nil
    }
    
    public func getLocalIPv4AddressString() -> String {
        guard let bytes = getLocalIPv4AddressBytes(), bytes.count == 4 else {
            return "127.0.0.1"
        }
        return "\(bytes[0]).\(bytes[1]).\(bytes[2]).\(bytes[3])"
    }
}
