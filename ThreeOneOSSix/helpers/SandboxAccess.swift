import Foundation

/// Central de compatibilidade de versões.
enum ExploitSupportPolicy {
    static func supportsKernelExploit(major: Int, minor: Int, patch: Int) -> Bool {
        return (major == 17 || major == 18)
    }

    static func supportsBadQuery(major: Int, minor: Int, patch: Int) -> Bool {
        // Cobre iOS 26.0 até 26.6.9
        return major == 26 && (minor < 7)
    }

    static func supportsWorseQuery(major: Int, minor: Int, patch: Int) -> Bool {
        // Cobre iOS 26.7 até iOS 27.x
        if major == 26 && minor >= 7 { return true }
        if major >= 27 { return true }
        return false
    }

    static func isExperimental(major: Int, minor: Int) -> Bool {
        // Força o uso do worseQuery em versões futuras (ex: iOS 28)
        return major > 27
    }
}

/// The container-access backend selected for the running OS.
enum SandboxBackend: String {
    case kernel
    case badQuery
    case worseQuery
    case unsupported

    var displayName: String {
        switch self {
        case .kernel: return "kernel"
        case .badQuery: return "bad_query"
        case .worseQuery: return "worse_query"
        case .unsupported: return "unsupported"
        }
    }
}

/// One place for every sandbox grant.
enum SandboxAccess {
    static var backend: SandboxBackend {
        let v = AppInfo.versionTuple
        if ExploitSupportPolicy.supportsKernelExploit(major: v.major, minor: v.minor, patch: v.patch) {
            return .kernel
        }
        if ExploitSupportPolicy.supportsWorseQuery(major: v.major, minor: v.minor, patch: v.patch) ||
            ExploitSupportPolicy.isExperimental(major: v.major, minor: v.minor) {
            return .worseQuery
        }
        if ExploitSupportPolicy.supportsBadQuery(major: v.major, minor: v.minor, patch: v.patch) {
            return .badQuery
        }
        return .unsupported
    }

    static var appGroup: String? {
        worse_query_app_group()
    }

    static var hasAppGroup: Bool { appGroup != nil }
    static var needsWorseQuery: Bool { backend == .worseQuery }

    static var systemAreasReachable: Bool {
        switch backend {
        case .kernel, .badQuery: return true
        case .worseQuery: return AppInfo.versionTuple.major >= 27
        case .unsupported: return false
        }
    }

    static var systemGroupWritable: Bool {
        backend == .worseQuery || backend == .kernel
    }

    static var systemGroupFeaturesUnavailable: Bool {
        !systemGroupWritable
    }

    static var systemGroupParentListable: Bool {
        let v = AppInfo.versionTuple
        return !(v.major == 27 && v.minor == 0 && v.patch == 1)
    }

    static func prepare() {
        guard backend == .worseQuery else { return }
        if !worse_query_recover() {
            log("sandbox: worse_query recovery skipped or needs attention")
        }
    }

    static func probe() -> Bool {
        switch backend {
        case .kernel:
            return KernelExploit.hasKernelSandboxAccess()
        case .badQuery:
            let handle = grant(path: ContainerStore.appDataRoot)
            if handle >= 0 {
                release(handle)
                return true
            }
            if let docs = try? FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: false) {
                let fallback = grant(path: docs.path)
                if fallback >= 0 {
                    release(fallback)
                    return true
                }
            }
            if let group = appGroup, let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
                let fallback = grant(path: groupURL.path)
                if fallback >= 0 {
                    release(fallback)
                    return true
                }
            }
            return false
        case .worseQuery:
            guard let group = appGroup,
                  let groupURL = FileManager.default.containerURL(
                    forSecurityApplicationGroupIdentifier: group
                  ) else {
                log("sandbox: no App Group entitlement — worse_query cannot run")
                return false
            }
            if grant(path: groupURL.path) >= 0 {
                return true
            }
            let handle = grant(path: ContainerStore.appDataRoot)
            if handle >= 0 {
                return true
            }
            log("sandbox: worse_query probe failed on the App Group and app-data root")
            return false
        case .unsupported:
            return false
        }
    }

    static func grant(path: String) -> Int64 {
        let clean = path.hasSuffix("/") && path.count > 1 ? String(path.dropLast()) : path
        switch backend {
        case .kernel:
            return -1
        case .badQuery:
            var pathC = clean.utf8CString.map { Int8($0) }
            return bad_query(&pathC, true, nil, false)
        case .worseQuery:
            var pathC = clean.utf8CString.map { Int8($0) }
            return worse_query_grant(&pathC)
        case .unsupported:
            return -1
        }
    }

    static func release(_ handle: Int64) {
        guard handle >= 0 else { return }
        switch backend {
        case .kernel:
            break
        case .badQuery:
            bad_query_release(handle)
        case .worseQuery:
            worse_query_release(handle)
        case .unsupported:
            break
        }
    }
}
