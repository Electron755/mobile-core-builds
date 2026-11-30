#!/bin/bash
# Checks an iOS core package (zip of static libraries).
# Usage: scripts/check-core.sh <zip> device|simulator
#   device:    arm64, every object marked for iOS devices (platform 2), Nix libffi/gmp inside, an RTS without the
#              large address space reservation (osReserveHeapMemory only exists in an RTS built with
#              USE_LARGE_ADDRESS_SPACE, which reserves 256 GB at start and gets the app killed on iOS)
#   simulator: the cabal package is still marked for macOS; it is retagged for the simulator by mac2ios -s
#              (upstream scripts/ios/prepare.sh), so only its contents are checked
set -euo pipefail
zip=$1 kind=$2
d=$(mktemp -d)
unzip -q "$zip" -d "$d"
ls -la "$d"
bad=0
for lib in libffi.a libgmp.a; do [ -f "$d/$lib" ] || { echo "::error::$lib missing from the package"; bad=1; }; done
ls "$d"/libHSsimplex-chat-*-ghc*.a > /dev/null 2>&1 || { echo "::error::no libHSsimplex-chat-*-ghc*.a"; bad=1; }
for f in "$d"/*.a; do
  platforms=$({ otool -l "$f" || true; } | awk '$1 == "platform" {print $2}' | sort | uniq -c | tr '\n' ' ')
  echo "$(basename "$f"): $(lipo -archs "$f" 2>/dev/null), platforms: ${platforms:-none}"
  plist=$({ otool -l "$f" || true; } | awk '$1 == "platform" {print $2}')
  if [ "$kind" = device ] && grep -vE '^(2|IOS)?$' <<< "$plist" > /dev/null; then
    echo "::error::$(basename "$f") has objects not marked for iOS devices"; bad=1
  fi
done
rts=0
for hs in "$d"/libHS*.a; do
  syms=$({ nm -g "$hs" 2>/dev/null || true; } | awk '$2 == "T" {print $3}')
  if grep -qx '_hs_init_with_rtsopts' <<< "$syms"; then rts=1; echo "$(basename "$hs"): has the RTS"; fi
  if [ "$kind" = device ] && grep -qx '_osReserveHeapMemory' <<< "$syms"; then
    echo "::error::$(basename "$hs") has an RTS with the large address space (osReserveHeapMemory)"; bad=1
  fi
  grep -xE '_(ffi_call|__gmpz_init|chat_migrate_init_key)' <<< "$syms" | sed "s|^|  $(basename "$hs"): |" || true
done
if [ $rts = 0 ]; then
  if [ "$kind" = device ]; then echo "::error::no RTS (hs_init_with_rtsopts) in the libHS archives"; bad=1; else echo "::warning::no RTS symbol found in the libHS archives"; fi
fi
[ $bad = 0 ] && echo "check-core ($kind): OK"
exit $bad
