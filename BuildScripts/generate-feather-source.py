import datetime as dt
import json
import plistlib
import re
import sys
import zipfile
from pathlib import Path

directory, base, tag, revision, expected_bundle = sys.argv[1:]
if not re.fullmatch(r"https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", base):
    raise ValueError("Expected a GitHub repository URL")
if not re.fullmatch(r"sideload-[1-9]\d*-[1-9]\d*", tag):
    raise ValueError("Expected a unique release tag")
ipa = Path(directory) / "VoidLink.ipa"
with zipfile.ZipFile(ipa) as archive:
    assert archive.testzip() is None, "corrupt IPA"
    names = archive.namelist()
    assert not any("_CodeSignature" in n.split("/") or n.endswith("embedded.mobileprovision") for n in names)
    root = "Payload/VoidLink.app/"
    info = plistlib.loads(archive.read(root + "Info.plist"))
    assert root + info["CFBundleExecutable"] in names, "missing app executable"
    for name in names:
        if name.endswith("/"):
            continue
        assert not any(term in name.lower() for term in ("easytierpayload", "/openssl.framework/")), name
        with archive.open(name) as entry:
            magic = entry.read(8)
        if magic[:4] in (b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xfe\xed\xfa\xcf",
                         b"\xfe\xed\xfa\xce", b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf") or magic == b"!<arch>\n":
            allowed = name == root + info["CFBundleExecutable"] or re.fullmatch(
                re.escape(root) + r"Frameworks/libswift_[A-Za-z0-9]+\.dylib", name
            )
            assert allowed, f"Unexpected native executable in IPA: {name}"
    assert root + "ThirdPartyNotices/native-sources.tsv" in names, "missing corresponding source references"

    assert info["CFBundleIdentifier"] == expected_bundle, "wrong app identifier"
    assert "iPhoneOS" in info["CFBundleSupportedPlatforms"], "not an iOS device build"
    assert re.fullmatch(r"\d+\.\d+\.\d+", info["CFBundleShortVersionString"])
    assert re.fullmatch(r"\d+", info["CFBundleVersion"])
assets = f"{base}/releases/download/{tag}"
icon = f"{assets}/icon.png"
date = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")
version = {
    "version": info["CFBundleShortVersionString"],
    "buildVersion": info["CFBundleVersion"],
    "date": date,
    "minOSVersion": info["MinimumOSVersion"],
    "downloadURL": f"{assets}/VoidLink.ipa",
    "size": ipa.stat().st_size,
    "localizedDescription": f"Unsigned build of Integration at {revision[:12]}. No EasyTier; native libraries built from pinned source. Sign with Feather before installing.",
}
feed = {
    "name": "VoidLink Sideload",
    "identifier": expected_bundle + ".source",
    "website": base,
    "iconURL": icon,
    "apps": [{
        "name": "VoidLink Sideload",
        "bundleIdentifier": expected_bundle,
        "developerName": "The Fried Fish and VoidLink contributors",
        "subtitle": "Unofficial build from Integration",
        "localizedDescription": "Open-source Sunshine / Moonlight streaming client. This unsigned fork build omits EasyTier and compiles native libraries from source.",
        "iconURL": icon,
        "versions": [version],
        "version": version["version"],
        "versionDate": date,
        "downloadURL": version["downloadURL"],
        "size": version["size"],
    }],
    "news": [],
}
(Path(directory) / "feather.json").write_text(json.dumps(feed, indent=2) + "\n", encoding="utf-8")
