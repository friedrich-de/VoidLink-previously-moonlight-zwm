# Unsigned iOS builds for Feather

This unofficial package builds VoidLink iOS from the upstream **Integration**
line, initially [4d49b495964d](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm/commit/4d49b495964ddb59e5ea3f163852dac94fca389d).

- **EasyTier is not included.** The upstream branch bundled a prebuilt modified
  Rust library. Its manifest identifies the patches, but we could not locate the
  exact patched source to verify. This is a provenance decision, not a finding of
  malicious behavior. Built-in EasyTier remote streaming is unavailable; direct
  LAN discovery, pairing and streaming are intended to remain unchanged.
- The iOS workflow copies source into a fresh tree without vendored executable
  libraries. It compiles FFmpeg, SDL2, Opus and OpenSSL from the public revisions
  pinned in [native-sources.tsv](BuildScripts/native-sources.tsv). FFmpeg retains
  the AV1 configuration and internal headers used by this branch. Other Swift
  packages and git submodules are pinned too. OpenSSL's binary Swift package is
  removed from the temporary Xcode projects before resolution. Apple SDK and
  Swift runtime files come from the GitHub Actions Xcode runner.
- Fonts, artwork and serialized widget presets are still app resources, not code
  libraries. The workflow checks the IPA's native executable inventory and
  rejects any embedded EasyTier payload, OpenSSL framework, or unexpected
  third-party executable. This is not a security certification or device test.

Run **VoidLink unsigned IPA** for the `Integration` branch in GitHub Actions.
Download **voidlink-unsigned** to get the IPA, checksums and provenance reports.
After a verified run, dispatch with **publish** enabled to publish the IPA,
provenance reports and Feather feed in a tagged GitHub Release. Add
`https://github.com/friedrich-de/VoidLink-previously-moonlight-zwm/releases/latest/download/feather.json`
in Feather after the first publication, or import the IPA directly.

The bundle ID `de.friedrich.voidlink.sideload` is separate from the App Store app.
Use your own valid certificate and profile in Feather. No Apple signing keys
are used by the build. Dependency license notices and source references are
included inside the IPA; the build scripts are in this repository.
