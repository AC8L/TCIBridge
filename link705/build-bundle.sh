#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-3-Clause
#
# link705/build-bundle.sh VERSION OUT
#
# Builds what a Link705 card (https://github.com/AC8L/Link705) installs as
# "TCIBridge (beta)" from its TCI tab, into OUT:
#
#   link705-tcibridge-<VERSION>-arm64.tar.gz   one folder of that name:
#       tci-bridge                 this branch
#       hamlib/bin/rigctl          Hamlib with the Lab599 TX-500MP (model
#       hamlib/bin/rigctld         2060), the library linked into each
#       LICENSE.TCIBridge, THIRD-PARTY-LICENSES.txt
#       hamlib/COPYING, hamlib/COPYING.LIB
#       SOURCES                    the two commits this was built from
#   SHA256SUMS                     that file's checksum
#
# VERSION is TCIBridge's version with the card's build number, as
# 1.0.6-link705.1. The card installs one version, with the checksum its own
# release names, so a file made here is used only once a Link705 release
# points at it.
#
# Run inside Debian 13 (trixie) for arm64, the system of the card's image, as
# root (it installs the build tools with apt):
#
#   docker run --rm --platform linux/arm64 -v "$PWD":/src:ro -v "$PWD/out":/out \
#     debian:trixie bash /src/link705/build-bundle.sh 1.0.6-link705.1 /out
#
# Hamlib is Sardar Azari AC8L's branch for Hamlib pull request 2441, at one
# commit: when Hamlib has the radio in a release this goes back to Hamlib's own.
set -euo pipefail

HAMLIB_REPO=https://github.com/AC8L/Hamlib.git
HAMLIB_COMMIT=7fb4b57917b9d50cec2aee4f5a040e2f369edbb8

die() { echo "build-bundle: $1" >&2; exit 1; }
[ $# -eq 2 ] || { echo "usage: build-bundle.sh VERSION OUT" >&2; exit 2; }
version=$1 out=$2
[[ "$version" =~ ^[0-9]{1,4}(\.[0-9]{1,4}){0,3}-link705\.[0-9]{1,4}$ ]] || die "VERSION is not of the form 1.0.6-link705.1: $version"
[ -d "$out" ] || die "$out is not a directory"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ "$(dpkg --print-architecture 2>/dev/null)" = arm64 ] || die "this is not Debian for arm64"
# shellcheck disable=SC1091
[ "$(. /etc/os-release && echo "${VERSION_CODENAME:-}")" = trixie ] || die "this is not Debian 13 (trixie), the system of the card's image"
his=$(sed -nE 's/^project\(tci-bridge[[:space:]]+VERSION[[:space:]]+([^[:space:]]+).*/\1/p' "$here/CMakeLists.txt")
[ "${version%%-link705.*}" = "$his" ] || die "VERSION $version does not start with this source's version, $his"

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends build-essential cmake git ca-certificates \
  autoconf automake libtool pkg-config >/dev/null

work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT

# Hamlib, at the one commit, with the library linked into rigctl and rigctld:
# the card's own Hamlib (Debian's) is not touched and is not needed.
git init -q "$work/hamlib"
git -C "$work/hamlib" fetch -q --depth 1 "$HAMLIB_REPO" "$HAMLIB_COMMIT"
git -C "$work/hamlib" checkout -q --detach FETCH_HEAD
[ "$(git -C "$work/hamlib" rev-parse HEAD)" = "$HAMLIB_COMMIT" ] || die "Hamlib is not at $HAMLIB_COMMIT"
(
  cd "$work/hamlib"
  ./bootstrap >"$work/hamlib-bootstrap.log" 2>&1 || { tail -n 30 "$work/hamlib-bootstrap.log" >&2; exit 1; }
  ./configure --prefix="$work/hamlib-inst" --enable-static --disable-shared --without-cxx-binding \
    --without-libusb --without-readline >"$work/hamlib-configure.log" 2>&1 || { tail -n 30 "$work/hamlib-configure.log" >&2; exit 1; }
  make -j"$(nproc)" >"$work/hamlib-make.log" 2>&1 || { tail -n 30 "$work/hamlib-make.log" >&2; exit 1; }
  make install >"$work/hamlib-install.log" 2>&1 || { tail -n 30 "$work/hamlib-install.log" >&2; exit 1; }
) || die "Hamlib did not build"
"$work/hamlib-inst/bin/rigctl" -l | grep -q -E '^[[:space:]]*2060[[:space:]]+Lab599[[:space:]]+TX-500MP' ||
  die "the Hamlib built here does not list model 2060, Lab599 TX-500MP"

# tci-bridge. The source may be mounted read-only: built outside it.
cmake -S "$here" -B "$work/build" -DCMAKE_BUILD_TYPE=Release >"$work/cmake.log" 2>&1 || { tail -n 30 "$work/cmake.log" >&2; die "cmake failed"; }
cmake --build "$work/build" -j"$(nproc)" >"$work/build.log" 2>&1 || { tail -n 30 "$work/build.log" >&2; die "tci-bridge did not build"; }

top="link705-tcibridge-$version-arm64"
mkdir -p "$work/$top/hamlib/bin"
install -m 755 "$work/build/tci-bridge" "$work/$top/tci-bridge"
install -m 755 "$work/hamlib-inst/bin/rigctl" "$work/hamlib-inst/bin/rigctld" "$work/$top/hamlib/bin/"
strip "$work/$top/tci-bridge" "$work/$top/hamlib/bin/rigctl" "$work/$top/hamlib/bin/rigctld"
install -m 644 "$here/LICENSE" "$work/$top/LICENSE.TCIBridge"
install -m 644 "$here/THIRD-PARTY-LICENSES.txt" "$work/$top/THIRD-PARTY-LICENSES.txt"
install -m 644 "$work/hamlib/COPYING" "$work/hamlib/COPYING.LIB" "$work/$top/hamlib/"
# (The source may belong to another user here: a mounted folder.)
commit=$(git -c safe.directory="$here" -C "$here" rev-parse HEAD 2>/dev/null || echo "${GITHUB_SHA:-unknown}")
cat > "$work/$top/SOURCES" <<SOURCES
TCIBridge for Link705, $version

tci-bridge: TCIBridge by Chris Olson AC9KH (BSD-3-Clause, LICENSE.TCIBridge),
  https://github.com/AC8L/TCIBridge, branch link705, commit $commit

hamlib/bin/rigctl, hamlib/bin/rigctld: Hamlib (the programs GPL-2.0-or-later,
  hamlib/COPYING; the library LGPL-2.1-or-later, hamlib/COPYING.LIB),
  $HAMLIB_REPO, commit $HAMLIB_COMMIT
  (Hamlib pull request 2441, the Lab599 TX-500MP as model 2060)

Built in Debian 13 (trixie) for arm64 by link705/build-bundle.sh of the first.
SOURCES

# One file, the same bytes for the same sources: names in order, no owner,
# one time for every member.
stamp=$(git -c safe.directory="$here" -C "$here" log -1 --format=%ct 2>/dev/null || echo 0)
find "$work/$top" -exec touch -h -d "@$stamp" {} +
tar --sort=name --owner=0 --group=0 --numeric-owner -C "$work" -cf - "$top" | gzip -n -9 > "$out/$top.tar.gz"
(cd "$out" && sha256sum "$top.tar.gz" > SHA256SUMS)
echo "built $out/$top.tar.gz"
cat "$out/SHA256SUMS"
ls -l "$work/$top" "$work/$top/hamlib/bin"
