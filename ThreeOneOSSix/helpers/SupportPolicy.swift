import Foundation

enum ExploitSupportPolicy {
    static let verifiedIOS17Range = "17.0–17.7.x"
    static let verifiedIOS18Range = "18.0–18.7.1"
    static let verifiedIOS26BadQueryRange = "26.0–26.6.9"
    static let verifiedIOS26WorseQueryRange = "26.7–26.7.2"
    static let verifiedIOS27Range = "27.0–27.3 beta 1"

    static func supportsKernelExploit(major: Int, minor: Int, patch: Int) -> Bool {
        guard minor >= 0, patch >= 0 else { return false }
        // Expande para tentar suportar 15 e 16 (com aviso de risco no app)
        return (major >= 15 && major <= 18)
    }

    /// bad_query ainda funciona nas builds em que foi verificado.
    static func supportsBadQuery(major: Int, minor: Int, patch: Int) -> Bool {
        guard major == 26, minor >= 0, patch >= 0 else { return false }
        // Expande até o final da linha 26.6.x
        return minor < 7
    }

    /// worse_query cobre do 26.7 em diante e o iOS 27 inteiro.
    static func supportsWorseQuery(major: Int, minor: Int, patch: Int) -> Bool {
        guard minor >= 0, patch >= 0 else { return false }
        if major == 26 {
            return minor >= 7
        }
        if major >= 27 {
            return true
        }
        return false
    }

    /// Força o uso do worseQuery em versões futuras (ex: iOS 28)
    static func isExperimental(major: Int, minor: Int) -> Bool {
        return major > 27
    }

    static func isSupported(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        if supportsKernelExploit(major: major, minor: minor, patch: patch) { return true }
        if supportsBadQuery(major: major, minor: minor, patch: patch) { return true }
        if supportsWorseQuery(major: major, minor: minor, patch: patch) { return true }
        return isExperimental(major: major, minor: minor)
    }
}
