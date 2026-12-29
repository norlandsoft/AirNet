import Foundation

public enum ProxyMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case rule = "rule"
    case global = "global"
    case direct = "direct"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .rule: return "规则分流"
        case .global: return "全局代理"
        case .direct: return "全局直连"
        }
    }

    public var symbolName: String {
        switch self {
        case .rule: return "arrow.triangle.branch"
        case .global: return "globe"
        case .direct: return "arrow.right.circle"
        }
    }
}

public enum TunStack: String, Codable, CaseIterable, Identifiable, Sendable {
    case mixed = "mixed"
    case system = "system"
    case gvisor = "gvisor"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .mixed: return "Mixed（推荐）"
        case .system: return "System"
        case .gvisor: return "gVisor"
        }
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var mixedPort: Int
    public var controllerPort: Int
    public var controllerSecret: String
    public var allowLan: Bool
    public var ipv6: Bool
    public var logLevel: String
    public var proxyMode: ProxyMode

    public var systemProxyEnabled: Bool
    public var systemProxyBypassDomains: [String]

    public var tunEnabled: Bool
    public var tunStack: TunStack
    public var tunAutoRoute: Bool
    public var tunStrictRoute: Bool
    public var tunDnsTakeover: Bool
    public var tunDnsHijack: [String]
    public var fakeIPFilter: [String]

    public var defaultProxyTarget: String
    public var autoStartCore: Bool
    public var restoreSystemProxyOnQuit: Bool

    public static let defaultBypassDomains: [String] = [
        "127.0.0.1",
        "localhost",
        "*.local",
        "::1",
        "10.0.0.0/8",
        "172.16.0.0/12",
        "192.168.0.0/16",
        "100.64.0.0/10",
        "fe80::/10",
        "captive.apple.com",
        "*.crashlytics.com"
    ]

    public static let defaultFakeIPFilter: [String] = [
        "*.lan",
        "*.local",
        "localhost.ptlogin2.qq.com",
        "+.stun.*.*",
        "+.stun.*.*.*",
        "time.*.com",
        "time.*.gov",
        "time.*.edu.cn",
        "time.*.apple.com",
        "ntp.*.com",
        "*.ntp.org.cn",
        "*.msftconnecttest.com",
        "*.msftncsi.com",
        "captive.apple.com"
    ]

    public init(
        mixedPort: Int = 7890,
        controllerPort: Int = 19090,
        controllerSecret: String = UUID().uuidString.replacingOccurrences(of: "-", with: ""),
        allowLan: Bool = false,
        ipv6: Bool = false,
        logLevel: String = "info",
        proxyMode: ProxyMode = .rule,
        systemProxyEnabled: Bool = false,
        systemProxyBypassDomains: [String] = AppSettings.defaultBypassDomains,
        tunEnabled: Bool = false,
        tunStack: TunStack = .mixed,
        tunAutoRoute: Bool = true,
        tunStrictRoute: Bool = false,
        tunDnsTakeover: Bool = true,
        tunDnsHijack: [String] = ["any:53", "tcp://any:53"],
        fakeIPFilter: [String] = AppSettings.defaultFakeIPFilter,
        defaultProxyTarget: String = "PROXY",
        autoStartCore: Bool = true,
        restoreSystemProxyOnQuit: Bool = true
    ) {
        self.mixedPort = mixedPort
        self.controllerPort = controllerPort
        self.controllerSecret = controllerSecret
        self.allowLan = allowLan
        self.ipv6 = ipv6
        self.logLevel = logLevel
        self.proxyMode = proxyMode
        self.systemProxyEnabled = systemProxyEnabled
        self.systemProxyBypassDomains = systemProxyBypassDomains
        self.tunEnabled = tunEnabled
        self.tunStack = tunStack
        self.tunAutoRoute = tunAutoRoute
        self.tunStrictRoute = tunStrictRoute
        self.tunDnsTakeover = tunDnsTakeover
        self.tunDnsHijack = tunDnsHijack
        self.fakeIPFilter = fakeIPFilter
        self.defaultProxyTarget = defaultProxyTarget
        self.autoStartCore = autoStartCore
        self.restoreSystemProxyOnQuit = restoreSystemProxyOnQuit
    }
}
