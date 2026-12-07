import Foundation

public enum DevFramework: String, Sendable, Codable, CaseIterable {
    case next, vite, nuxt, astro, remix, storybook, expo, angular, webpack
    case node, bun, deno

    public var displayName: String {
        switch self {
        case .next: "Next.js"
        case .vite: "Vite"
        case .nuxt: "Nuxt"
        case .astro: "Astro"
        case .remix: "Remix"
        case .storybook: "Storybook"
        case .expo: "Expo"
        case .angular: "Angular"
        case .webpack: "Webpack"
        case .node: "Node"
        case .bun: "Bun"
        case .deno: "Deno"
        }
    }

    /// True for the runtime fallbacks (a bare `node server.js` listening on a port).
    public var isGenericRuntime: Bool { self == .node || self == .bun || self == .deno }

    /// Detects the framework from argv and the kernel process name.
    public static func detect(arguments: [String], processName: String) -> DevFramework? {
        let name = processName.lowercased()
        if name.hasPrefix("next-server") || name.hasPrefix("next-router") || name.hasPrefix("next-render") {
            return .next
        }

        let lower = arguments.map { $0.lowercased() }
        let joined = lower.joined(separator: " ")
        let tokens = Set(lower.map { ($0 as NSString).lastPathComponent })
        func has(_ token: String) -> Bool { tokens.contains(token) }
        func hasAny(_ list: String...) -> Bool { list.contains(where: has) }

        if joined.contains("/next/dist/") || joined.contains("next-server")
            || (has("next") && hasAny("dev", "start", "build")) { return .next }
        if joined.contains("nuxi") || joined.contains("/nuxt/bin/") || (has("nuxt") && has("dev")) { return .nuxt }
        if joined.contains("/astro/astro") || (has("astro") && hasAny("dev", "preview")) { return .astro }
        if joined.contains("@remix-run/dev") || (hasAny("remix", "react-router") && has("dev")) { return .remix }
        if joined.contains("storybook") { return .storybook }
        if joined.contains("@expo/cli") || joined.contains("expo/bin/cli") || (has("expo") && has("start")) { return .expo }
        if joined.contains("@angular/cli") || (has("ng") && has("serve")) { return .angular }
        if joined.contains("webpack-dev-server") || (has("webpack") && has("serve")) { return .webpack }
        if joined.contains("/vite/bin/vite") || has("vite") || has("vite.js") { return .vite }
        return nil
    }

    static func runtime(forExecutable name: String) -> DevFramework {
        switch name.lowercased() {
        case "bun": .bun
        case "deno": .deno
        default: .node
        }
    }
}

public enum DevServerMode: String, Sendable, Codable {
    case dev, start, build, unknown

    public var label: String {
        switch self {
        case .dev: "dev"
        case .start: "prod"
        case .build: "build"
        case .unknown: ""
        }
    }

    static func detect(arguments: [[String]]) -> DevServerMode {
        // Split on spaces too: npm rewrites its argv into one string ("npm run dev").
        let tokens = Set(arguments.flatMap { list in
            list.flatMap { $0.lowercased().split(separator: " ").map { ($0 as NSString).lastPathComponent } }
        })
        if tokens.contains("build") { return .build }
        if tokens.contains("dev") || tokens.contains("serve") || tokens.contains("develop") { return .dev }
        if tokens.contains("start") || tokens.contains("preview") { return .start }
        return .unknown
    }
}
