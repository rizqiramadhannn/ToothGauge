#!/bin/bash
set -euo pipefail

case "$#:${1:-}" in
    0:|1:--universal) ;;
    *) echo "Usage: $0 [--universal]" >&2; exit 2 ;;
esac

root="$(cd "$(dirname "$0")/.." && pwd -P)"
dist="$root/dist"
build="$root/.build"
mkdir -p "$build" "$dist"

# Keep multiple invocations from replacing each other's release files.
if [[ "${TOOTHGAUGE_LOCK_ROOT:-}" != "$root" ]]; then
    exec /usr/bin/lockf -k "$build/package.lock" /usr/bin/env TOOTHGAUGE_LOCK_ROOT="$root" \
        /bin/bash "$root/scripts/build-app.sh" "$@"
fi

stage="$(mktemp -d "$dist/.package.XXXXXXXX")"
app="$stage/ToothGauge.app"
contents="$app/Contents"
cleanup() {
    if [[ -d "$stage/previous.app" && ! -e "$dist/ToothGauge.app" ]]; then
        mv "$stage/previous.app" "$dist/ToothGauge.app"
    fi
    rm -rf "$stage"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

mkdir -p "$contents/MacOS" "$contents/Resources"
export COPYFILE_DISABLE=1
export CLANG_MODULE_CACHE_PATH="$build/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
swift_options=(--package-path "$root" --scratch-path "$build/package" --cache-path "$build/cache"
               --config-path "$build/config" --security-path "$build/security" -c release)

build_binary() {
    swift build "${swift_options[@]}" "$@" --product ToothGauge >&2 || return
    local bin_path
    bin_path="$(swift build "${swift_options[@]}" "$@" --show-bin-path)" || return
    printf '%s\n' "$bin_path/ToothGauge"
}

binary="$contents/MacOS/ToothGauge"
if [[ "${1:-}" == "--universal" ]]; then
    arm_binary="$(build_binary --triple arm64-apple-macosx13.0)"
    # Some SwiftPM versions share the release output path between triples.
    /usr/bin/install -m 755 "$arm_binary" "$stage/arm64"
    intel_binary="$(build_binary --triple x86_64-apple-macosx13.0)"
    /usr/bin/lipo -create "$stage/arm64" "$intel_binary" -output "$binary"
    architectures=" $(/usr/bin/lipo -archs "$binary") "
    if [[ "$architectures" != *" arm64 "* || "$architectures" != *" x86_64 "* ]]; then
        echo "Unexpected release architectures:$architectures" >&2
        exit 1
    fi
else
    host_binary="$(build_binary)"
    /usr/bin/install -m 755 "$host_binary" "$binary"
fi

/usr/bin/install -m 644 "$root/Resources/Info.plist" "$contents/Info.plist"
/usr/bin/install -m 644 "$root/Resources/ToothGauge.icns" "$contents/Resources/ToothGauge.icns"
/usr/bin/plutil -lint "$contents/Info.plist"
/usr/bin/codesign --force --sign - --timestamp=none "$app"
/usr/bin/codesign --verify --strict --all-architectures --verbose "$app"

(
    cd "$stage"
    /usr/bin/zip -q -X -r ToothGauge.zip ToothGauge.app
    /usr/bin/unzip -tq ToothGauge.zip
)

if [[ -e "$dist/ToothGauge.app" ]]; then
    mv "$dist/ToothGauge.app" "$stage/previous.app"
fi
mv "$app" "$dist/ToothGauge.app"
if ! mv -f "$stage/ToothGauge.zip" "$dist/ToothGauge.zip"; then
    mv "$dist/ToothGauge.app" "$app"
    exit 1
fi
printf 'Built %s and %s\n' "$dist/ToothGauge.app" "$dist/ToothGauge.zip"
