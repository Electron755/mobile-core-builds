#!/bin/bash

# Builds the iOS device core the way SimpleX ships it: the Nix flake job aarch64-darwin-ios:lib:simplex-chat
# (haskell.nix toolchain, smallAddressSpace, -staticlib; its postInstall packs libHS*.a + Nix libffi/gmp and runs mac2ios),
# i.e. the Hydra package that upstream scripts/ios/download-libs.sh + prepare.sh use. Modelled on upstream
# scripts/ci/android/build-core.sh (same Nix pin and caches), with the multi-user (daemon) install macOS needs.
# Usage: scripts/build-device-core.sh <upstream checkout> <output zip>
# Env: ALLOW_GHC_BUILD=1 to go on when the caches lack the compiler (12-24 h of build, longer than a job may run).

set -euo pipefail

nix_ver=nix-2.22.0
nix_hash=4fed7db867186c01ce2a2077da4a6950ed16232efbf78d0cd19700cff80559f9
job='.#hydraJobs.aarch64-darwin."aarch64-darwin-ios:lib:simplex-chat"'
zip_name=pkg-ios-aarch64-swift-json.zip

up=$(cd "$1" && pwd)
mkdir -p "$(dirname "$2")"
out="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
tmp=$(mktemp -d)

echo "::group::install Nix $nix_ver (daemon)"
curl --proto '=https' --tlsv1.2 -sSf -o "$tmp/install" "https://releases.nixos.org/nix/$nix_ver/install"
echo "$nix_hash  $tmp/install" | shasum -a 256 -c
cat > "$tmp/nix.conf" << EOF
max-jobs = auto
cores = 0
experimental-features = nix-command flakes
substituters = https://cache.nixos.org https://cache.zw3rk.com https://cache.iog.io
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= loony-tools:pr9m4BkM/5/eSTZlkQyRt57Jz7OMBxNSUiMC4FkcNfk= hydra.iohk.io:f/Ea+s+dFdN+3Y/G+FDgSq+a5NEWhJGzdjvKNGv0/EQ=
trusted-users = root $USER
EOF
# the installer verifies the hash of the binary tarball it downloads (embedded in the script checked above)
# macOS 15+ uses the UIDs from 301 that this installer's _nixbld users default to (moved to 351 in Nix 2.24)
NIX_FIRST_BUILD_UID=351 sh "$tmp/install" --daemon --yes --no-channel-add --nix-extra-conf-file "$tmp/nix.conf"
# shellcheck disable=SC1091
set +u; . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh; set -u
nix --version
cat /etc/nix/nix.conf
echo "::endgroup::"

# flake inputs are fetched from GitHub by the client; a token avoids the anonymous API rate limit (never printed)
if [ -n "${GITHUB_TOKEN:-}" ]; then
  export NIX_CONFIG="access-tokens = github.com=$GITHUB_TOKEN"
fi

cd "$up"
echo "::group::plan (nix build --dry-run)"
nix build --dry-run "$job" 2> "$tmp/plan.txt" || { cat "$tmp/plan.txt"; exit 1; }
cat "$tmp/plan.txt"
echo "::endgroup::"
to_build=$(awk '/will be built:/ {b=1; next} /will be fetched/ {b=0} b && /\.drv$/ {print $1}' "$tmp/plan.txt")
echo "derivations to build: $(echo "$to_build" | grep -c . || true)"
echo "$to_build" | sed 's|^/nix/store/[a-z0-9]*-||' | sort | sed -n 1,150p
if echo "$to_build" | grep -E -- '-ghc-[0-9.]+\.drv$' > /dev/null; then
  echo "::warning::the caches do not hold the GHC toolchain: it would be compiled (12-24 h)"
  echo "$to_build" | grep -E -- '-ghc-[0-9.]+\.drv$'
  [ "${ALLOW_GHC_BUILD:-}" = 1 ] || { echo "::error::stopping instead of compiling GHC (set ALLOW_GHC_BUILD=1 to go on)"; exit 1; }
fi

echo "::group::nix build $job"
started=$SECONDS
nix build -L --out-link "$tmp/result" "$job"
echo "::endgroup::"
echo "built in $(((SECONDS - started) / 60)) min"
ls -la "$tmp/result/"
rm -f "$out"
cp "$tmp/result/$zip_name" "$out"
chmod u+w "$out"
unzip -l "$out"
ls -la "$out"
