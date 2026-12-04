import Combine
import CryptoKit
import Foundation
import Security
import UIKit

private func secureRemoteMediaURL(_ rawValue: String?) -> URL? {
    guard let rawValue = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines), !rawValue.isEmpty else { return nil }
    let baseURL = DevWillTechLicenseConfiguration.baseURL
    let candidate: URL?
    if rawValue.hasPrefix("/") && !rawValue.hasPrefix("//") {
        candidate = URL(string: rawValue, relativeTo: baseURL)?.absoluteURL
    } else {
        candidate = URL(string: rawValue)
    }
    guard let url = candidate,
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          components.scheme?.lowercased() == "https",
          components.host != nil,
          components.user == nil,
          components.password == nil else { return nil }
    return url
}

struct RemotePatch: Codable, Identifiable {
    let id: String
    var name: String
    var category: String?
    var module: String?
    var previewImageURL: URL?
    var previewModelURL: URL?
    var requiredTier: String?
    var premiumOnly: Bool
    var categorySortOrder: Int
    var maxActivePatches: Int
    var description: String?
    var version: String?
    var status: String
    var risk: Bool
    var activationPercent: Int?
    var downloadURL: URL?
    var sha256: String?

    private enum CodingKeys: String, CodingKey {
        case id, name, category, categoryId, module, destinationModule, previewImageURL, previewImageUrl, previewModelURL, previewModelUrl, thumbnailURL, thumbnailUrl, iconURL, iconUrl, requiredTier, minimumTier, tier, premiumOnly, premium, categorySortOrder, sortOrder, order, maxActivePatches, description, note, version, status, risk, activationPercent
        case downloadURL, fileURL, download, file, sha256
    }

    init(
        id: String,
        name: String,
        category: String? = nil,
        module: String? = nil,
        previewImageURL: URL? = nil,
        previewModelURL: URL? = nil,
        requiredTier: String? = nil,
        premiumOnly: Bool = false,
        categorySortOrder: Int = Int.max,
        maxActivePatches: Int = 1,
        description: String? = nil,
        version: String? = nil,
        status: String = "desativado",
        risk: Bool = false,
        activationPercent: Int? = nil,
        downloadURL: URL? = nil,
        sha256: String? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.module = module
        self.previewImageURL = previewImageURL
        self.previewModelURL = previewModelURL
        self.requiredTier = requiredTier
        self.premiumOnly = premiumOnly
        self.categorySortOrder = categorySortOrder
        self.maxActivePatches = max(1, maxActivePatches)
        self.description = description
        self.version = version
        self.status = status
        self.risk = risk
        self.activationPercent = activationPercent.map { min(100, max(0, $0)) }
        self.downloadURL = downloadURL
        self.sha256 = sha256
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decode(String.self, forKey: .id))
            ?? (try? container.decode(Int.self, forKey: .id)).map(String.init)
            ?? ""
        name = (try? container.decode(String.self, forKey: .name)) ?? "Patch \(id)"
        category = (try? container.decode(String.self, forKey: .category))
            ?? (try? container.decode(String.self, forKey: .categoryId))
            ?? (try? container.decode(Int.self, forKey: .categoryId)).map(String.init)
        module = (try? container.decode(String.self, forKey: .module))
            ?? (try? container.decode(String.self, forKey: .destinationModule))
        func decodeString(_ key: CodingKeys) -> String? {
            try? container.decode(String.self, forKey: key)
        }
        let previewURLValues: [String?] = [
            decodeString(.previewImageURL),
            decodeString(.previewImageUrl),
            decodeString(.thumbnailURL),
            decodeString(.thumbnailUrl),
            decodeString(.iconURL),
            decodeString(.iconUrl)
        ]
        let rawPreviewURL: String? = previewURLValues.compactMap { $0 }.first
        previewImageURL = secureRemoteMediaURL(rawPreviewURL)
        previewModelURL = secureRemoteMediaURL(decodeString(.previewModelURL) ?? decodeString(.previewModelUrl))
        requiredTier = (try? container.decode(String.self, forKey: .requiredTier))
            ?? (try? container.decode(String.self, forKey: .minimumTier))
            ?? (try? container.decode(String.self, forKey: .tier))
        premiumOnly = (try? container.decode(Bool.self, forKey: .premiumOnly))
            ?? (try? container.decode(Bool.self, forKey: .premium))
            ?? false
        categorySortOrder = (try? container.decode(Int.self, forKey: .categorySortOrder))
            ?? (try? container.decode(Int.self, forKey: .sortOrder))
            ?? (try? container.decode(Int.self, forKey: .order))
            ?? Int.max
        maxActivePatches = max(1, (try? container.decode(Int.self, forKey: .maxActivePatches)) ?? 1)
        description = (try? container.decode(String.self, forKey: .description))
            ?? (try? container.decode(String.self, forKey: .note))
        version = try? container.decode(String.self, forKey: .version)
        status = (try? container.decode(String.self, forKey: .status)) ?? "desativado"
        risk = (try? container.decode(Bool.self, forKey: .risk)) ?? false
        activationPercent = (try? container.decode(Int.self, forKey: .activationPercent)).map { min(100, max(0, $0)) }
        sha256 = try? container.decode(String.self, forKey: .sha256)
        let downloadURLValues: [String?] = [
            decodeString(.fileURL),
            decodeString(.downloadURL),
            decodeString(.download),
            decodeString(.file)
        ]
        let rawURL: String? = downloadURLValues.compactMap { $0 }.first
        downloadURL = rawURL.flatMap { URL(string: $0) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(category, forKey: .category)
        try container.encodeIfPresent(module, forKey: .module)
        try container.encodeIfPresent(previewImageURL, forKey: .previewImageURL)
        try container.encodeIfPresent(previewModelURL, forKey: .previewModelURL)
        try container.encodeIfPresent(requiredTier, forKey: .requiredTier)
        try container.encode(premiumOnly, forKey: .premiumOnly)
        try container.encode(categorySortOrder, forKey: .categorySortOrder)
        try container.encode(maxActivePatches, forKey: .maxActivePatches)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(version, forKey: .version)
        try container.encode(status, forKey: .status)
        try container.encode(risk, forKey: .risk)
        try container.encodeIfPresent(activationPercent, forKey: .activationPercent)
        try container.encodeIfPresent(downloadURL, forKey: .downloadURL)
        try container.encodeIfPresent(sha256, forKey: .sha256)
    }
}

private struct CachedRemoteCatalog: Codable {
    let patches: [RemotePatch]
    let savedAt: Date
    private enum CodingKeys: String, CodingKey { case patches, savedAt }
    init(patches: [RemotePatch], savedAt: Date) { self.patches = patches; self.savedAt = savedAt }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        patches = try container.decode([RemotePatch].self, forKey: .patches)
        savedAt = try container.decode(Date.self, forKey: .savedAt)
    }
}

struct RemoteTutorialVideo: Decodable, Identifiable {
    let id: String
    let title: String
    let url: URL
    let mime: String?
    init(id: String, title: String, url: URL, mime: String?) { self.id = id; self.title = title; self.url = url; self.mime = mime }
}
struct RemoteTutorialSection: Decodable, Identifiable {
    let id: String
    let title: String
    let icon: String?
    let body: [String]
}
struct RemoteTutorial: Decodable {
    let version: Int
    let title: String?
    let sections: [RemoteTutorialSection]
    let videos: [RemoteTutorialVideo]
    init(version: Int, title: String?, sections: [RemoteTutorialSection], videos: [RemoteTutorialVideo]) { self.version = version; self.title = title; self.sections = sections; self.videos = videos }
    private enum CodingKeys: String, CodingKey { case version, title, sections, videos }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(Int.self, forKey: .version)) ?? 1
        title = try? c.decode(String.self, forKey: .title)
        sections = (try? c.decode([RemoteTutorialSection].self, forKey: .sections)) ?? []
        videos = (try? c.decode([RemoteTutorialVideo].self, forKey: .videos)) ?? []
    }
}
struct RemoteTutorialModule: Decodable, Identifiable {
    let id: String
    let title: String
    let icon: String?
    let sortOrder: Int
    let sections: [RemoteTutorialSection]
    let videos: [RemoteTutorialVideo]
    var tutorial: RemoteTutorial { RemoteTutorial(version: max(sortOrder, 1), title: title, sections: sections, videos: videos) }
}
private struct ActiveRemotePatchRecord: Codable {
    let projectID: UUID
    var name: String
    var category: String?
    var module: String?
    var version: String?
    var risk: Bool
    let installedAt: Date
    var phase: String? = nil
    var transactionID: UUID? = nil
}

private struct LicenseBootstrapPayload: Decodable {
    struct License: Decodable {
        let id: String
        let plan: String
        let status: String
        let expiresAt: String?
    }
    struct Content: Decodable {
        let version: Int
        let bannerGifUrl: String?
        let iconUrl: String?
        let bannerGifVersion: String?
        let iconVersion: String?
        let openingAudioUrl: String?
        let appName: String?

        private enum CodingKeys: String, CodingKey {
            case version, bannerGifUrl, iconUrl, bannerGifVersion, iconVersion, openingAudioUrl, opening_audio_url, appName, name
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            version = try container.decode(Int.self, forKey: .version)
            bannerGifUrl = try container.decodeIfPresent(String.self, forKey: .bannerGifUrl)
            iconUrl = try container.decodeIfPresent(String.self, forKey: .iconUrl)
            openingAudioUrl = (try? container.decodeIfPresent(String.self, forKey: .openingAudioUrl))
                ?? (try? container.decodeIfPresent(String.self, forKey: .opening_audio_url)) ?? nil
            appName = (try? container.decode(String.self, forKey: .appName))
                ?? (try? container.decode(String.self, forKey: .name))
            func versionValue(_ key: CodingKeys) -> String? {
                if let value = try? container.decode(String.self, forKey: key) { return value }
                if let value = try? container.decode(Int.self, forKey: key) { return String(value) }
                return nil
            }
            bannerGifVersion = versionValue(.bannerGifVersion)
            iconVersion = versionValue(.iconVersion)
        }
    }
    let licenses: [License]
    let effectivePermissions: DevWillTechLicenseConfiguration.EffectivePermissions
    let content: Content
    struct Branding: Decodable { let appName: String? }
    let branding: Branding?
    let tutorials: [RemoteTutorialModule]?
    let checkedAt: String
}

