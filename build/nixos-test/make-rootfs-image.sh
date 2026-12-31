#!/usr/bin/env bash
# Build a persistent ext4 rootfs image labeled cezanne-root from the packed
# NixOS rootfs archive or an unpacked rootfs directory. Never writes a device.
set -euo pipefail
W=${W:-/home/jiannlee22/Project/linux/denial-cezanne}
INPUT=${INPUT:-$W/artifacts/nixos-rootfs-cezanne.tar.zst}
OUTPUT=${OUTPUT:-$W/artifacts/cezanne-rootfs.ext4}
SIZE=${SIZE:-6G}
LABEL=${LABEL:-cezanne-root}

say() { printf '[make-rootfs-image] %s\n' "$*"; }
die() { printf '[make-rootfs-image] ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
	cat <<'EOF'
Usage: make-rootfs-image.sh [OPTIONS] [INPUT [OUTPUT [SIZE]]]
  INPUT   tar.zst archive or unpacked rootfs directory
          (default: $W/artifacts/nixos-rootfs-cezanne.tar.zst)
  OUTPUT  ext4 image path (default: $W/artifacts/cezanne-rootfs.ext4)
  SIZE    image size for truncate, e.g. 6G or 8192M (default: 6G)
Options:
  -i, --input PATH    input archive or directory
  -o, --output PATH   output image path
  -s, --size SIZE     output image size
  -l, --label LABEL   ext4 label (default: cezanne-root)
  -h, --help          show this help
Never writes to a block device; flashing/copying to a partition is a separate,
explicitly authorized step.
EOF
}

pos=0
while [ $# -gt 0 ]; do
	case "$1" in
		-i|--input)
			[ $# -ge 2 ] || die "--input requires a path"
			INPUT=$2; shift 2 ;;
		-o|--output)
			[ $# -ge 2 ] || die "--output requires a path"
			OUTPUT=$2; shift 2 ;;
		-s|--size)
			[ $# -ge 2 ] || die "--size requires a value"
			SIZE=$2; shift 2 ;;
		-l|--label)
			[ $# -ge 2 ] || die "--label requires a value"
			LABEL=$2; shift 2 ;;
		--input=*) INPUT=${1#*=}; shift ;;
		--output=*) OUTPUT=${1#*=}; shift ;;
		--size=*) SIZE=${1#*=}; shift ;;
		--label=*) LABEL=${1#*=}; shift ;;
		-h|--help) usage; exit 0 ;;
		--)
			shift
			while [ $# -gt 0 ]; do
				pos=$((pos + 1))
				[ "$pos" -le 3 ] || die "too many positional arguments"
				case "$pos" in
					1) INPUT=$1 ;;
					2) OUTPUT=$1 ;;
					3) SIZE=$1 ;;
				esac
				shift
			done ;;
		-*) die "unknown option: $1" ;;
		*)
			pos=$((pos + 1))
			[ "$pos" -le 3 ] || die "too many positional arguments"
			case "$pos" in
				1) INPUT=$1 ;;
				2) OUTPUT=$1 ;;
				3) SIZE=$1 ;;
			esac
			shift ;;
	esac
done

# mke2fs -d records source uid/gid in the image. Run inside a user namespace
# when not root so the rootfs files (owned by the build user outside) appear as
# uid/gid 0 inside and the image gets root-owned files.
if [ "$(id -u)" != 0 ]; then
	command -v unshare >/dev/null 2>&1 || die "need root or util-linux unshare to create root-owned image"
	exec unshare -r bash "$0" "$@"
fi

require_tool() {
	command -v "$1" >/dev/null 2>&1 || die "missing required tool: $1${2:+ ($2)}"
}

MKFS=$(command -v mkfs.ext4 || command -v mke2fs || true)
[ -n "$MKFS" ] || die "missing required tool: mkfs.ext4/mke2fs (install e2fsprogs)"
FSCK=$(command -v fsck.ext4 || command -v e2fsck || true)
[ -n "$FSCK" ] || die "missing required tool: fsck.ext4/e2fsck (install e2fsprogs)"
BLKID=$(command -v blkid || true)
[ -n "$BLKID" ] || die "missing required tool: blkid (install util-linux)"
require_tool truncate
require_tool stat
require_tool du
require_tool awk

