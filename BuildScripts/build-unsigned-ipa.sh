#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
root="$PWD"
revision="$(git rev-parse HEAD)"
git submodule status --recursive > /dev/null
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
mkdir -p "$build_dir/stage/Payload" "$build_dir/checkout" "$root/dist"
# Do not link or copy anything executable supplied prebuilt by the app repo.
# Work on a clean copy: the repo's original vendor libraries are never opened by Xcode.
rsync -a --exclude=.git --exclude=dist --exclude=DerivedData \
  --exclude='*.a' --exclude='*.o' --exclude='*.dylib' --exclude='*.so*' \
  --exclude='*.lib' --exclude='*.dll' --exclude='*.exe' --exclude='*.xcframework' \
  --exclude='*.framework' --exclude='*.metallib' --exclude='*.ipa' \
  "$root/" "$build_dir/checkout/"
cd "$build_dir/checkout"
python3 - <<'SCAN'
from pathlib import Path
native_magic = {bytes.fromhex(x) for x in (
    "cffaedfe", "cefaedfe", "feedfacf", "feedface", "cafebabe", "cafebabf",
    "bebafeca", "bfbafeca", "7f454c46", "4243c0de", "4d544c42",
)}
for file in Path(".").rglob("*"):
    if file.is_symlink() or not file.is_file():
        continue
    with file.open("rb") as stream:
        magic = stream.read(8)
    if magic[:4] in native_magic or magic.startswith((b"!<arch>", b"MZ")):
        raise SystemExit(f"Unexpected prebuilt executable in staged checkout: {file}")
SCAN
bash BuildScripts/build-native-sources.sh "$build_dir/native"
xcodebuild -version
package_dir="$build_dir/source-packages"
xcodebuild -resolvePackageDependencies -project VoidLink.xcodeproj -scheme VoidLink \
  -clonedSourcePackagesDirPath "$package_dir" -onlyUsePackageVersionsFromResolvedFile
if [[ -d "$package_dir/artifacts" && -n "$(find "$package_dir/artifacts" -type f -print -quit)" ]]; then
  echo "SwiftPM resolved an unexpected binary artifact" >&2
  exit 1
fi
xcodebuild -project VoidLink.xcodeproj -scheme VoidLink \
  -configuration Release -destination 'generic/platform=iOS' -sdk iphoneos \
  -archivePath "$build_dir/VoidLink.xcarchive" \
  -clonedSourcePackagesDirPath "$package_dir" -onlyUsePackageVersionsFromResolvedFile \
  -disableAutomaticPackageResolution \
  CODE_SIGN_IDENTITY= CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM= \
  PRODUCT_BUNDLE_IDENTIFIER="$bundle_id" MARKETING_VERSION="$version" \
  CURRENT_PROJECT_VERSION="$GITHUB_RUN_NUMBER" archive
app="$build_dir/stage/Payload/VoidLink.app"
ditto "$build_dir/VoidLink.xcarchive/Products/Applications/VoidLink.app" "$app"
test ! -e "$app/Frameworks/VoidLinkEasyTierPayload.framework"
test ! -e "$app/Frameworks/OpenSSL.framework"
mkdir -p "$app/ThirdPartyNotices"
cp "$build_dir/native/notices/"* "$app/ThirdPartyNotices/"
otool -L "$app/VoidLink" > "$root/dist/linked-libraries.txt"
if tail -n +2 "$root/dist/linked-libraries.txt" | grep -vE '^[[:space:]]+(/System/Library/|/usr/lib/|@rpath/libswift_)'; then
  echo "Unexpected non-system dynamic dependency" >&2
  exit 1
fi
cp "$build_dir/native/source-built-inputs.sha256" "$root/dist/"
cp BuildScripts/native-sources.tsv "$root/dist/"
cp VoidLink.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved "$root/dist/swift-packages.json"
git -C "$root" submodule status --recursive > "$root/dist/git-submodules.txt"
test "$(lipo -archs "$app/VoidLink")" = arm64
# Remove ad-hoc Mach-O signatures as well as signing metadata. Feather signs on-device.
while IFS= read -r -d '' bin; do
  if file -b "$bin" | grep -q '^Mach-O' && /usr/bin/codesign -d "$bin" >/dev/null 2>&1; then
    /usr/bin/codesign --remove-signature "$bin"
  fi
done < <(find "$app" -type f -print0)
find "$app" \( -name _CodeSignature -o -name embedded.mobileprovision \) -prune -exec rm -rf {} +
rm -f "$root/dist/VoidLink.ipa"
ditto -c -k --keepParent "$build_dir/stage/Payload" "$root/dist/VoidLink.ipa"
cp 'VoidLink/Images.xcassets/AppIcon.appiconset/1024x icon.png' "$root/dist/icon.png"
python3 BuildScripts/generate-feather-source.py "$root/dist" "$base" "$tag" "$revision" "$bundle_id"
(cd "$root/dist" && shasum -a 256 VoidLink.ipa feather.json icon.png native-sources.tsv source-built-inputs.sha256 linked-libraries.txt swift-packages.json git-submodules.txt > SHA256SUMS)
