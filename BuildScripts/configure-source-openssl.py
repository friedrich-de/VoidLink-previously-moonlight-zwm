"""Replace the binary Swift package in the temporary iOS build tree only."""
import json
import re
from pathlib import Path

projects = {
    "VoidLink.xcodeproj/project.pbxproj": "../libs/OpenSSLSource/include",
    "moonlight-common/moonlight-common.xcodeproj/project.pbxproj": "../libs/OpenSSLSource/include",
}
for path in projects:
    project = Path(path)
    text = project.read_text()
    remote = re.findall(
        r'^\t\t([A-F0-9]+) /\* XCRemoteSwiftPackageReference "OpenSSL-Package" \*/ = \{',
        text,
        re.M,
    )
    assert len(remote) == 1, (path, "OpenSSL package reference changed")
    products = [match.group(1) for match in re.finditer(
        rf'^\t\t([A-F0-9]+) /\* OpenSSL \*/ = \{{\n[^\n]*\n[^\n]*{remote[0]}',
        text,
        re.M,
    )]
    assert products, (path, "OpenSSL product missing")
    buildfiles = re.findall(
        r'^\t\t([A-F0-9]+) /\* OpenSSL in Frameworks \*/ = \{isa = PBXBuildFile;',
        text,
        re.M,
    )
    ids = remote + products + buildfiles
    for ident in remote + products:
        text, count = re.subn(
            rf'^\t\t{ident} [^\n]* = \{{\n.*?^\t\t\}};\n', '', text,
            flags=re.M | re.S,
        )
        assert count == 1, (path, ident)
    for ident in ids:
        text = re.sub(rf'^\s*{ident}[^\n]*\n', '', text, flags=re.M)
    assert 'OpenSSL-Package' not in text and 'OpenSSL in Frameworks' not in text
    if path.startswith('VoidLink'):
        root_include = '$(PROJECT_DIR)/libs/OpenSSLSource/include'
        ld = '$(PROJECT_DIR)/libs/opus/lib/iOS/libopus.a'
        assert text.count(ld) == 2, 'iOS Opus linker flags changed'
        text = text.replace(
            ld, ld + ' $(PROJECT_DIR)/libs/OpenSSLSource/lib/libssl.a '
            '$(PROJECT_DIR)/libs/OpenSSLSource/lib/libcrypto.a '
            '-framework AudioToolbox -framework AVFoundation -framework CoreAudio',
        )
    else:
        root_include = '$(PROJECT_DIR)/../libs/OpenSSLSource/include'
    text = text.replace(
        'HEADER_SEARCH_PATHS = (\n',
        f'HEADER_SEARCH_PATHS = (\n\t\t\t\t\t"{root_include}",\n',
    )
    project.write_text(text)

for lock in Path(".").glob("**/xcshareddata/swiftpm/Package.resolved"):
    resolved = json.loads(lock.read_text())
    key = "pins" if "pins" in resolved else "object"
    obj = resolved if key == "pins" else resolved[key]
    previous = obj["pins"]
    obj["pins"] = [p for p in previous if "openssl-package" not in str(p).lower()]
    if previous != obj["pins"]:
        # v3's originHash describes the unmodified dependency graph.
        resolved.pop("originHash", None)
        if resolved.get("version") == 3:
            resolved["version"] = 2
        lock.write_text(json.dumps(resolved, indent=2) + "\n")

mkcert = Path("VoidLink/Crypto/mkcert.c")
mkcert.write_text(mkcert.read_text().replace("<OpenSSL/", "<openssl/"))
