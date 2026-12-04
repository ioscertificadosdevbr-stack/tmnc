#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONTENT="$ROOT/ThreeOneOSSix/ContentView.swift"
REMOTE="$ROOT/ThreeOneOSSix/helpers/RemoteIntegration.swift"
CONFIG="$ROOT/ThreeOneOSSix/helpers/DevWillTechLicenseConfiguration.swift"
PROJECT="$ROOT/ThreeOneOSSix.xcodeproj/project.pbxproj"
PLIST="$ROOT/ThreeOneOSSix/Info.plist"

# Existing UI behavior outside licensing remains intact.
grep -Fq 'DevWillTechSearchField(text: $miraSearchText, prompt: "Pesquisar")' "$CONTENT"
grep -Fq 'sortedPatches.filter { !isVisualPatch($0) && matchesSearch($0, query: miraSearchText) }' "$CONTENT"
grep -Fq 'DevWillTechSearchField(text: $visualSearchText, prompt: "Pesquisar")' "$CONTENT"
grep -Fq 'Text("PESQUISAR")' "$CONTENT"
grep -Fq 'private var licenseInfo: some View' "$CONTENT"
grep -Fq 'title: "LICENÇA E PLANO"' "$CONTENT"
grep -Fq 'Validade independente por plano' "$CONTENT"
grep -Fq 'planLicenseSummary(active: remoteIntegration.hasBasicLicense' "$CONTENT"
grep -Fq 'planLicenseSummary(active: remoteIntegration.hasProLicense' "$CONTENT"
grep -Fq 'title: "Tempo BASIC"' "$CONTENT"
grep -Fq 'title: "Tempo PRO"' "$CONTENT"
grep -Fq 'remoteIntegration.maskedLicenseKey' "$CONTENT"
grep -Fq 'Ativa somente neste aparelho' "$CONTENT"
grep -Fq 'iosCompatibilityInfo' "$CONTENT"
if grep -Fq 'Desvincular dispositivo' "$CONTENT" || grep -Fq 'showUnlinkConfirmation' "$CONTENT"; then
  echo 'FAIL: a ação de desvincular dispositivo continua exposta no app' >&2
  exit 1
fi
python3 - "$CONTENT" <<'PY'
import sys
text = open(sys.argv[1], encoding='utf-8').read()
info = text.split('private var licenseInfo: some View {', 1)[1].split('private func infoCard', 1)[0]
assert info.index('title: "ADICIONAR LICENÇA"') < info.index('title: "LICENÇA E PLANO"')
PY
if grep -Eq 'Comunidade no Discord|discordURL|DiscordGlyph|DiscordControllerShape|legacyAnnouncementsView|RemoteAnnouncement|Suporte e novidades|/api/mobile/announcements' "$CONTENT" "$REMOTE"; then
  echo 'FAIL: suporte/novidades e seus links ainda existem no app' >&2
  exit 1
fi
grep -Fq 'YouTubeEmbedView(url: youtubeURL)' "$CONTENT"
if grep -Eq 'ProLicenseSheet|Text\("Validar licença PRO"\)' "$CONTENT"; then echo "FAIL: old PRO activation UI remains" >&2; exit 1; fi

# Official license API configuration and exact routes.
grep -Fq 'static let isImplemented = true' "$CONFIG"
grep -Fq 'https://devwill-wzlc7f5b.manus.space' "$CONFIG"
grep -Fq '"/api/mobile/licenses/activate"' "$REMOTE"
grep -Fq '"/api/mobile/bootstrap"' "$REMOTE"
grep -Fq '"key": keyValue, "deviceId": hwid, "appVersion": appVersion' "$REMOTE"
grep -Fq '"activationTokens": tokens' "$REMOTE"
grep -Fq 'effectivePermissions.appAccess' "$REMOTE"
grep -Fq 'effectivePermissions.proFiles' "$REMOTE"
grep -Fq 'effectivePermissions.basicFiles' "$REMOTE"
grep -Fq 'basicLicenseExpiresAt = basicLicenses' "$REMOTE"
grep -Fq 'proLicenseExpiresAt = proLicenses' "$REMOTE"
grep -Fq '"active", "expired", "revoked", "disabled"' "$REMOTE"
grep -Fq 'else if patchRequiresActivation40(patch)' "$REMOTE"
grep -Fq 'O método 40% faz parte do acesso normal BASIC; não exige chave adicional.' "$REMOTE"
if grep -Fq 'A licença atual não inclui o método de ativação 40%.' "$REMOTE"; then
  echo 'FAIL: método 40% ainda exige permissão/chave adicional' >&2
  exit 1
fi
grep -Fq 'if searchable.contains("lobby")' "$REMOTE"
grep -Fq 'Plano BASIC: adicione uma chave PRO para ativar o Lobby.' "$REMOTE"
grep -Fq 'kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly' "$REMOTE"
grep -Fq 'activationTokens.\(rawValue.lowercased())' "$CONFIG"
grep -Fq 'var hasProAccess: Bool { effectivePermissions.hasProFeatures }' "$REMOTE"
grep -Fq 'if patchRequiresActivation40(patch) || patchRequiresVisualMira(patch) { return false }' "$REMOTE"
if grep -Fq 'licenseTier.lowercased()' "$REMOTE"; then echo 'FAIL: local licenseTier grants access' >&2; exit 1; fi

# License validation remains on its existing API; public store content is fetched separately.
if grep -Eq '/api/license/(activate|validate|status|unlink-device)|func checkBootstrap|func isLicenseValid' "$REMOTE"; then
  echo 'FAIL: legacy license integration reference remains in RemoteIntegration.swift' >&2
  exit 1
