#!/bin/bash
# Build the ROM: pinned coreboot plus the patches here.
#
#   ./build.sh BLOBS [WORK]
#
#   BLOBS   folder with the four files taken from the stock firmware (see README.md)
#   WORK    the source tree goes here (default: ./work)
#
# Needs coreboot's compiler with Ada: build it in the tree (make crossgcc-i386) or set XGCCPATH.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/pins"
[ $# -ge 1 ] || { sed -n '4,7p' "$0"; exit 2; }
BLOBS=$(cd "$1" && pwd)
WORK=${2:-$HERE/work}
T=$WORK/coreboot
MB=src/mainboard/asus/x542uq
IFD=flashregion_0_flashdescriptor.bin
ME=flashregion_2_intel_me.bin
ID=(-c user.name=coreboot-x542uq -c user.email=coreboot-x542uq@localhost)

say() { printf 'build.sh: %s\n' "$*"; }
die() { printf 'build.sh: ERROR: %s\n' "$*" >&2; exit 1; }

for f in "$IFD" "$ME" ec.bin data.vbt; do [ -f "$BLOBS/$f" ] || die "$BLOBS/$f is missing"; done
[ "$(stat -c %s "$BLOBS/ec.bin")" = 131072 ] || die "$BLOBS/ec.bin is not 128 KiB"
mkdir -p "$WORK"

if [ ! -d "$T/.git" ]; then
  say "fetching coreboot"
  git clone "$CB_URL" "$T"
  git -C "$T" checkout -q -b x542uq "$CB_PIN"
  git -C "$T" "${ID[@]}" am -q "$HERE"/patches/*.patch
else
  say "using the coreboot tree that is already in $T"
fi
cp "$BLOBS/data.vbt" "$T/$MB/data.vbt"

# the tree must be the pinned commit plus exactly these patches
idx=$(mktemp)
trap 'unlink "$idx"' EXIT
GIT_INDEX_FILE=$idx git -C "$T" read-tree "$CB_PIN"
for p in "$HERE"/patches/*.patch; do
  GIT_INDEX_FILE=$idx git -C "$T" apply --cached "$p" || die "$(basename "$p") does not apply on the pinned commit"
done
[ "$(GIT_INDEX_FILE=$idx git -C "$T" write-tree)" = "$(git -C "$T" rev-parse 'HEAD^{tree}')" ] \
  || die "the commits in $T are not the pinned commit plus the patches here"
other=$(git -C "$T" status --porcelain --untracked-files=all | grep -v "^?? $MB/data.vbt\$" || true)
[ -z "$other" ] || die "$T has other changes:
$other"

# defconfig plus the local file paths
{
  cat "$HERE/defconfig"
  echo "CONFIG_IFD_BIN_PATH=\"$BLOBS/$IFD\""
  echo "CONFIG_ME_BIN_PATH=\"$BLOBS/$ME\""
  echo "CONFIG_X542UQ_EC_AREA_FILE=\"$BLOBS/ec.bin\""
} >"$WORK/defconfig.build"
make -C "$T" defconfig KBUILD_DEFCONFIG="$WORK/defconfig.build" >/dev/null

# kconfig drops a setting whose dependencies are not met, without an error
lost=$(grep -vxFf "$T/.config" "$WORK/defconfig.build" || true)
[ -z "$lost" ] || die ".config lacks requested settings:
$lost"

if [ -z "${XGCCPATH:-}" ] && [ ! -x "$T/util/crossgcc/xgcc/bin/i386-elf-gcc" ]; then
  die "no coreboot compiler. Run: make -C $T crossgcc-i386 CPUS=$(nproc)   (or set XGCCPATH)"
fi

say "building"
make -C "$T" -j"$(nproc)"
rom=$T/build/coreboot.rom
[ "$(stat -c %s "$rom")" = 8388608 ] || die "$rom is not 8 MiB"
say "done: $rom"
sha256sum "$rom"
