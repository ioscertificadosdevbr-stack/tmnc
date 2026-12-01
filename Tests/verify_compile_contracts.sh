#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONTENT="$ROOT/ThreeOneOSSix/ContentView.swift"
PROJECT="$ROOT/ThreeOneOSSix.xcodeproj/project.pbxproj"
PLIST="$ROOT/ThreeOneOSSix/Info.plist"
SCHEME="$ROOT/ThreeOneOSSix.xcodeproj/xcshareddata/xcschemes/3106.xcscheme"

python3 - "$CONTENT" "$PROJECT" "$PLIST" "$SCHEME" <<'PY'
import pathlib
import plistlib
import re
import sys

content_path, project_path, plist_path, scheme_path = map(pathlib.Path, sys.argv[1:])
content = content_path.read_text(encoding="utf-8")
project = project_path.read_text(encoding="utf-8")
plist = plistlib.loads(plist_path.read_bytes())
scheme = scheme_path.read_text(encoding="utf-8")

# SwiftUI fileImporter returns Result<[URL], Error>, even when multiple
# selection is disabled. Keep the callback and handler types aligned.
if "allowsMultipleSelection: false" not in content:
    raise SystemExit("FAIL: visual media importer selection policy changed unexpectedly")
expected = "private func importVisualMedia(_ result: Result<[URL], Error>)"
if expected not in content:
    raise SystemExit("FAIL: importVisualMedia must accept Result<[URL], Error>")
if "guard case .success(let urls) = result, let sourceURL = urls.first else {" not in content:
    raise SystemExit("FAIL: importVisualMedia must safely unwrap the first selected URL")
if "private func importVisualMedia(_ result: Result<URL, Error>)" in content:
    raise SystemExit("FAIL: incompatible Result<URL, Error> handler signature remains")

targets = re.findall(r"IPHONEOS_DEPLOYMENT_TARGET = ([0-9.]+);", project)
if not targets or any(value != "16.0" for value in targets):
    raise SystemExit(f"FAIL: expected every Xcode deployment target to be iOS 16.0; found {targets}")
if str(plist.get("MinimumOSVersion", "")) != "16.0":
    raise SystemExit("FAIL: Info.plist MinimumOSVersion must match iOS 16.0")
if plist.get("CFBundleIdentifier") != "com.tropamaster.app":
    raise SystemExit("FAIL: unexpected bundle identifier")
if 'BlueprintName="3106"' not in scheme:
    raise SystemExit("FAIL: shared Xcode scheme does not target 3106")

print("PASS: fileImporter result contract, URL extraction, iOS target, bundle ID and shared scheme verified.")
PY