fi
grep -Fq '"/api/app/bootstrap"' "$REMOTE"
grep -Fq 'func refreshStoreContentFromSite() async' "$REMOTE"
grep -Fq 'includeMobileCredentials: false' "$REMOTE"
grep -Fq 'tm-store-version' "$REMOTE"
grep -Fq 'remoteIntegration.refreshStoreContentFromSite()' "$CONTENT"
grep -Fq 'send("/api/mobile/catalog")' "$REMOTE"
grep -Fq 'endpoint("/api/mobile/patches/\(patch.id)/file")' "$REMOTE"
grep -Fq 'DEVWILLTECH_API_BASE_URL = "https://devwill-wzlc7f5b.manus.space"' "$PROJECT"
if grep -Fq 'deleteKeychain(account: mobileTokenAccount)' "$REMOTE"; then echo 'FAIL: independent legacy API token is deleted by license migration' >&2; exit 1; fi

# Authorization and permission checks guard package operations in the current V5 flow.
# Catalog refresh explicitly bootstraps; patch activation checks the current authorized
# session and module permissions before starting local/remote package retrieval.
grep -Fq 'guard await refreshPatchAuthorization(), licensed, serviceAllowed else { return }' "$REMOTE"
grep -Fq 'guard licensed, serviceAllowed else' "$REMOTE"
grep -Fq 'if let denial = permissionDenial(for: candidatePatch)' "$REMOTE"
grep -Fq 'if let denial = permissionDenial(for: patch)' "$REMOTE"
grep -Fq 'if let embedded = await loadEmbeddedPackage(for: patch, expectedHash: expectedHash)' "$REMOTE"
grep -Fq 'endpoint("/api/mobile/patches/\(patch.id)/file")' "$REMOTE"
grep -Fq 'return false' "$REMOTE"
grep -Fq 'try DevicePatchService.restore(' "$REMOTE"

# Remote images feed the existing UI slots; the Info.plist still points only to the old API base setting.
grep -Fq 'bannerGifURL = secureHTTPSURL(payload.content.bannerGifUrl)' "$REMOTE"
grep -Fq 'storeImageURL = secureHTTPSURL(payload.content.iconUrl)' "$REMOTE"
grep -Fq 'openingAudioURL = secureHTTPSURL(payload.content.openingAudioUrl)' "$REMOTE"
grep -Fq 'bannerGifVersion = payload.content.bannerGifVersion' "$REMOTE"
grep -Fq 'storeImageVersion = payload.content.iconVersion' "$REMOTE"
grep -Fq 'permissionDenial(for: patch)' "$REMOTE"
grep -Fq 'case version, bannerGifUrl, iconUrl, bannerGifVersion, iconVersion' "$REMOTE"
grep -Fq 'activeSheet = StoreSheet(content: .proActivation(patch))' "$CONTENT"
grep -Fq 'await remoteIntegration.activateOrValidate(key: remoteIntegration.licenseKey)' "$CONTENT"
grep -Fq 'guard remoteIntegration.permissionDenialMessage(for: patch) == nil else' "$CONTENT"
grep -Fq 'await performToggle(patch, enabled: true, riskConfirmed: patch.risk)' "$CONTENT"
grep -Fq 'remoteIntegration.errorMessage = remoteIntegration.permissionDenialMessage(for: patch)' "$CONTENT"
grep -Fq 'RemoteMediaImageCache.shared.image(for: url)' "$CONTENT"
grep -Fq 'RemoteMediaImage(url: url, fallbackSymbol: fallbackSymbol, tint: tint)' "$CONTENT"
grep -Fq 'DevWillTech/RemoteMedia' "$CONTENT"
grep -Fq 'freshnessWindow: TimeInterval = 60 * 60' "$CONTENT"
grep -Fq '.reloadRevalidatingCacheData' "$CONTENT"
grep -Fq 'guard !Task.isCancelled else { return }' "$CONTENT"
grep -Fq 'let frameCount = CGImageSourceGetCount(source)' "$CONTENT"
grep -Fq 'for index in 0..<frameCount' "$CONTENT"
grep -Fq 'UIImage.animatedImage(with: frames' "$CONTENT"
grep -Fq 'PhotosPicker(selection: $bannerPhotoSelection' "$CONTENT"
grep -Fq 'PhotosPicker(selection: $iconPhotoSelection' "$CONTENT"
grep -Fq 'AVPlayerLooper(player: queue, templateItem: item)' "$CONTENT"
grep -Fq 'previewModelURL' "$REMOTE"
grep -Fq 'SceneKitUSDZPreview(scene: scene)' "$CONTENT"
grep -Fq 'private var cloudControlSettings: some View' "$CONTENT"
grep -Fq 'private var customVisualMediaEnabled = true' "$CONTENT"
DECODE_BLOCK="$(sed -n '/private static func decodeImage(_ data: Data)/,/^    }/p' "$CONTENT")"
if grep -Eq 'data\.count <=|min\(CGImageSourceGetCount\(source\),|kCGImageSourceThumbnailMaxPixelSize: 640' <<<"$DECODE_BLOCK"; then
  echo 'FAIL: fixed GIF size/frame/pixel cap remains in the updated media loader' >&2
  exit 1
fi
grep -Fq '<key>DEVWILLTECH_API_BASE_URL</key>' "$PLIST"
grep -Fq 'DevWillTechLicenseConfiguration.swift in Sources' "$PROJECT"
grep -Fq '3110R201,' "$PROJECT"

python3 - "$PLIST" <<'PY'
import plistlib, sys
with open(sys.argv[1], 'rb') as f:
    plistlib.load(f)
PY

echo 'PASS: BASIC 40%/PRO Lobby policy, separate site content bootstrap, secure tokens, remote audio/GIF/USDZ, Photos/Files selection, cloud settings and patch restoration verified statically.'
