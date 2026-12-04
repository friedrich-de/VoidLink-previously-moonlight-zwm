# VoidLink for Feather

An unofficial iOS fork of [VoidLink](https://github.com/The-Fried-Fish/VoidLink-previously-moonlight-zwm) for streaming from a Sunshine PC. It follows upstream’s `Integration` branch.

## Add to Feather

**Source URL:** [feather.json](https://github.com/friedrich-de/VoidLink-previously-moonlight-zwm/releases/latest/download/feather.json)

1. In Feather, open **Sources** and add the URL above.
2. Select **VoidLink Sideload**, sign it with your certificate and provisioning profile, then install it.
3. Connect your iPhone or iPad to the same network as your Sunshine PC. If your PC doesn’t appear automatically, add its local IP address.

The source URL becomes available once the first public release is published. Builds are unsigned; there are no signing credentials in the repository.

## What’s different in this fork

- **No EasyTier.** The upstream binary included patches whose exact source could not be verified. This fork leaves it out; direct connections to Sunshine don’t require EasyTier.
- **Native dependencies are built from source.** The iOS workflow compiles pinned FFmpeg, SDL2, Opus, and OpenSSL instead of using the prebuilt copies. Releases include source revisions and SHA-256 checksums.
- **Pairing PINs aren’t logged.** The PIN is still shown during pairing.

See [build and provenance notes](SIDELOADING.md) for details. The fork is based on work by The Fried Fish, VoidLink contributors, and [Moonlight iOS](https://github.com/moonlight-stream/moonlight-ios). See [LICENSE.txt](LICENSE.txt).
