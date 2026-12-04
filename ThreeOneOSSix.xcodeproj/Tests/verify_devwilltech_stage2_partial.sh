#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONTENT="$ROOT/ThreeOneOSSix/ContentView.swift"
REMOTE="$ROOT/ThreeOneOSSix/helpers/RemoteIntegration.swift"
CONFIG="$ROOT/ThreeOneOSSix/helpers/DevWillTechLicenseConfiguration.swift"

# Updated animated loader is shared by the banner, internal icon, and patch previews.
[[ "$(grep -Fc 'private struct RemoteGIFBanner: View' "$CONTENT")" -eq 1 ]]
grep -Fq 'RemoteMediaImageCache.shared.image(for: url)' "$CONTENT"
grep -Fq 'AnimatedBannerImage(image: image)' "$CONTENT"
grep -Fq 'RemoteMediaImage(url: url, fallbackSymbol: fallbackSymbol, tint: tint)' "$CONTENT"

# HTTPS/local files, persistent cache, one-hour freshness, offline fallback, and cancellation.
grep -Fq 'url.isFileURL || (url.scheme?.lowercased() == "https"' "$CONTENT"
grep -Fq 'DevWillTech/RemoteMedia' "$CONTENT"
grep -Fq 'freshnessWindow: TimeInterval = 60 * 60' "$CONTENT"
grep -Fq '.reloadRevalidatingCacheData' "$CONTENT"
grep -Fq 'if let existingImage' "$CONTENT"
grep -Fq 'guard !Task.isCancelled else { return }' "$CONTENT"

# Decode every frame at source resolution, preserving GIF animation and PNG support.
grep -Fq 'let frameCount = CGImageSourceGetCount(source)' "$CONTENT"
grep -Fq 'for index in 0..<frameCount' "$CONTENT"
grep -Fq 'UIImage.animatedImage(with: frames' "$CONTENT"
# Inspect only the image decoder. Upload-size validation elsewhere in ContentView
# is a separate feature and must not be mistaken for a GIF decoder limit.
DECODE_BLOCK="$(sed -n '/private static func decodeImage(_ data: Data)/,/^    }/p' "$CONTENT")"
if grep -Eq 'data\.count <=|min\(CGImageSourceGetCount\(source\),|kCGImageSourceThumbnailMaxPixelSize: 640' <<<"$DECODE_BLOCK"; then
  echo 'FAIL: fixed GIF byte/frame/pixel cap remains inside decodeImage' >&2
  exit 1
fi

# Preserve active license integration and PRO gate from the monorepo; do not import ZIP placeholders.
grep -Fq 'static let isImplemented = true' "$CONFIG"
grep -Fq '"/api/mobile/licenses/activate"' "$REMOTE"
grep -Fq '"/api/mobile/bootstrap"' "$REMOTE"
grep -Fq 'kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly' "$REMOTE"
grep -Fq 'activeSheet = StoreSheet(content: .proActivation(patch))' "$CONTENT"
grep -Fq 'guard remoteIntegration.permissionDenialMessage(for: patch) == nil else' "$CONTENT"
grep -Fq 'await performToggle(patch, enabled: true, riskConfirmed: patch.risk)' "$CONTENT"

echo 'PASS: etapa 2 de mídia integrada e fluxo de licença/Lobby preservado; sem limites artificiais no decodificador.'
