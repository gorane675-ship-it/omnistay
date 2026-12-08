#!/usr/bin/env bash
# Fabrique OmniStay.app (Intel + Apple Silicon) puis le zip. Usage : make-app.sh bin-amd64 bin-arm64 version sortie.zip
set -e
T=$(mktemp -d); A="$T/OmniStay.app/Contents"
mkdir -p "$A/MacOS" "$A/Resources"
cp "$1" "$A/MacOS/omnistay-x86_64"; cp "$2" "$A/MacOS/omnistay-arm64"
cat > "$A/MacOS/OmniStay" <<'SH'
#!/bin/sh
D="$(cd "$(dirname "$0")" && pwd)"
if [ "$(uname -m)" = "arm64" ]; then exec "$D/omnistay-arm64"; else exec "$D/omnistay-x86_64"; fi
SH
chmod +x "$A/MacOS/"*
cat > "$A/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>OmniStay</string><key>CFBundleDisplayName</key><string>OmniStay</string>
<key>CFBundleIdentifier</key><string>ci.omnistay.app</string><key>CFBundleExecutable</key><string>OmniStay</string>
<key>CFBundleShortVersionString</key><string>$3</string><key>CFBundleVersion</key><string>$3</string>
<key>CFBundlePackageType</key><string>APPL</string><key>LSMinimumSystemVersion</key><string>11.0</string>
<key>NSHighResolutionCapable</key><true/><key>LSApplicationCategoryType</key><string>public.app-category.business</string>
</dict></plist>
PL
printf 'OmniStay pour Mac\n\n1. Glissez OmniStay.app dans Applications.\n2. Première ouverture : clic droit (ou Ctrl+clic) sur OmniStay › Ouvrir › Ouvrir.\n   (application non signée par Apple : macOS demande une confirmation la première fois)\n3. Google Chrome ou Microsoft Edge recommandé pour une vraie fenêtre d’application.\n' > "$T/LISEZ-MOI.txt"
OUT=$(cd "$(dirname "$4")" && pwd)/$(basename "$4")
(cd "$T" && rm -f "$OUT" && zip -qry "$OUT" OmniStay.app LISEZ-MOI.txt)
rm -rf "$T"
