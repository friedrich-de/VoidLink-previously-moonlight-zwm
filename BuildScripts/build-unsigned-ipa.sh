#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
: "${GITHUB_REPOSITORY:?Set the target GitHub repository as owner/name}"
: "${GITHUB_RUN_NUMBER:?Set a positive numeric build sequence}"
: "${GITHUB_RUN_ATTEMPT:=1}"
[[ "$GITHUB_RUN_NUMBER" =~ ^[1-9][0-9]*$ && "$GITHUB_RUN_ATTEMPT" =~ ^[1-9][0-9]*$ ]]
tag="sideload-${GITHUB_RUN_NUMBER}-${GITHUB_RUN_ATTEMPT}"
base="https://github.com/$GITHUB_REPOSITORY"
bundle_id="de.friedrich.voidlink.sideload"
version="1.$GITHUB_RUN_NUMBER.$GITHUB_RUN_ATTEMPT"
build_dir="$(mktemp -d)"
trap 'rm -rf "$build_dir"' EXIT
mkdir -p "$build_dir/stage/Payload" dist
xcodebuild -version
xcodebuild -project VoidLink.xcodeproj -scheme VoidLink \
  -configuration Release -destination 'generic/platform=iOS' -sdk iphoneos \
  -archivePath "$build_dir/VoidLink.xcarchive" \
  -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGN_IDENTITY= CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM= \
  PRODUCT_BUNDLE_IDENTIFIER="$bundle_id" MARKETING_VERSION="$version" \
  CURRENT_PROJECT_VERSION="$GITHUB_RUN_NUMBER" archive
app="$build_dir/stage/Payload/VoidLink.app"
ditto "$build_dir/VoidLink.xcarchive/Products/Applications/VoidLink.app" "$app"
test "$(lipo -archs "$app/VoidLink")" = arm64
# Remove ad-hoc Mach-O signatures as well as signing metadata. Feather signs on-device.
while IFS= read -r -d '' bin; do
  if file -b "$bin" | grep -q '^Mach-O' && /usr/bin/codesign -d "$bin" >/dev/null 2>&1; then
    /usr/bin/codesign --remove-signature "$bin"
  fi
done < <(find "$app" -type f -print0)
find "$app" \( -name _CodeSignature -o -name embedded.mobileprovision \) -prune -exec rm -rf {} +
rm -f dist/VoidLink.ipa
ditto -c -k --keepParent "$build_dir/stage/Payload" dist/VoidLink.ipa
cp 'VoidLink/Images.xcassets/AppIcon.appiconset/1024x icon.png' dist/icon.png
python3 BuildScripts/generate-feather-source.py dist "$base" "$tag" "$(git rev-parse HEAD)" "$bundle_id"
(cd dist && shasum -a 256 VoidLink.ipa feather.json icon.png > SHA256SUMS)
