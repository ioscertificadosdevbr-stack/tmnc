import Foundation

enum DevicePatchService {
    private static let transactionLock = NSRecursiveLock()

    static func apply(project: PatchProject, backupRoot: URL? = nil) throws -> PatchTransactionReceipt {
        try withTransactionLock {
            let bundleIDs = orderedBundleIdentifiers(in: project)
            return try withResolvedContainers(bundleIDs: bundleIDs) { roots in
                try PatchTransaction.apply(
                    project: project,
                    backupRoot: try backupRoot ?? PatchProjectLibrary.backupRootURL(),
                    containerResolver: { bundleID in
                        guard let root = roots[bundleID] else {
                            throw PatchPackageError.targetAppUnavailable(bundleID)
                        }
                        return root
                    }
                )
            }
        }
    }

    /// Opportunistically preload verified backup bytes for a faster future
    /// deactivation. This is deliberately outside the transaction lock: it
    /// only reads immutable transaction backups and must never make the user
    /// wait before a restore can begin.
    @discardableResult
    static func prepareRestoreCache(receipt: PatchTransactionReceipt) throws -> Int {
        try PatchTransaction.prepareRestoreCache(receipt: receipt)
    }

    static func inspectRestore(receipt: PatchTransactionReceipt) throws -> PatchRestoreInspection {
        try withTransactionLock {
            let bundleIDs = try PatchTransaction.requiredBundleIdentifiers(for: receipt)
            return try withResolvedContainers(bundleIDs: bundleIDs) { roots in
                try PatchTransaction.inspectRestore(
                    receipt: receipt,
                    containerResolver: { bundleID in
                        guard let root = roots[bundleID] else {
                            throw PatchPackageError.targetAppUnavailable(bundleID)
                        }
                        return root
                    }
                )
            }
        }
    }

    static func restore(
        receipt: PatchTransactionReceipt,
        allowChangedTargets: Bool = false,
        preflight: PatchRestoreInspection? = nil,
        checkCurrentTargets: Bool = true,
        verifyBackupIntegrity: Bool = true
    ) throws {
        try withTransactionLock {
            let bundleIDs = try PatchTransaction.requiredBundleIdentifiers(for: receipt)
            try withResolvedContainers(bundleIDs: bundleIDs) { roots in
                try PatchTransaction.restore(
                    receipt: receipt,
                    allowChangedTargets: allowChangedTargets,
                    preflight: preflight,
                    checkCurrentTargets: checkCurrentTargets,
                    verifyBackupIntegrity: verifyBackupIntegrity,
                    containerResolver: { bundleID in
                        guard let root = roots[bundleID] else {
                            throw PatchPackageError.targetAppUnavailable(bundleID)
                        }
                        return root
                    }
                )
            }
        }
    }

    static func resetToAppliedState(
        receipt: PatchTransactionReceipt,
        project: PatchProject
    ) throws {
        try withTransactionLock {
            let bundleIDs = try PatchTransaction.requiredBundleIdentifiers(for: receipt)
            try withResolvedContainers(bundleIDs: bundleIDs) { roots in
                try PatchTransaction.resetToAppliedState(
                    receipt: receipt,
                    fallbackProject: project,
                    containerResolver: { bundleID in
                        guard let root = roots[bundleID] else {
                            throw PatchPackageError.targetAppUnavailable(bundleID)
                        }
                        return root
                    }
                )
            }
        }
    }

    static func latestReceipt(projectID: UUID) -> PatchTransactionReceipt? {
        withTransactionLock {
            guard let backupRoot = try? PatchProjectLibrary.backupRootURL() else { return nil }
            return PatchTransaction.latestReceipt(projectID: projectID, backupRoot: backupRoot)
        }
    }
    static func checkedLatestReceipt(projectID: UUID) throws -> PatchTransactionReceipt? {
        try checkedLatestReceipt(projectID: projectID, backupRoot: nil)
    }

    static func checkedLatestReceipt(projectID: UUID, backupRoot: URL?) throws -> PatchTransactionReceipt? {
        try withTransactionLock {
            let root = try backupRoot ?? PatchProjectLibrary.backupRootURL()
            return try PatchTransaction.checkedLatestReceipt(projectID: projectID, backupRoot: root)
        }
    }

    static func checkedReceipt(
        transactionID: UUID,
        projectID: UUID,
        backupRoot: URL
    ) throws -> PatchTransactionReceipt? {
        try withTransactionLock {
            try PatchTransaction.checkedReceipt(
                transactionID: transactionID,
                projectID: projectID,
                backupRoot: backupRoot
            )
        }
    }

    static func remoteBackupRootURL() throws -> URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("3106/RemoteBackups", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private static func withTransactionLock<T>(_ operation: () throws -> T) rethrows -> T {
        transactionLock.lock()
        defer { transactionLock.unlock() }
        return try operation()
    }

    private static func orderedBundleIdentifiers(in project: PatchProject) -> [String] {
        project.allBundleIdentifiers
    }

    private static func withResolvedContainers<T>(
        bundleIDs: [String],
        operation: ([String: URL]) throws -> T
    ) throws -> T {
        var roots: [String: URL] = [:]
        var grants: [Int64] = []
        defer {
            for grant in grants { SandboxAccess.release(grant) }
        }

        for bundleID in bundleIDs {
            guard let path = ContainerStore.resolveAppContainerPath(bundleID: bundleID),
                  ContainerStore.isApplicationContainerPath(path) else {
                throw PatchPackageError.targetAppUnavailable(bundleID)
            }
            // Keep the token for the whole transaction; a release before the
            // copy/restore would revoke it on bad_query.
            let grant = ContainerStore.grantContainerAccess(path)
            if grant >= 0 { grants.append(grant) }
            roots[bundleID] = PatchPathValidator.canonicalFileURL(URL(fileURLWithPath: path, isDirectory: true))
        }
        return try operation(roots)
    }
}
