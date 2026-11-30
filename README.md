# mobile-core-builds

CI builds of the [SimpleX Chat](https://github.com/simplex-chat/simplex-chat) iOS core library from the
unmodified upstream source, published as GitHub Releases (`core-<upstream tag>`) with `SHA256SUMS`.

Push the release tag first (`git tag core-v7.1.5 && git push origin core-v7.1.5`: the workflow token may not
create it), then run **Actions → ios-core → Run workflow** with an upstream tag and the commit it points to (checked against
the upstream repository). The workflow builds:

| Release asset | How | For |
|---|---|---|
| `ios-core-device-aarch64.zip` | Nix flake job `aarch64-darwin-ios:lib:simplex-chat` (`scripts/build-device-core.sh`), the package SimpleX's own iOS releases use | iPhone / iPad |
| `ios-core-simulator-aarch64.zip` | upstream `scripts/ci/ios-sim/build-core.sh` (cabal, native macOS GHC) | iOS Simulator only |
| `mac2ios-macos-arm64` | [zw3rk/mobile-core-tools](https://github.com/zw3rk/mobile-core-tools) `mac2ios`, used by upstream `scripts/ios/prepare.sh` | retagging objects |

The zips have the layout of `pkg-ios-aarch64-swift-json.zip` expected by upstream `scripts/ios/prepare.sh`
(copy to `~/Downloads/pkg-ios-aarch64-swift-json.zip`, then run `scripts/ios/prepare.sh` in an upstream checkout).

A published asset is never replaced (its SHA-256 may be pinned elsewhere); a later run of the same tag only adds
missing assets (untick *device* to build only the simulator core). If the release job is refused (HTTP 403 for
the workflow token, seen on this account), publish the run's artifacts with `gh run download <run> -D assets` and
`gh release create core-<tag> --verify-tag assets/*/* SHA256SUMS`. Nothing here modifies the upstream source.

## License

SimpleX Chat is licensed under the GNU Affero General Public License v3.0 (see [LICENSE](LICENSE), copied from
upstream). The corresponding source of each release is the upstream commit named in its notes:
<https://github.com/simplex-chat/simplex-chat>. The build scripts in this repository are under the same license.