private struct LicenseAPIErrorPayload: Decodable {
    let error: String
    let message: String
}

enum RemotePatchToggleResult {
    case completed
    case requiresRiskConfirmation
    case requiresPassword
    case restoreNeedsConfirmation([String])
    case failed(String)
}

enum RemotePatchToggleProgress: Int, CaseIterable, Hashable {
    case checkingAccess
    case downloadingPackage
    case verifyingPackage
    case preparingPatch
    case applyingPatch
    case checkingBackup
    case restoringFiles

    var title: String {
        switch self {
        case .checkingAccess: return "Verificando licença"
        case .downloadingPackage: return "Baixando pacote"
        case .verifyingPackage: return "Validando pacote"
        case .preparingPatch: return "Preparando patch"
        case .applyingPatch: return "Injetando"
        case .checkingBackup: return "Desativando"
        case .restoringFiles: return "Desativando"
        }
    }

    var detail: String {
        switch self {
        case .checkingAccess: return "Confirmando a licença no servidor antes de iniciar qualquer download."
        case .downloadingPackage: return "Pacote autorizado sendo baixado para este aparelho."
        case .verifyingPackage: return "Conferindo a versão publicada e o hash SHA-256 do arquivo."
        case .preparingPatch: return "Validando a estrutura e preparando a transação local."
        case .applyingPatch: return "Aplicando as alterações pelo mecanismo nativo do app."
        case .checkingBackup: return "Verificando o journal e os arquivos que serão restaurados."
        case .restoringFiles: return "Repondo os arquivos originais salvos neste aparelho."
        }
    }

    var symbol: String {
        switch self {
        case .checkingAccess: return "checkmark.shield"
        case .downloadingPackage: return "arrow.down.circle"
        case .verifyingPackage: return "checkmark.seal"
        case .preparingPatch: return "slider.horizontal.3"
        case .applyingPatch: return "bolt.fill"
        case .checkingBackup: return "doc.text.magnifyingglass"
        case .restoringFiles: return "arrow.uturn.backward.circle"
        }
    }
}

@MainActor
final class RemoteIntegration: ObservableObject {
    static let shared = RemoteIntegration()

    @Published private(set) var licensed = false
    @Published private(set) var serviceAllowed = false
    @Published private(set) var effectivePermissions = DevWillTechLicenseConfiguration.EffectivePermissions.denied
    @Published private(set) var isRestoringSession = false
    @Published private(set) var isEnteringReplacementKey = false
    @Published private(set) var isSyncing = false
    @Published private(set) var isUpdatingRemotePackages = false
    @Published private(set) var remoteContentIsAvailable = false
    @Published private(set) var gateMessage: String?
    @Published private(set) var patches: [RemotePatch] = []
    @Published private(set) var tutorial: RemoteTutorial?
    @Published private(set) var tutorialModules: [RemoteTutorialModule] = []
    @Published private(set) var selectedTutorialModuleID: String?
    @Published private(set) var isLoading = false
    @Published private(set) var lastVerifiedAt: Date?
    @Published private(set) var lastCatalogSync: Date?
    @Published private(set) var licensePlanDays: Int?
    @Published private(set) var licenseExpiresAt: String?
    @Published private(set) var basicLicenseExpiresAt: String?
    @Published private(set) var proLicenseExpiresAt: String?
    @Published private(set) var hasBasicLicense = false
    @Published private(set) var hasProLicense = false
    @Published private(set) var licenseMaxDevices: Int?
    @Published private(set) var licenseTier = "basic"
    @Published private(set) var licenseErrorCode: String?
    @Published private(set) var hasServiceResponse = false
    @Published private(set) var bannerGifURL: URL?
    @Published private(set) var storeImageURL: URL?
    @Published private(set) var openingAudioURL: URL?
    @Published private(set) var bannerGifVersion: String?
    @Published private(set) var storeImageVersion: String?
    @Published private(set) var storeName = "Tropa Master"
    @Published private(set) var activePatchIDs: Set<String> = []
    @Published private(set) var busyPatchIDs: Set<String> = []
    @Published var errorMessage: String?
    @Published var licenseKey = ""
    @Published private(set) var globalStatus = "checking"

    private let session = URLSession(configuration: .ephemeral)
    private let keychainService = "com.devwilltech.3106.remote"
    private let licenseAccount = "license.key"
    private let mobileTokenAccount = "mobile.session.token"
    private let pendingActivationAccount = "activationToken.pending"
    private let deviceAccount = "device.hwid"
    private let licenseStorageKey = "3106.remote.license"
    private let mobileTokenExpirationKey = "devwilltech.mobile.token.expiresAt"
    private let lastVerifiedStorageKey = "devwilltech.remote.lastVerifiedAt.v1"
    private let licenseTierStorageKey = "devwilltech.remote.licenseTier.v1"
    private let bannerGifStorageKey = "devwilltech.remote.bannerGifURL.v1"
    private let storeImageStorageKey = "devwilltech.remote.storeImageURL.v1"
    private let bannerGifVersionStorageKey = "devwilltech.remote.bannerGifVersion.v1"
    private let storeImageVersionStorageKey = "devwilltech.remote.storeImageVersion.v1"
    private let openingAudioStorageKey = "devwilltech.remote.openingAudioURL.v1"
    private let storeNameStorageKey = "devwilltech.remote.storeName.v1"
    private let activePatchStorageKey = "com.devwilltech.store.active-patches.v1"
    private let catalogCacheStorageKey = "com.devwilltech.store.remote-catalog.v1"
    private let packageCacheDirectoryName = "DevWillTech/PatchPackages"
    // Keep independent catalog traffic low. Explicit user refreshes bypass this
    // window, while automatic catalog refreshes happen at most once every four hours.
    private let catalogRefreshValidityWindow: TimeInterval = 4 * 60 * 60
    private var activePatchRecords: [String: ActiveRemotePatchRecord] = [:]
    private var pendingPackageData: [String: Data] = [:]
    private var downloadedPackageCache: (patchID: String, sha256: String, data: Data)?
    private var preparedProjectCache: (patchID: String, sha256: String, project: PatchProject)?
    private var lastCatalogRefresh = Date.distantPast
    private var catalogRefreshInProgress = false
    private var automaticCatalogRefreshTask: Task<Void, Never>?
    private var automaticCatalogRefreshID: UUID?
    private var syncOperationCount = 0
    private var restoreAttempted = false

