#!/bin/sh
# Installs carbium from the cli-v<version> release of carbium-sh/carbium-js into the runner's tool cache and puts it
# on PATH for the steps after the action. The binary must match its one line in the release's SHA256SUMS and print
# its own version before anything is installed.
#
# SETUP_CARBIUM_VERSION  0.1.0, v0.1.0, cli-v0.1.0, or latest (the latest carbium on npm)
# CARBIUM_DOWNLOAD_BASE  an https mirror of https://github.com/carbium-sh/carbium-js/releases/download
set -eu

fail() {
	printf '::error title=setup-carbium::%s\n' "$*"
	exit 1
}
get() { curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o "$2" "$1"; }

base=${CARBIUM_DOWNLOAD_BASE:-https://github.com/carbium-sh/carbium-js/releases/download}
base=${base%/}
case $base in https://*) ;; *) fail "CARBIUM_DOWNLOAD_BASE must be an https:// URL" ;; esac
case ${RUNNER_OS:-} in
Linux) os=linux ;;
macOS) os=darwin ;;
Windows) os=windows ;;
*) fail "no carbium binary for runner.os ${RUNNER_OS:-unset}" ;;
esac
case ${RUNNER_ARCH:-} in
X64) arch=x64 ;;
ARM64) arch=arm64 ;;
*) fail "no carbium binary for runner.arch ${RUNNER_ARCH:-unset}" ;;
esac
libc='' exe=''
if [ "$os" = linux ]; then case $(ldd --version 2>&1 || :) in *musl*) libc=-musl ;; esac; fi
[ "$os" != windows ] || exe=.exe
asset=carbium-$os-$arch$libc$exe
command -v curl >/dev/null 2>&1 || fail "this action needs curl on the runner"

cache=${RUNNER_TOOL_CACHE:?} temp=${RUNNER_TEMP:?}
if [ "$os" = windows ]; then cache=$(cygpath -u "$cache") temp=$(cygpath -u "$temp"); fi
mkdir -p "$temp"
tmp=$(mktemp -d "$temp/setup-carbium.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT PIPE TERM

v=${SETUP_CARBIUM_VERSION:-latest}
if [ "$v" = latest ]; then
	get https://registry.npmjs.org/-/package/carbium/dist-tags "$tmp/tags" ||
		fail "cannot read the latest version from registry.npmjs.org; set the version input"
	v=$(sed -n 's/.*"latest" *: *"\([^"]*\)".*/\1/p' "$tmp/tags")
fi
v=${v#cli-v}
v=${v#v}
case $v in '' | *[!0-9A-Za-z.-]*) fail "not a version: '$(printf '%s' "$v" | LC_ALL=C tr -c ' -~' '?')'" ;; esac
printf '%s\n' "$v" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?' || fail "not a version: $v"

dir=$cache/carbium/$v/$arch$libc
bin=$dir/carbium$exe
if [ -f "$dir.complete" ] && [ -x "$bin" ]; then
	echo "carbium $v is in the tool cache: $bin"
else
	url=$base/cli-v$v
	echo "installing carbium $v ($asset) from $url"
	get "$url/SHA256SUMS" "$tmp/SHA256SUMS" || fail "cannot download $url/SHA256SUMS"
	want=$(awk -v f="$asset" '$2 == f || $2 == "*" f { n++; h = $1 }
		END { if (n == 1 && length(h) == 64 && h !~ /[^0-9a-f]/) print h }' "$tmp/SHA256SUMS")
	[ -n "$want" ] || fail "SHA256SUMS of $v has no single valid line for $asset"
	new=$tmp/carbium$exe
	get "$url/$asset" "$new" || fail "cannot download $url/$asset"
	if command -v sha256sum >/dev/null 2>&1; then got=$(sha256sum "$new"); else got=$(shasum -a 256 "$new") || fail "this action needs sha256sum or shasum"; fi
	got=${got%% *}
	[ "$got" = "$want" ] || fail "checksum mismatch for $asset: SHA256SUMS says $want, the download is $got"
	chmod 755 "$new"
	ran=$("$new" --version </dev/null 2>&1) ||
		fail "the downloaded binary does not run here: $(printf '%s\n' "$ran" | head -n 1)${libc:+ (on Alpine: apk add libstdc++ libgcc)}"
	ran=$(printf '%s' "$ran" | tr -d '\r')
	[ "$ran" = "$v" ] || fail "the downloaded binary reports '$ran', not $v"
	rm -rf "$dir" "$dir.complete"
	mkdir -p "$dir"
	mv -f "$new" "$bin"
	touch "$dir.complete"
	echo "installed $bin (sha256 $got)"
fi
if [ "$os" = windows ]; then dir=$(cygpath -w "$dir") bin=$(cygpath -w "$bin"); fi
printf '%s\n' "$dir" >>"${GITHUB_PATH:?}"
printf 'version=%s\npath=%s\n' "$v" "$bin" >>"${GITHUB_OUTPUT:?}"