[ -n "$INPUT" ] || die "empty input path"
[ -n "$OUTPUT" ] || die "empty output path"
[ -n "$SIZE" ] || die "empty size"
[ -e "$INPUT" ] || die "input not found: $INPUT"
INPUT=$(readlink -f "$INPUT")
OUTPUT=$(realpath -m "$OUTPUT")
[ -b "$OUTPUT" ] && die "refusing to write to block device: $OUTPUT"
[ -e "$OUTPUT" ] && [ ! -f "$OUTPUT" ] && die "output exists and is not a regular file: $OUTPUT"

TMP_DIR=
cleanup() {
	if [ -n "${TMP_DIR:-}" ]; then
		rm -rf "$TMP_DIR"
	fi
}
trap cleanup EXIT

SRC_DIR=
if [ -d "$INPUT" ]; then
	SRC_DIR=$INPUT
elif [ -f "$INPUT" ]; then
	case "$INPUT" in
		*.zst|*.tar.zst)
			require_tool zstd
			require_tool tar
			TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/cezanne-rootfs.XXXXXX")
			say "unpacking $INPUT"
			zstd -dc "$INPUT" | tar --numeric-owner -xf - -C "$TMP_DIR" ;;
		*.tar)
			require_tool tar
			TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/cezanne-rootfs.XXXXXX")
			say "unpacking $INPUT"
			tar --numeric-owner -xf "$INPUT" -C "$TMP_DIR" ;;
		*)
			die "unsupported archive type (expected .tar.zst or .tar): $INPUT" ;;
	esac
	SRC_DIR=$TMP_DIR
else
	die "input is neither a directory nor a file: $INPUT"
fi

[ -d "$SRC_DIR/nix/store" ] || die "input is not a NixOS rootfs (missing nix/store): $SRC_DIR"
if [ ! -L "$SRC_DIR/sbin/init" ] && [ ! -e "$SRC_DIR/sbin/init" ]; then
	die "input is not a NixOS rootfs (missing sbin/init): $SRC_DIR"
fi

mkdir -p "$(dirname "$OUTPUT")"
rm -f "$OUTPUT"
truncate -s "$SIZE" "$OUTPUT" || die "cannot create image with size $SIZE: $OUTPUT"
IMAGE_BYTES=$(stat -c %s "$OUTPUT")
SRC_BYTES=$(du -sb "$SRC_DIR" | awk '{print $1}')
MIN_BYTES=$((SRC_BYTES + SRC_BYTES / 20 + 64 * 1024 * 1024))
if [ "$IMAGE_BYTES" -lt "$MIN_BYTES" ]; then
	rm -f "$OUTPUT"
	die "image size $SIZE (${IMAGE_BYTES} bytes) too small for rootfs (${SRC_BYTES} bytes); need at least $(((MIN_BYTES + 1048575) / 1048576)) MiB"
fi

say "creating $OUTPUT (label=$LABEL size=$SIZE) from $SRC_DIR"
"$MKFS" -q -t ext4 -F -L "$LABEL" -m 0 -d "$SRC_DIR" "$OUTPUT" \
	|| { rm -f "$OUTPUT"; die "ext4 image creation failed"; }

GOT_LABEL=$("$BLKID" -p -o value -s LABEL "$OUTPUT" 2>/dev/null || true)
GOT_TYPE=$("$BLKID" -p -o value -s TYPE "$OUTPUT" 2>/dev/null || true)
if [ "$GOT_LABEL" != "$LABEL" ]; then
	rm -f "$OUTPUT"
	die "blkid label mismatch: got '$GOT_LABEL', expected '$LABEL'"
fi
if [ "$GOT_TYPE" != "ext4" ]; then
	rm -f "$OUTPUT"
	die "blkid type mismatch: got '$GOT_TYPE', expected 'ext4'"
fi
if ! "$FSCK" -fn "$OUTPUT" >/dev/null 2>&1; then
	"$FSCK" -fn "$OUTPUT" || true
	rm -f "$OUTPUT"
	die "fsck validation failed for $OUTPUT"
fi

say "OK: $OUTPUT"
say "blkid: LABEL=$GOT_LABEL TYPE=$GOT_TYPE size_bytes=$(stat -c %s "$OUTPUT") fsck=clean"