    private var baseURL: URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "DEVWILLTECH_API_BASE_URL") as? String else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value),
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https",
              components.host != nil,
              components.user == nil,
              components.password == nil,
              components.query == nil,
              components.fragment == nil,
              components.path.isEmpty || components.path == "/" else { return nil }
        return url
    }

    var isConfigured: Bool { licenseIntegrationReady }
    var licenseIntegrationReady: Bool { DevWillTechLicenseConfiguration.isImplemented }
    var hasSavedLicenseKey: Bool {
        !allActivationTokens.isEmpty || readKeychain(account: pendingActivationAccount) != nil
    }
    private var allActivationTokens: [String] {
        var seen = Set<String>()
        return DevWillTechLicenseConfiguration.Plan.allCases
            .flatMap { activationTokens(for: $0) }
            .filter { seen.insert($0).inserted }
    }
    private func activationTokens(for plan: DevWillTechLicenseConfiguration.Plan) -> [String] {
        guard let raw = readKeychain(account: plan.keychainAccount),
              let data = raw.data(using: .utf8) else { return [] }
        if let tokens = try? JSONDecoder().decode([String].self, from: data) {
            return tokens.filter { !$0.isEmpty }
        }
        return raw.isEmpty ? [] : [raw]
    }
    private var savedMobileToken: String? { readKeychain(account: mobileTokenAccount) }
    var deviceModelName: String {
        let identifier = AppInfo.displayMachineName
        return GestaltRegionService.siriNativeModels.first(where: { $0.id == identifier })?.name ?? identifier
    }
    var iosVersion: String { UIDevice.current.systemVersion }
    var deviceIdentifierSuffix: String { String(hwid.suffix(8)) }
    var activePatchCount: Int { activePatchIDs.count }
    var hasProAccess: Bool { effectivePermissions.hasProFeatures }
    var hasBasicAccess: Bool { effectivePermissions.hasBasicFeatures }

    var maskedLicenseKey: String {
        hasSavedLicenseKey ? "Armazenada como token seguro" : "Não armazenada"
    }

    var patchesForDisplay: [RemotePatch] {
        let visibleIDs = Set(patches.map(\.id))
        let archived = activePatchRecords.keys.sorted().compactMap { id -> RemotePatch? in
            guard !visibleIDs.contains(id), let record = activePatchRecords[id] else { return nil }
            return RemotePatch(
                id: id,
                name: record.name,
                category: record.category,
                module: record.module,
                description: "Retirado do catálogo. Você ainda pode desligar e restaurar este patch.",
                version: record.version,
                status: "desativado",
                risk: record.risk,
                activationPercent: nil
            )
        }
        return patches + archived
    }

    var recoveryPatches: [RemotePatch] {
        patchesForDisplay.filter { activePatchIDs.contains($0.id) }
    }

    private var hwid: String {
        if let stored = readKeychain(account: deviceAccount), !stored.isEmpty { return stored }
        let generated = UUID().uuidString.uppercased()
        guard writeKeychain(generated, account: deviceAccount), readKeychain(account: deviceAccount) == generated else {
            return ""
        }
        return generated
    }

    private init() {
        // Limpe apenas credenciais antigas da licença substituída. O token e a
        // expiração das APIs independentes de catálogo não pertencem a este fluxo.
        licenseKey = ""
        licenseTier = "basic"
        if let cachedName = Self.safePresentationName(UserDefaults.standard.string(forKey: storeNameStorageKey)) {
            storeName = cachedName
        }
        deleteKeychain(account: licenseAccount)
        UserDefaults.standard.removeObject(forKey: licenseStorageKey)
        UserDefaults.standard.removeObject(forKey: licenseTierStorageKey)
        if let rawBanner = UserDefaults.standard.string(forKey: bannerGifStorageKey),
           let cachedBanner = URL(string: rawBanner),
           cachedBanner.scheme?.lowercased() == "https" {
            bannerGifURL = cachedBanner
        }
        bannerGifVersion = UserDefaults.standard.string(forKey: bannerGifVersionStorageKey)
        if let rawStoreImage = UserDefaults.standard.string(forKey: storeImageStorageKey),
           let cachedStoreImage = URL(string: rawStoreImage),
           cachedStoreImage.scheme?.lowercased() == "https" {
            storeImageURL = cachedStoreImage
        }
        if let cachedAudio = secureRemoteMediaURL(UserDefaults.standard.string(forKey: openingAudioStorageKey)) {
            openingAudioURL = cachedAudio
        }
        storeImageVersion = UserDefaults.standard.string(forKey: storeImageVersionStorageKey)
        if let data = UserDefaults.standard.data(forKey: activePatchStorageKey),
           let records = try? JSONDecoder().decode([String: ActiveRemotePatchRecord].self, from: data) {
            activePatchRecords = records
            activePatchIDs = Set(records.keys)
        }
        if let data = UserDefaults.standard.data(forKey: catalogCacheStorageKey),
           let cached = try? JSONDecoder().decode(CachedRemoteCatalog.self, from: data) {
            patches = cached.patches
            lastCatalogSync = cached.savedAt
            lastCatalogRefresh = cached.savedAt
        }
        // Publish bundle patches immediately. The authenticated screen remains
        // gated below, but the local catalog must not depend on a remote catalog
        // request succeeding before it can render the embedded package.
        let embedded = embeddedRemotePatches()
        let embeddedIDs = Set(embedded.map(\.id))
        let embeddedHashes = Set(embedded.compactMap { $0.sha256?.lowercased() })
        patches = patches.filter { patch in
            !embeddedIDs.contains(patch.id)
                && !(patch.sha256.map { embeddedHashes.contains($0.lowercased()) } ?? false)
        } + embedded
        isRestoringSession = !licenseKey.isEmpty
    }

    private func clearCachedAuthorizationTimestamp() {
        lastVerifiedAt = nil
        UserDefaults.standard.removeObject(forKey: lastVerifiedStorageKey)
    }

    private func readKeychain(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    private func writeKeychain(_ value: String, account: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let update = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if update == errSecSuccess { return true }
        guard update == errSecItemNotFound else { return false }
        var item = query
        attributes.forEach { item[$0.key] = $0.value }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    private func deleteKeychain(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    private func clearStoredLicense() {
        deleteKeychain(account: licenseAccount)
        deleteKeychain(account: pendingActivationAccount)
        for plan in DevWillTechLicenseConfiguration.Plan.allCases {
            deleteKeychain(account: plan.keychainAccount)
        }
        UserDefaults.standard.removeObject(forKey: licenseStorageKey)
        downloadedPackageCache = nil
        preparedProjectCache = nil
        pendingPackageData.removeAll(keepingCapacity: false)
        licenseKey = ""
        licensed = false
        clearCachedAuthorizationTimestamp()
        licensePlanDays = nil
        licenseExpiresAt = nil
        basicLicenseExpiresAt = nil
        proLicenseExpiresAt = nil
        hasBasicLicense = false
        hasProLicense = false
        licenseMaxDevices = nil
        licenseTier = "basic"
        effectivePermissions = .denied
        UserDefaults.standard.removeObject(forKey: licenseTierStorageKey)
    }

    func prepareForKeyEntry() {
        // A suspensão de uma licença deve permitir a entrada de uma nova key.
        // Não confundir o estado da licença antiga com indisponibilidade global do serviço.
        isEnteringReplacementKey = true
        licenseKey = ""
        licenseErrorCode = nil
        errorMessage = nil
        gateMessage = nil
    }

    private func endpoint(_ path: String) throws -> URL {
        guard let baseURL, let url = URL(string: path, relativeTo: baseURL)?.absoluteURL else {
            throw RemoteError.configuration
        }
        return url
    }

    private func attachMobileCredentials(to request: inout URLRequest) {
        // Preserva a autenticação legada das rotas independentes do catálogo.
        // A API de licenças usa seu contrato próprio e não passa por este helper.
        if let token = savedMobileToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        attachActivationCredentials(to: &request)
    }

    private func attachActivationCredentials(to request: inout URLRequest) {
        let tokens = allActivationTokens.filter { $0.count >= 32 && $0.count <= 200 }
        guard !hwid.isEmpty, !tokens.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: tokens) else { return }
        request.setValue(hwid, forHTTPHeaderField: "X-DevWillTech-Device-ID")
        request.setValue(data.base64EncodedString(), forHTTPHeaderField: "X-DevWillTech-Activation-Tokens")
    }

    private func persistActivationToken(_ token: String, for plan: DevWillTechLicenseConfiguration.Plan) throws {
        var tokens = activationTokens(for: plan)
        if !tokens.contains(token) { tokens.append(token) }
        guard let data = try? JSONEncoder().encode(tokens),
              let value = String(data: data, encoding: .utf8),
              writeKeychain(value, account: plan.keychainAccount) else {
            throw RemoteError.response("Não foi possível guardar o token seguro neste aparelho.", code: nil, status: 500)
        }
    }

    private func licenseRequest(_ path: String, body: [String: Any]) async throws -> Data {
        guard let url = URL(string: path, relativeTo: DevWillTechLicenseConfiguration.baseURL)?.absoluteURL else {
            throw RemoteError.configuration
        }
        var request = URLRequest(url: url, timeoutInterval: 25)
        request.httpMethod = "POST"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: request)
        } catch {
            throw RemoteError.response(
                "Não foi possível conectar à API de licenças. Confira a conexão e tente novamente.",
                code: "offline",
                status: 0
            )
        }
        let (data, response) = result
        guard let http = response as? HTTPURLResponse else { throw RemoteError.malformed }
        guard http.statusCode == 200 else {
            let payload = try? JSONDecoder().decode(LicenseAPIErrorPayload.self, from: data)
            let code = payload?.error ?? "http_\(http.statusCode)"
            let message = payload?.message ?? "O servidor não conseguiu confirmar a licença (HTTP \(http.statusCode))."
            // Diagnostic only: record route/status/error code without ever logging
            // the entered key, device token, activation token, or request body.
            log("[LICENSE DIAG] route=\(path) status=\(http.statusCode) code=\(code)")
            licenseErrorCode = code
            throw RemoteError.response(message, code: code, status: http.statusCode)
        }
        log("[LICENSE DIAG] route=\(path) status=200 result=success")
        return data
    }

    private func requestBootstrap(tokens: [String]) async throws -> LicenseBootstrapPayload {
        guard !hwid.isEmpty, UUID(uuidString: hwid) != nil else {
            throw RemoteError.response("Não foi possível ler o identificador seguro deste aparelho.", code: "bad_request", status: 400)
        }
        let body: [String: Any] = ["deviceId": hwid, "activationTokens": tokens]
        let data = try await licenseRequest("/api/mobile/bootstrap", body: body)
        guard let payload = try? JSONDecoder().decode(LicenseBootstrapPayload.self, from: data),
              payload.licenses.allSatisfy({
                  ["BASIC", "PRO"].contains($0.plan)
                      && ["active", "expired", "revoked", "disabled"].contains($0.status.lowercased())
                      && !$0.id.isEmpty
              }),
              (!payload.effectivePermissions.appAccess || payload.licenses.contains(where: { $0.status.lowercased() == "active" })) else {
            throw RemoteError.malformed
        }
        return payload
    }

    private func storePendingActivation(_ token: String) throws {
        guard writeKeychain(token, account: pendingActivationAccount) else {
            throw RemoteError.response("Não foi possível guardar o token seguro neste aparelho.", code: nil, status: 500)
        }
    }

    private func finalizePendingActivation() async throws {
        guard let token = readKeychain(account: pendingActivationAccount), !token.isEmpty else { return }
        let payload = try await requestBootstrap(tokens: [token])
        let plans = Set(payload.licenses.compactMap { license -> DevWillTechLicenseConfiguration.Plan? in
            guard license.status == "active" else { return nil }
            return DevWillTechLicenseConfiguration.Plan(rawValue: license.plan)
        })
        guard !plans.isEmpty else { throw RemoteError.malformed }
        for plan in plans { try persistActivationToken(token, for: plan) }
        deleteKeychain(account: pendingActivationAccount)
    }

    private func secureHTTPSURL(_ rawValue: String?) -> URL? {
        secureRemoteMediaURL(rawValue)
    }

    private static func safePresentationName(_ rawValue: String?) -> String? {
        guard let value = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty,
              value.count <= 80,
              value.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        return value
    }

    private func latestLicenseExpiry(_ licenses: [LicenseBootstrapPayload.License]) -> String? {
        let standardFormatter = ISO8601DateFormatter()
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let candidates = licenses.compactMap { license -> (Date, String)? in
            guard let raw = license.expiresAt else { return nil }
            let date = standardFormatter.date(from: raw) ?? fractionalFormatter.date(from: raw)
            return date.map { ($0, raw) }
        }
        return candidates.max(by: { $0.0 < $1.0 })?.1
    }

    private func applyBootstrap(_ payload: LicenseBootstrapPayload) {
        let activeLicenses = payload.licenses.filter { $0.status.lowercased() == "active" }
        let basicLicenses = activeLicenses.filter { $0.plan == "BASIC" }
        let proLicenses = activeLicenses.filter { $0.plan == "PRO" }
        effectivePermissions = payload.effectivePermissions
        licensed = payload.effectivePermissions.appAccess
        serviceAllowed = payload.effectivePermissions.appAccess
        hasServiceResponse = true
        licenseErrorCode = nil
        hasBasicLicense = !basicLicenses.isEmpty
        hasProLicense = !proLicenses.isEmpty
        basicLicenseExpiresAt = basicLicenses.contains(where: { $0.expiresAt == nil }) ? nil : latestLicenseExpiry(basicLicenses)
        proLicenseExpiresAt = proLicenses.contains(where: { $0.expiresAt == nil }) ? nil : latestLicenseExpiry(proLicenses)
        licenseTier = hasProLicense ? "pro" : "basic"
        let currentLicenses = proLicenses + basicLicenses
        licenseExpiresAt = currentLicenses.contains(where: { $0.expiresAt == nil }) ? nil : latestLicenseExpiry(currentLicenses)
        licenseMaxDevices = nil
        lastVerifiedAt = ISO8601DateFormatter().date(from: payload.checkedAt)
        globalStatus = licensed ? "ok" : "license_required"
        gateMessage = licensed ? nil : "Nenhuma licença ativa foi confirmada para este aparelho."

        tutorialModules = (payload.tutorials ?? []).sorted { $0.sortOrder < $1.sortOrder }
        if let selectedTutorialModuleID, tutorialModules.contains(where: { $0.id == selectedTutorialModuleID }) {
            tutorial = tutorialModules.first(where: { $0.id == selectedTutorialModuleID })?.tutorial
        } else if let firstModule = tutorialModules.first {
            selectedTutorialModuleID = firstModule.id
            tutorial = firstModule.tutorial
        } else {
            tutorial = nil
            selectedTutorialModuleID = nil
        }

        if let name = Self.safePresentationName(payload.branding?.appName ?? payload.content.appName) {
            storeName = name
            UserDefaults.standard.set(name, forKey: storeNameStorageKey)
        }

        bannerGifURL = secureHTTPSURL(payload.content.bannerGifUrl)
        storeImageURL = secureHTTPSURL(payload.content.iconUrl)
        openingAudioURL = secureHTTPSURL(payload.content.openingAudioUrl)
        bannerGifVersion = payload.content.bannerGifVersion ?? String(payload.content.version)
        storeImageVersion = payload.content.iconVersion ?? String(payload.content.version)
        if let bannerGifURL { UserDefaults.standard.set(bannerGifURL.absoluteString, forKey: bannerGifStorageKey) }
        else { UserDefaults.standard.removeObject(forKey: bannerGifStorageKey) }
        if let bannerGifURL {
            UserDefaults.standard.set(bannerGifVersion, forKey: bannerGifVersionStorageKey)
        } else {
            bannerGifVersion = nil
            UserDefaults.standard.removeObject(forKey: bannerGifVersionStorageKey)
        }
        if let storeImageURL { UserDefaults.standard.set(storeImageURL.absoluteString, forKey: storeImageStorageKey) }
        else { UserDefaults.standard.removeObject(forKey: storeImageStorageKey) }
        if let openingAudioURL { UserDefaults.standard.set(openingAudioURL.absoluteString, forKey: openingAudioStorageKey) }
        else { UserDefaults.standard.removeObject(forKey: openingAudioStorageKey) }
        if let storeImageURL {
            UserDefaults.standard.set(storeImageVersion, forKey: storeImageVersionStorageKey)
        } else {
            storeImageVersion = nil
            UserDefaults.standard.removeObject(forKey: storeImageVersionStorageKey)
        }
    }

    /// Sincroniza apenas conteúdo público da loja; não altera a resposta nem as permissões
    /// do fluxo separado de validação de licença.
    func refreshStoreContentFromSite() async {
        guard !hwid.isEmpty else { return }
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        var body: [String: Any] = ["deviceId": hwid, "appVersion": appVersion]
        if let rawBuild = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
           let build = Int(rawBuild), build >= 0 {
            body["build"] = build
        }
        do {
            let payload = try await send(
                "/api/app/bootstrap",
                method: "POST",
                body: body,
                includeMobileCredentials: false
            )
            let mediaVersion = payload["serverTime"] as? String ?? String(Date().timeIntervalSince1970)
            func siteMediaURL(_ rawValue: Any?) -> URL? {
                guard let url = secureHTTPSURL(rawValue as? String) else { return nil }
                // Só acrescentar cache-buster a endpoints internos do próprio site;
                // URLs HTTPS externas podem conter assinaturas que não devem mudar.
                guard let siteBase = baseURL, url.host == siteBase.host, url.path.hasPrefix("/api/") else { return url }
                guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
                var items = components.queryItems ?? []
                items.removeAll { $0.name == "tm-store-version" }
                items.append(URLQueryItem(name: "tm-store-version", value: mediaVersion))
                components.queryItems = items
                return components.url ?? url
            }
            if let branding = payload["branding"] as? [String: Any] {
                if let name = Self.safePresentationName(branding["storeName"] as? String) {
                    storeName = name
                    UserDefaults.standard.set(name, forKey: storeNameStorageKey)
                }
                if branding.keys.contains("bannerGifUrl") {
                    bannerGifURL = siteMediaURL(branding["bannerGifUrl"])
                    if let bannerGifURL { UserDefaults.standard.set(bannerGifURL.absoluteString, forKey: bannerGifStorageKey) }
                    else { UserDefaults.standard.removeObject(forKey: bannerGifStorageKey) }
                }
                if branding.keys.contains("storeImageUrl") {
                    storeImageURL = siteMediaURL(branding["storeImageUrl"])
                    if let storeImageURL { UserDefaults.standard.set(storeImageURL.absoluteString, forKey: storeImageStorageKey) }
                    else { UserDefaults.standard.removeObject(forKey: storeImageStorageKey) }
                }
            }
            if let content = payload["content"] as? [String: Any], content.keys.contains("openingAudioUrl") {
                openingAudioURL = siteMediaURL(content["openingAudioUrl"])
                if let openingAudioURL { UserDefaults.standard.set(openingAudioURL.absoluteString, forKey: openingAudioStorageKey) }
                else { UserDefaults.standard.removeObject(forKey: openingAudioStorageKey) }
            }
        } catch {
            // Conteúdo remoto é opcional: falha no endpoint público não pode bloquear
            // a entrada no app, a licença nem a mídia anteriormente armazenada.
            log("Store content bootstrap indisponível; mantendo mídia em cache.")
        }
    }

    func selectTutorialModule(id: String) {
        guard let module = tutorialModules.first(where: { $0.id == id }) else { return }
        selectedTutorialModuleID = module.id
        tutorial = module.tutorial
    }

    private enum RemoteError: LocalizedError {
        case configuration
        case response(String, code: String?, status: Int)
        case malformed

        var code: String? {
            if case .response(_, let code, _) = self { return code?.lowercased() }
            return nil
        }

        var errorDescription: String? {
            switch self {
            case .configuration:
                return "API do aplicativo não configurada. Defina a origem HTTPS publicada no build do aplicativo."
            case .response(let text, _, _):
                return text
            case .malformed:
                return "Resposta inesperada do servidor. Tente novamente."
            }
        }
    }

    private func send(
        _ path: String,
        method: String = "GET",
        body: [String: Any]? = nil,
        includeMobileCredentials: Bool = true
    ) async throws -> [String: Any] {
        var request = URLRequest(url: try endpoint(path), timeoutInterval: 25)
        request.httpMethod = method
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if includeMobileCredentials { attachMobileCredentials(to: &request) }
        // Não usar x-api-key: uma credencial estática distribuída no app não é segredo.
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw RemoteError.malformed }
        let envelope = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (200..<300).contains(http.statusCode) else {
            let error = envelope["error"] as? [String: Any] ?? envelope
            let message = (error["message"] as? String)
                ?? (envelope["message"] as? String)
                ?? "Falha HTTP \(http.statusCode). Verifique a conexão e tente novamente."
            let code = (error["code"] as? String) ?? (envelope["code"] as? String)
            throw RemoteError.response(message, code: code, status: http.statusCode)
        }
        if (envelope["ok"] as? Bool) == true {
            return envelope["data"] as? [String: Any] ?? [:]
        }
        // Compatibilidade restrita com uma origem antiga, sem mascarar uma
        // resposta oficial malformada como uma licença válida.
        return envelope
    }

    private func isPatchEnabledStatus(_ status: String) -> Bool {
        ["active", "ativo", "enabled", "ok"].contains(status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private func isPatchUpdatingStatus(_ status: String) -> Bool {
        ["updating", "atualizando", "em atualização", "em_atualizacao"].contains(status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private func setLicenseIntegrationPending() {
        licensed = false
        serviceAllowed = false
        effectivePermissions = .denied
        hasServiceResponse = false
        licenseErrorCode = nil
        licenseTier = "basic"
        hasBasicLicense = false
        hasProLicense = false
        basicLicenseExpiresAt = nil
        proLicenseExpiresAt = nil
        licenseExpiresAt = nil
        clearCachedAuthorizationTimestamp()
        gateMessage = nil
    }

    func restoreSavedSession() async {
        setLicenseIntegrationPending()
        guard hasSavedLicenseKey || readKeychain(account: pendingActivationAccount) != nil else {
            isRestoringSession = false
            scheduleRestoreCachePreparationForActivePatches()
            return
        }
        isRestoringSession = true
        defer { isRestoringSession = false }
        do {
            try await finalizePendingActivation()
            let tokens = allActivationTokens
            guard !tokens.isEmpty else { return }
            let payload = try await requestBootstrap(tokens: tokens)
            applyBootstrap(payload)
            errorMessage = nil
            if licensed { scheduleCatalogRefreshIfNeeded() }
        } catch {
            setLicenseIntegrationPending()
            hasServiceResponse = (error as? RemoteError)?.code != nil
            licenseErrorCode = (error as? RemoteError)?.code
            gateMessage = error.localizedDescription
            errorMessage = error.localizedDescription
        }
        scheduleRestoreCachePreparationForActivePatches()
    }

    /// Prepares small/medium backup payloads in the background so a later
    /// deactivation can restore from already-verified memory data. Large files
    /// stay on disk and use the normal integrity-checked restore path.
    private func scheduleRestoreCachePreparation(for receipt: PatchTransactionReceipt) {
        let transactionID = receipt.id
        let projectID = receipt.projectID
        let journalPath = receipt.journalURL.path
        Task.detached(priority: .utility) {
            let detachedReceipt = PatchTransactionReceipt(
                id: transactionID,
                projectID: projectID,
                journalURL: URL(fileURLWithPath: journalPath)
            )
            do {
                let cachedBytes = try DevicePatchService.prepareRestoreCache(receipt: detachedReceipt)
                if cachedBytes > 0 {
                    log("patch: restore cache prepared — \(transactionID.uuidString), \(cachedBytes) bytes")
                }
            } catch {
                // The persistent backups remain authoritative; cache failure
                // must never mark an active patch as failed or block restore.
                log("patch: restore cache skipped — \(transactionID.uuidString): \(error.localizedDescription)")
            }
        }
    }

    private func scheduleRestoreCachePreparationForActivePatches() {
        let active = activePatchRecords.compactMap { patchID, record -> (UUID, UUID, Bool)? in
            guard let transactionID = record.transactionID,
                  record.phase == nil || record.phase == "active" else { return nil }
            let usesLegacyBackup = record.projectID != remoteTransactionID(patchID: patchID)
            return (record.projectID, transactionID, usesLegacyBackup)
        }
        for (projectID, transactionID, usesLegacyBackup) in active {
            Task.detached(priority: .utility) {
                do {
                    let backupRoot = usesLegacyBackup
                        ? try PatchProjectLibrary.backupRootURL()
                        : try DevicePatchService.remoteBackupRootURL()
                    guard let receipt = try DevicePatchService.checkedReceipt(
                        transactionID: transactionID,
                        projectID: projectID,
                        backupRoot: backupRoot
                    ) else { return }
                    let cachedBytes = try DevicePatchService.prepareRestoreCache(receipt: receipt)
                    if cachedBytes > 0 {
                        log("patch: saved restore cache prepared — \(transactionID.uuidString), \(cachedBytes) bytes")
                    }
                } catch {
                    log("patch: saved restore cache skipped — \(transactionID.uuidString): \(error.localizedDescription)")
                }
            }
        }
    }

    /// Checks the saved session on app foreground with a fresh bootstrap.
    func refreshSessionIfDue() async {
        guard hasSavedLicenseKey || readKeychain(account: pendingActivationAccount) != nil,
              !isRestoringSession,
              busyPatchIDs.isEmpty,
              !isUpdatingRemotePackages else { return }
        await refreshAuthorization(force: true)
        guard licensed, serviceAllowed else { return }
        scheduleCatalogRefreshIfNeeded()
    }

    private func scheduleCatalogRefreshIfNeeded(force: Bool = false) {
        guard licensed, serviceAllowed else { return }
        automaticCatalogRefreshTask?.cancel()
        let refreshID = UUID()
        automaticCatalogRefreshID = refreshID
        automaticCatalogRefreshTask = Task { [weak self] in
            guard let self else { return }
            await self.refreshCatalogIfDue(force: force)
            if self.automaticCatalogRefreshID == refreshID {
                self.automaticCatalogRefreshTask = nil
                self.automaticCatalogRefreshID = nil
            }
        }
    }

    private func cancelAutomaticCatalogRefresh() {
        automaticCatalogRefreshID = nil
        automaticCatalogRefreshTask?.cancel()
        automaticCatalogRefreshTask = nil
    }

    private func cancelAutomaticCatalogRefreshAndWait() async {
        let task = automaticCatalogRefreshTask
        automaticCatalogRefreshID = nil
        automaticCatalogRefreshTask = nil
        task?.cancel()
        await task?.value
    }

    /// Refreshes only remote catalog metadata. Package files
    /// remain cached and are downloaded on demand, or in bulk when the user
    /// explicitly requests a package update. This keeps automatic network work
    /// from competing with the injection/restoration engine.
    private func refreshCatalogIfDue(force: Bool = false) async {
        guard licensed, serviceAllowed,
              busyPatchIDs.isEmpty,
              !isUpdatingRemotePackages,
              !catalogRefreshInProgress else { return }
        guard force || Date().timeIntervalSince(lastCatalogRefresh) >= catalogRefreshValidityWindow else { return }
        await refreshCatalog(force: force)
    }

    func activateOrValidate(key: String? = nil) async {
        guard !isLoading else { return }
        isEnteringReplacementKey = false
        isLoading = true
        isRestoringSession = false
        defer { isLoading = false; licenseKey = "" }
        setLicenseIntegrationPending()
        errorMessage = nil
        licenseErrorCode = nil
        let keyValue = (key ?? licenseKey).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyValue.isEmpty else {
            await refreshAuthorization(force: true)
            return
        }
        let existingTokens = allActivationTokens
        do {
            guard !hwid.isEmpty, UUID(uuidString: hwid) != nil else {
                throw RemoteError.response("Não foi possível ler o identificador seguro deste aparelho.", code: "bad_request", status: 400)
            }
            let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
            let requestData = try await licenseRequest("/api/mobile/licenses/activate", body: [
                "key": keyValue, "deviceId": hwid, "appVersion": appVersion
            ])
            guard let response = try? JSONSerialization.jsonObject(with: requestData) as? [String: Any],
                  let token = response["activationToken"] as? String, !token.isEmpty else {
                throw RemoteError.malformed
            }
            try storePendingActivation(token)
            try await finalizePendingActivation()
            let tokens = allActivationTokens
            guard !tokens.isEmpty else { throw RemoteError.malformed }
            let payload = try await requestBootstrap(tokens: tokens)
            applyBootstrap(payload)
            errorMessage = nil
            if licensed { scheduleCatalogRefreshIfNeeded(force: true) }
        } catch {
            let activationFailure = error.localizedDescription
            setLicenseIntegrationPending()
            let remoteError = error as? RemoteError
            licenseErrorCode = remoteError?.code
            hasServiceResponse = remoteError?.code != nil
            gateMessage = activationFailure
            errorMessage = activationFailure
            if !existingTokens.isEmpty {
                do {
                    let existingSession = try await requestBootstrap(tokens: existingTokens)
                    applyBootstrap(existingSession)
                    gateMessage = activationFailure
                    errorMessage = activationFailure
                } catch {
                    setLicenseIntegrationPending()
                    licenseErrorCode = (error as? RemoteError)?.code
                    hasServiceResponse = licenseErrorCode != nil
                    gateMessage = error.localizedDescription
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    func unlink() async {
        isLoading = true
        defer { isLoading = false }
        clearStoredLicense()
        setLicenseIntegrationPending()
        errorMessage = "Os tokens foram removidos deste aparelho. O servidor não oferece desvinculação por este app; uma nova ativação poderá ficar sujeita aos vínculos já existentes."
    }

    private func decodeArray<T: Decodable>(_ type: T.Type, from object: Any?) -> [T] {
        guard let object, JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object) else { return [] }
        if let direct = try? JSONDecoder().decode([T].self, from: data) { return direct }
        for key in ["data", "items", "catalog", "patches", "results"] {
            if let nested = (object as? [String: Any])?[key],
               let nestedData = try? JSONSerialization.data(withJSONObject: nested),
               let decoded = try? JSONDecoder().decode([T].self, from: nestedData) { return decoded }
        }
        return []
    }

    private func decodeObject<T: Decodable>(_ type: T.Type, from object: Any?) -> T? {
        guard let object,
              JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    func refreshCatalog(force: Bool = false) async {
        guard licensed, serviceAllowed, !catalogRefreshInProgress else { return }
        guard force || Date().timeIntervalSince(lastCatalogRefresh) >= catalogRefreshValidityWindow else { return }
        catalogRefreshInProgress = true
        beginSync()
        defer {
            catalogRefreshInProgress = false
            endSync()
        }
        do {
            let catalog = try await send("/api/mobile/catalog")
            guard !Task.isCancelled else { return }
            let categoryRows = catalog["categories"] as? [[String: Any]] ?? []
            struct CategoryMetadata {
                let name: String
                let sortOrder: Int
                let maxActivePatches: Int
            }
            var categoryMetadata: [String: CategoryMetadata] = [:]
            for row in categoryRows {
                let id: String?
                if let stringID = row["id"] as? String {
                    id = stringID
                } else if let numericID = row["id"] as? Int {
                    id = String(numericID)
                } else {
                    id = nil
                }
                guard let id, let name = row["name"] as? String, categoryMetadata[id] == nil else { continue }
                categoryMetadata[id] = CategoryMetadata(
                    name: name,
                    sortOrder: row["order"] as? Int ?? row["sortOrder"] as? Int ?? Int.max,
                    maxActivePatches: max(1, min(10, row["maxActivePatches"] as? Int ?? 1))
                )
            }
            let decoded = decodeArray(RemotePatch.self, from: catalog["patches"] ?? catalog["data"] ?? catalog)
            let remotePatches = decoded.map { patch in
                var value = patch
                if let categoryID = patch.category, let category = categoryMetadata[categoryID] {
                    value.category = category.name
                    value.categorySortOrder = category.sortOrder
                    value.maxActivePatches = category.maxActivePatches
                } else if let categoryID = patch.category,
                          categoryID.range(of: "^[0-9a-fA-F]{32}$", options: .regularExpression) != nil {
                    value.category = nil
                }
                return value
            }
            let embeddedPatches = embeddedRemotePatches()
            // The bundled package is the authoritative local version. If the
            // server contains a record with the same package ID or digest,
            // keep the local metadata and package instead of hiding the
            // manual entry behind the remote catalog entry.
            let embeddedIDs = Set(embeddedPatches.map(\.id))
            let embeddedHashes = Set(embeddedPatches.compactMap { $0.sha256?.lowercased() })
            let remoteOnlyPatches = remotePatches.filter { patch in
                !embeddedIDs.contains(patch.id)
                    && !(patch.sha256.map { embeddedHashes.contains($0.lowercased()) } ?? false)
            }
            patches = remoteOnlyPatches + embeddedPatches
            for patch in patches {
                guard var record = activePatchRecords[patch.id] else { continue }
                record.name = patch.name
                record.category = patch.category ?? record.category
                record.version = patch.version ?? record.version
                record.risk = patch.risk
                activePatchRecords[patch.id] = record
            }
            if let cached = downloadedPackageCache,
               patches.first(where: { $0.id == cached.patchID })?.sha256?.lowercased() != cached.sha256 {
                downloadedPackageCache = nil
            }
            if let cached = preparedProjectCache,
               patches.first(where: { $0.id == cached.patchID })?.sha256?.lowercased() != cached.sha256 {
                preparedProjectCache = nil
            }
            persistActivePatchRecords()
            let savedAt = Date()
            let cache = CachedRemoteCatalog(patches: remoteOnlyPatches, savedAt: savedAt)
            if let encoded = try? JSONEncoder().encode(cache) {
                UserDefaults.standard.set(encoded, forKey: catalogCacheStorageKey)
            }
            lastCatalogRefresh = savedAt
            lastCatalogSync = savedAt
            remoteContentIsAvailable = true
            errorMessage = nil
        } catch {
            if Task.isCancelled { return }
            if patches.isEmpty {
                patches = embeddedRemotePatches()
            }
            errorMessage = error.localizedDescription
        }
    }

    func updatePackagesFromUserRequest() async {
        guard !isUpdatingRemotePackages, busyPatchIDs.isEmpty else {
            return
        }
        await cancelAutomaticCatalogRefreshAndWait()
        guard !catalogRefreshInProgress else { return }
        guard await refreshPatchAuthorization(), licensed, serviceAllowed else { return }
        isUpdatingRemotePackages = true
        defer {
            isUpdatingRemotePackages = false
            scheduleCatalogRefreshIfNeeded()
        }
        errorMessage = nil
        await refreshCatalog(force: true)
        guard errorMessage == nil else {
            // Keep package refresh quiet in the UI; other catalog operations
            // can still report their own errors through errorMessage.
            errorMessage = nil
            return
        }
        remoteContentIsAvailable = true
        let embeddedIDs = Set(embeddedRemotePatches().map(\.id))
        var candidates: [RemotePatch] = []
        for patch in patches where !embeddedIDs.contains(patch.id) && permissionDenial(for: patch) == nil {
            guard let hash = patch.sha256?.lowercased(), hash.count == 64 else {
                return
            }
            if await loadPersistedPackage(patchID: patch.id, sha256: hash) == nil {
                candidates.append(patch)
            }
        }
        guard !candidates.isEmpty else {
            return
        }
        for patch in candidates {
            do {
                _ = try await downloadPackage(for: patch) { _ in }
            } catch {
                return
            }
        }
    }

    func isPatchActive(_ id: String) -> Bool { activePatchIDs.contains(id) }
    func isPatchBusy(_ id: String) -> Bool { busyPatchIDs.contains(id) }

    func activePatchConflict(for patch: RemotePatch) -> String? {
        activePatchConflicts(for: patch).first
    }

    func activePatchConflicts(for patch: RemotePatch) -> [String] {
        let category = normalizedPatchCategory(patch.category)
        let activeNames = activePatchRecords
            .filter { $0.key != patch.id && normalizedPatchCategory($0.value.category) == category }
            .map { $0.value.name }
        return activeNames.count >= max(1, patch.maxActivePatches) ? activeNames : []
    }

    func activePatchLimit(for patch: RemotePatch) -> Int {
        max(1, patch.maxActivePatches)
    }

    private func normalizedPatchCategory(_ category: String?) -> String {
        let value = (category ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return value.isEmpty ? "__sem_categoria__" : value
    }

    func discardPendingPackage(for patchID: String) {
        pendingPackageData.removeValue(forKey: patchID)
    }

    private func beginSync() {
        syncOperationCount += 1
        isSyncing = true
    }

    private func endSync() {
        syncOperationCount = max(0, syncOperationCount - 1)
        isSyncing = syncOperationCount > 0
    }

    private func persistActivePatchRecords() {
        activePatchIDs = Set(activePatchRecords.keys)
        guard let data = try? JSONEncoder().encode(activePatchRecords) else { return }
        UserDefaults.standard.set(data, forKey: activePatchStorageKey)
    }

    private func packageIDIsSafe(_ id: String) -> Bool {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
        return !id.isEmpty && id.unicodeScalars.allSatisfy({ allowed.contains($0) })
    }

    private func packageCacheDirectoryURL() -> URL? {
        guard let root = try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) else { return nil }
        let directory = root.appendingPathComponent(packageCacheDirectoryName, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func packageCacheURL(patchID: String, sha256: String) -> URL? {
        let hashCharacters = CharacterSet(charactersIn: "0123456789abcdef")
        guard packageIDIsSafe(patchID),
              sha256.count == 64,
              sha256.unicodeScalars.allSatisfy({ hashCharacters.contains($0) }),
              let directory = packageCacheDirectoryURL() else { return nil }
        return directory.appendingPathComponent("\(patchID)-\(sha256).package", isDirectory: false)
    }

    // Persist only decoded, non-password-protected projects. The cache key is
    // the package SHA-256, and every restored project is validated again before
    // it can reach the native patch transaction.
    private func preparedProjectCacheURL(patchID: String, sha256: String) -> URL? {
        let hashCharacters = CharacterSet(charactersIn: "0123456789abcdef")
        guard packageIDIsSafe(patchID), sha256.count == 64,
              sha256.unicodeScalars.allSatisfy({ hashCharacters.contains($0) }),
              let directory = packageCacheDirectoryURL() else { return nil }
        return directory.appendingPathComponent("\(patchID)-\(sha256).prepared.json", isDirectory: false)
    }

    private func loadPersistedPreparedProject(patchID: String, sha256: String) async -> PatchProject? {
        guard let url = preparedProjectCacheURL(patchID: patchID, sha256: sha256) else { return nil }
        let project = await Task.detached(priority: .userInitiated) {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let size = attributes[.size] as? NSNumber,
                  size.intValue > 0, size.intValue <= 50 * 1_024 * 1_024,
                  let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
                  let decoded = try? JSONDecoder().decode(PatchProject.self, from: data) else { return nil as PatchProject? }
            do {
                try PatchPackageCodec.validate(decoded)
                guard !decoded.rules.isEmpty || !decoded.directories.isEmpty else { return nil }
                return decoded
            } catch {
                return nil
            }
        }.value
        if let project {
            preparedProjectCache = (patchID, sha256, project)
            return project
        }
        try? FileManager.default.removeItem(at: url)
        return nil
    }

    private func persistPreparedProject(_ project: PatchProject, patchID: String, sha256: String) async {
        guard let url = preparedProjectCacheURL(patchID: patchID, sha256: sha256),
              let data = try? JSONEncoder().encode(project),
              !data.isEmpty, data.count <= 50 * 1_024 * 1_024 else { return }
        _ = await Task.detached(priority: .utility) {
            try? data.write(to: url, options: .atomic)
        }.value
    }

    private func loadPersistedPackage(patchID: String, sha256: String) async -> Data? {
        guard let url = packageCacheURL(patchID: patchID, sha256: sha256) else { return nil }
        let data = await Task.detached(priority: .userInitiated) {
            try? Data(contentsOf: url, options: [.mappedIfSafe])
        }.value
        guard let data, !data.isEmpty, data.count <= 25 * 1_024 * 1_024 else { return nil }
        let actual = await sha256HexOffMainActor(data)
        guard actual == sha256 else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        downloadedPackageCache = (patchID: patchID, sha256: sha256, data: data)
        return data
    }

    private func persistPackage(_ data: Data, patchID: String, sha256: String) async {
        guard let url = packageCacheURL(patchID: patchID, sha256: sha256) else { return }
        _ = await Task.detached(priority: .utility) {
            try? data.write(to: url, options: .atomic)
        }.value
    }

    // Hashing a large .3105/.3106 package can take noticeable time on older
    // devices. Keep the exact integrity check, but never perform the CPU-heavy
    // digest while the @MainActor is driving the SwiftUI operation overlay.
    private nonisolated static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func sha256HexOffMainActor(_ data: Data) async -> String {
        await Task.detached(priority: .userInitiated) {
            Self.sha256Hex(data)
        }.value
    }

    private struct EmbeddedPatchManifest: Decodable {
        let version: Int
        let patches: [EmbeddedPatchRecord]
    }

    private struct EmbeddedPatchRecord: Decodable {
        let displayName: String
        let fileName: String
        let packageID: UUID
        let schemaVersion: Int
        let category: String?
        let module: String?
        let previewImageFileName: String?
        let thumbnailFileName: String?
        let activationPercent: Int?
        let sha256: String
    }

    /// Xcode can preserve `EmbeddedPatches/` when the folder is copied as a
    /// resource, or flatten individually registered resources at the bundle
    /// root. Resolve both layouts so the local catalog is not lost only
    /// because the Copy Bundle Resources layout changed.
    private func embeddedBundleResourceURL(fileName: String, subdirectory: String = "EmbeddedPatches") -> URL? {
        let path = fileName as NSString
        let baseName = path.deletingPathExtension
        let fileExtension = path.pathExtension
        return Bundle.main.url(
            forResource: baseName,
            withExtension: fileExtension,
            subdirectory: subdirectory
        ) ?? Bundle.main.url(
            forResource: baseName,
            withExtension: fileExtension
        ) ?? Bundle.main.urls(
            forResourcesWithExtension: fileExtension,
            subdirectory: nil
        )?.first(where: { $0.lastPathComponent == fileName }) ??
        Bundle.main.resourceURL.flatMap { root in
            FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])?
                .compactMap { $0 as? URL }
                .first(where: { $0.lastPathComponent == fileName })
        }
    }

    private func embeddedManifest() -> EmbeddedPatchManifest? {
        let manifestURL = embeddedBundleResourceURL(fileName: "manifest.json")
        guard let manifestURL,
        let manifestData = try? Data(contentsOf: manifestURL) else { return nil }
        return try? JSONDecoder().decode(EmbeddedPatchManifest.self, from: manifestData)
    }

    private func embeddedRemotePatches() -> [RemotePatch] {
        guard let manifest = embeddedManifest(), manifest.version == 1 else { return [] }
        return manifest.patches.map { record in
            RemotePatch(
                id: record.packageID.uuidString,
                name: record.displayName,
                category: record.category ?? "HS",
                module: record.module,
                previewImageURL: [record.previewImageFileName, record.thumbnailFileName]
                    .compactMap { $0 }
                    .first(where: { !$0.isEmpty })
                    .flatMap { embeddedBundleResourceURL(fileName: $0) },
                categorySortOrder: 0,
                version: "embedded-v\(record.schemaVersion)",
                status: "ativo",
                risk: false,
                activationPercent: record.activationPercent.map { min(100, max(0, $0)) } ?? 40,
                sha256: record.sha256.lowercased()
            )
        }
    }

    private func loadEmbeddedPackage(for patch: RemotePatch, expectedHash: String) async -> Data? {
        guard let manifest = embeddedManifest(),
              manifest.version == 1,
              let packageID = UUID(uuidString: patch.id) else { return nil }

        guard let record = manifest.patches.first(where: {
                  $0.packageID == packageID && $0.sha256.lowercased() == expectedHash
              }),
              let fileURL = embeddedBundleResourceURL(fileName: record.fileName) else { return nil }

        // Embedded packages can be large. Read them away from the main actor,
        // where the toggle animation and status updates are rendered.
        let data = await Task.detached(priority: .userInitiated) {
            try? Data(contentsOf: fileURL, options: [.mappedIfSafe])
        }.value
        guard let data, !data.isEmpty, data.count <= 25 * 1_024 * 1_024 else { return nil }

        let actualHash = await sha256HexOffMainActor(data)
        guard actualHash == record.sha256.lowercased() else { return nil }
        guard let summary = try? await Task.detached(priority: .userInitiated, operation: {
            try PatchPackageCodec.inspect(data)
        }).value,
        summary.packageID == record.packageID,
        summary.schemaVersion == record.schemaVersion else { return nil }
        return data
    }

    private func downloadPackage(
        for patch: RemotePatch,
        progress: (@MainActor (String) -> Void)? = nil
    ) async throws -> Data {
        guard baseURL != nil, packageIDIsSafe(patch.id) else {
            throw RemoteError.response("Identificador do patch inválido.", code: nil, status: 400)
        }
        if let denial = permissionDenial(for: patch) {
            throw RemoteError.response(denial, code: nil, status: 403)
        }
        guard let expectedHash = patch.sha256?.lowercased(), expectedHash.count == 64 else {
            throw RemoteError.response("O catálogo não forneceu um SHA-256 válido.", code: nil, status: 422)
        }
        if let cached = downloadedPackageCache,
           cached.patchID == patch.id,
           !expectedHash.isEmpty,
           cached.sha256 == expectedHash {
            return cached.data
        }
        if let embedded = await loadEmbeddedPackage(for: patch, expectedHash: expectedHash) {
            downloadedPackageCache = (patchID: patch.id, sha256: expectedHash, data: embedded)
            return embedded
        }
        if let persisted = await loadPersistedPackage(patchID: patch.id, sha256: expectedHash) {
            return persisted
        }
        // O endpoint de arquivo continua validando licença/plano antes de entregar bytes.
        var request = URLRequest(
            url: try endpoint("/api/mobile/patches/\(patch.id)/file"),
            timeoutInterval: 90
        )
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        attachMobileCredentials(to: &request)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            let http = response as? HTTPURLResponse
            let status = http?.statusCode ?? 0
            let reason: String
            switch status {
            case 401, 403:
                reason = "O servidor recusou o acesso. Confira a licença e as permissões do pacote no painel."
            case 404:
                reason = "O arquivo não foi encontrado. Confira se ele foi enviado e publicado no painel."
            case 429:
                reason = "O servidor recebeu muitas solicitações. Aguarde um pouco e tente novamente."
            case 500...599:
                reason = "O servidor apresentou um erro. Confira o painel ou os registros do servidor."
            case 0:
                reason = "Não houve resposta HTTP. Confira a conexão e tente novamente."
            default:
                reason = "Confira a configuração do pacote no painel."
            }
            throw RemoteError.response(
                "HTTP \(status): \(reason)",
                code: nil,
                status: status
            )
        }
        guard !data.isEmpty, data.count <= 25 * 1_024 * 1_024 else {
            throw RemoteError.response("Arquivo vazio ou maior que o limite compatível de 25 MiB.", code: nil, status: 413)
        }
        progress?("Validando integridade")
        let actual = await sha256HexOffMainActor(data)
        guard actual == expectedHash else {
            throw RemoteError.response("A verificação SHA-256 do pacote falhou. O patch não foi aplicado.", code: nil, status: 422)
        }
        downloadedPackageCache = (patchID: patch.id, sha256: expectedHash, data: data)
        await persistPackage(data, patchID: patch.id, sha256: expectedHash)
        return data
    }

    private func patchRequiresPro(_ patch: RemotePatch) -> Bool {
        let module = patch.module?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let category = patch.category?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let name = patch.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let searchable = [name, category, module].joined(separator: " ")
        if searchable.contains("lobby") {
            return true
        }
        if patchRequiresActivation40(patch) || patchRequiresVisualMira(patch) { return false }
        if patch.premiumOnly { return true }
        if let tier = patch.requiredTier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           ["pro", "premium", "owner", "admin"].contains(tier) { return true }
        return false
    }

    private func patchIsVisual(_ patch: RemotePatch) -> Bool {
        let module = patch.module?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let category = patch.category?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let name = patch.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ["visual", "visuais", "skin", "skins"].contains(module)
            || category.contains("visual") || category.contains("skin")
            || name.contains("visual") || name.contains("skin")
    }

    private func patchRequiresVisualMira(_ patch: RemotePatch) -> Bool {
        let module = patch.module?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let category = patch.category?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let name = patch.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let searchable = [module, category, name].joined(separator: " ")
        return patchIsVisual(patch)
            || ["mira", "injector", "injetor"].contains(module)
            || searchable.contains("mira") || searchable.contains(" hs ")
            || searchable.hasPrefix("hs ")
    }

    private func patchRequiresActivation40(_ patch: RemotePatch) -> Bool {
        let searchable = [patch.name, patch.category ?? "", patch.module ?? ""]
            .joined(separator: " ").lowercased()
        return searchable.contains("40%")
            || (searchable.contains("40") && (searchable.contains("ativ") || searchable.contains("ativação")))
    }

    func permissionDenialMessage(for patch: RemotePatch) -> String? {
        permissionDenial(for: patch)
    }

    private func permissionDenial(for patch: RemotePatch) -> String? {
        guard effectivePermissions.appAccess else { return "O servidor não autorizou o acesso ao aplicativo." }
        if patchRequiresPro(patch) {
            guard effectivePermissions.pro || effectivePermissions.proFiles
                    || effectivePermissions.lobby || effectivePermissions.allResources else {
                if [patch.name, patch.category ?? "", patch.module ?? ""].joined(separator: " ").localizedCaseInsensitiveContains("lobby") {
                    return "Plano BASIC: adicione uma chave PRO para ativar o Lobby."
                }
                return "Este recurso não está liberado no plano BASIC. Adicione uma chave PRO."
            }
        } else if patchRequiresActivation40(patch) {
            // O método 40% faz parte do acesso normal BASIC; não exige chave adicional.
            return nil
        } else if patchRequiresVisualMira(patch) {
            guard effectivePermissions.visualMira || effectivePermissions.allResources || hasProAccess else {
                return "A licença atual não inclui os módulos Visual/Mira."
            }
        } else {
            guard effectivePermissions.basic || effectivePermissions.basicFiles
                    || effectivePermissions.allResources || hasProAccess else {
                return "A licença atual não inclui arquivos Basic."
            }
        }
        return nil
    }

    func setPatchEnabled(
        _ patch: RemotePatch,
        enabled: Bool,
        password: String? = nil,
        riskConfirmed: Bool = false,
        allowChangedTargets: Bool = false,
        progress: (@MainActor (RemotePatchToggleProgress) -> Void)? = nil
    ) async -> RemotePatchToggleResult {
        guard busyPatchIDs.isEmpty, !isUpdatingRemotePackages else {
            return .failed("Aguarde a operação de patch em andamento terminar.")
        }
        cancelAutomaticCatalogRefresh()
        busyPatchIDs.insert(patch.id)
        defer {
            busyPatchIDs.remove(patch.id)
            scheduleCatalogRefreshIfNeeded()
        }

        if enabled {
            guard let candidatePatch = patches.first(where: { $0.id == patch.id }) else {
                return .failed("Este patch não está mais publicado no catálogo.")
            }
            guard isPatchEnabledStatus(candidatePatch.status) else {
                let message = isPatchUpdatingStatus(candidatePatch.status)
                    ? "Este patch está sendo atualizado e não pode ser ativado agora."
                    : "Este patch está desativado no painel."
                return .failed(message)
            }
            if candidatePatch.risk && !riskConfirmed { return .requiresRiskConfirmation }
            if isPatchActive(candidatePatch.id) { return .completed }
            if let conflict = activePatchConflict(for: candidatePatch) {
                return .failed("Já existe um patch ativo nesta categoria: \(conflict). Desative-o antes de ativar outro.")
            }

            // Reuse pending package bytes locally; no authorization request runs on this toggle path.
            let pendingData = pendingPackageData[candidatePatch.id]
            guard licensed, serviceAllowed else {
                return .failed(errorMessage ?? "O acesso não está autorizado.")
            }
            if let denial = permissionDenial(for: candidatePatch) {
                return .failed(denial)
            }
            let packageDownloadTask: Task<Data, Error>? = pendingData == nil
                ? Task { try await self.downloadPackage(for: candidatePatch) }
                : nil
            defer { packageDownloadTask?.cancel() }
            guard let currentPatch = patches.first(where: { $0.id == patch.id }) else {
                return .failed("Este patch não está mais publicado no catálogo.")
            }
            guard isPatchEnabledStatus(currentPatch.status) else {
                let message = isPatchUpdatingStatus(currentPatch.status)
                    ? "Este patch está sendo atualizado e não pode ser ativado agora."
                    : "Este patch está desativado no painel."
                return .failed(message)
            }
            guard currentPatch.sha256?.lowercased() == candidatePatch.sha256?.lowercased() else {
                return .failed("O pacote foi atualizado durante a verificação. Atualize o catálogo e tente novamente.")
            }
            if currentPatch.risk && !riskConfirmed { return .requiresRiskConfirmation }
            if isPatchActive(currentPatch.id) { return .completed }
            if let conflict = activePatchConflict(for: currentPatch) {
                return .failed("Já existe um patch ativo nesta categoria: \(conflict). Desative-o antes de ativar outro.")
            }
            if pendingData == nil { progress?(.downloadingPackage) }
            do {
                let data: Data
                if let pendingData {
                    data = pendingData
                } else if let packageDownloadTask {
                    data = try await packageDownloadTask.value
                } else {
                    return .failed("Não foi possível iniciar o download do pacote.")
                }
                progress?(.verifyingPackage)
                guard let expectedHash = currentPatch.sha256?.lowercased(), !expectedHash.isEmpty else {
                    pendingPackageData.removeValue(forKey: currentPatch.id)
                    return .failed("O catálogo não forneceu o SHA-256; o pacote não será aplicado.")
                }
                // Fresh downloads were already SHA-256 checked by downloadPackage.
                // Password retries reuse cached bytes, so re-check those against the current catalog hash.
                if pendingData != nil {
                    let actualHash = await sha256HexOffMainActor(data)
                    guard actualHash == expectedHash else {
                        pendingPackageData.removeValue(forKey: currentPatch.id)
                        return .failed("O pacote foi alterado desde o download. Atualize o catálogo e tente novamente.")
                    }
                }
                progress?(.preparingPatch)
                let project: PatchProject
                if pendingData == nil, password == nil,
                   let cached = preparedProjectCache,
                   cached.patchID == currentPatch.id,
                   cached.sha256 == expectedHash {
                    project = cached.project
                } else if pendingData == nil, password == nil,
                          let persisted = await loadPersistedPreparedProject(
                            patchID: currentPatch.id,
                            sha256: expectedHash
                          ) {
                    // Reuse the already-decoded project after app relaunch.
                    // Its source package was SHA-256 verified and the project
                    // is structurally validated again when loaded.
                    project = persisted
                } else {
                    let summary = try await Task.detached(priority: .userInitiated) {
                        try PatchPackageCodec.inspect(data)
                    }.value
                    if summary.isPasswordProtected && password == nil {
                        pendingPackageData[currentPatch.id] = data
                        return .requiresPassword
                    }
                    project = try await Task.detached(priority: .userInitiated) {
                        let decoded = try PatchPackageCodec.decode(data, password: password)
                        try PatchPackageCodec.validate(decoded.project)
                        guard !decoded.project.rules.isEmpty || !decoded.project.directories.isEmpty else {
                            throw PatchPackageError.invalidProject
                        }
                        return decoded.project
                    }.value
                    if password == nil && !summary.isPasswordProtected {
                        preparedProjectCache = (currentPatch.id, expectedHash, project)
                        await persistPreparedProject(project, patchID: currentPatch.id, sha256: expectedHash)
                    }
                }
                let transactionProject = remoteTransactionProject(project, patchID: currentPatch.id)
                if let conflict = activePatchRecords.first(where: {
                    $0.key != currentPatch.id && $0.value.projectID == transactionProject.id
                }) {
                    return .failed("Este projeto já está vinculado ao patch ativo ‘\(conflict.value.name)’. Desative esse toggle primeiro.")
                }
                let record = ActiveRemotePatchRecord(
                    projectID: transactionProject.id,
                    name: currentPatch.name,
                    category: currentPatch.category,
                    module: currentPatch.module,
                    version: currentPatch.version,
                    risk: currentPatch.risk,
                    installedAt: Date(),
                    phase: "applying"
                )
                // Persist the mapping before the native transaction so a process interruption
                // can still recover a prepared/applied journal on the next launch.
                activePatchRecords[currentPatch.id] = record
                persistActivePatchRecords()
                do {
                    progress?(.applyingPatch)
                    let receipt = try await Task.detached(priority: .userInitiated) {
                        try DevicePatchService.apply(
                            project: transactionProject,
                            backupRoot: DevicePatchService.remoteBackupRootURL()
                        )
                    }.value
                    var activeRecord = record
                    activeRecord.phase = "active"
                    activeRecord.transactionID = receipt.id
                    activePatchRecords[currentPatch.id] = activeRecord
                    persistActivePatchRecords()
                    scheduleRestoreCachePreparation(for: receipt)
                } catch {
                    let applyError = error
                    do {
                        let residualReceipt = try await Task.detached(priority: .userInitiated) {
                            try DevicePatchService.checkedLatestReceipt(
                                projectID: transactionProject.id,
                                backupRoot: DevicePatchService.remoteBackupRootURL()
                            )
                        }.value
                        if residualReceipt == nil {
                            activePatchRecords.removeValue(forKey: currentPatch.id)
                        } else {
                            var recoverableRecord = record
                            recoverableRecord.phase = "active"
                            recoverableRecord.transactionID = residualReceipt?.id
                            activePatchRecords[currentPatch.id] = recoverableRecord
                        }
                    } catch {
                        // Keep the applying record if we cannot prove that no journal exists.
                    }
                    persistActivePatchRecords()
                    throw applyError
                }
                pendingPackageData.removeValue(forKey: currentPatch.id)
                return .completed
            } catch {
                pendingPackageData.removeValue(forKey: currentPatch.id)
                return .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            }
        }
        guard var record = activePatchRecords[patch.id] else { return .completed }
        do {
            progress?(.checkingBackup)
            let usesLegacyRemoteBackup = record.projectID != remoteTransactionID(patchID: patch.id)
            let latestReceipt = try await Task.detached(priority: .userInitiated) {
                let root = usesLegacyRemoteBackup
                    ? try PatchProjectLibrary.backupRootURL()
                    : try DevicePatchService.remoteBackupRootURL()
                if let transactionID = record.transactionID {
                    return try DevicePatchService.checkedReceipt(
                        transactionID: transactionID,
                        projectID: record.projectID,
                        backupRoot: root
                    )
                }
                return try DevicePatchService.checkedLatestReceipt(projectID: record.projectID, backupRoot: root)
            }.value
            guard let receipt = latestReceipt else {
                if record.phase == "applying" {
                    activePatchRecords.removeValue(forKey: patch.id)
                    persistActivePatchRecords()
                    return .completed
                }
                return .failed("O journal de restauração não está disponível. O patch foi mantido na lista para recuperação; tente novamente ou confira o armazenamento local.")
            }
            if record.transactionID == nil {
                record.transactionID = receipt.id
                activePatchRecords[patch.id] = record
                persistActivePatchRecords()
            }
            progress?(.restoringFiles)
            try await Task.detached(priority: .userInitiated) {
                try DevicePatchService.restore(
                    receipt: receipt,
                    checkCurrentTargets: false,
                    verifyBackupIntegrity: true
                )
            }.value
            activePatchRecords.removeValue(forKey: patch.id)
            persistActivePatchRecords()
            return .completed
        } catch {
            return .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }
    private func remoteTransactionProject(_ project: PatchProject, patchID: String) -> PatchProject {
        PatchProject(
            id: remoteTransactionID(patchID: patchID),
            name: project.name,
            author: project.author,
            isPrivate: project.isPrivate,
            createdAt: project.createdAt,
            updatedAt: project.updatedAt,
            bundleIdentifiers: project.bundleIdentifiers,
            directories: project.directories,
            rules: project.rules
        )
    }

    private func remoteTransactionID(patchID: String) -> UUID {
        let digest = Array(SHA256.hash(data: Data("3106.remote.patch.\(patchID)".utf8)).prefix(16))
        let bytes = digest.enumerated().map { index, byte -> UInt8 in
            if index == 6 { return (byte & 0x0f) | 0x50 }
            if index == 8 { return (byte & 0x3f) | 0x80 }
            return byte
        }
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    private func refreshPatchAuthorization() async -> Bool {
        guard !allActivationTokens.isEmpty else {
            setLicenseIntegrationPending()
            errorMessage = "Ative uma licença para continuar."
            return false
        }
        do {
            let payload = try await requestBootstrap(tokens: allActivationTokens)
            applyBootstrap(payload)
            errorMessage = nil
            return payload.effectivePermissions.appAccess
        } catch {
            setLicenseIntegrationPending()
            licenseErrorCode = (error as? RemoteError)?.code
            hasServiceResponse = licenseErrorCode != nil
            gateMessage = error.localizedDescription
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func refreshAuthorization(force: Bool = false) async {
        if readKeychain(account: pendingActivationAccount) != nil {
            do { try await finalizePendingActivation() }
            catch {
                // An already-saved token for another plan may still be valid.
                // Keep the pending token for a later retry and fail closed now.
                errorMessage = error.localizedDescription
            }
        }
        guard !allActivationTokens.isEmpty else {
            setLicenseIntegrationPending()
            return
        }
        do {
            let payload = try await requestBootstrap(tokens: allActivationTokens)
            applyBootstrap(payload)
            errorMessage = nil
        } catch {
            setLicenseIntegrationPending()
            licenseErrorCode = (error as? RemoteError)?.code
            hasServiceResponse = licenseErrorCode != nil
            gateMessage = error.localizedDescription
            errorMessage = error.localizedDescription
        }
    }

    func refreshSessionNow() async {
        beginSync()
        defer { endSync() }
        await refreshAuthorization(force: true)
    }

}
