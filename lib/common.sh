# shellcheck shell=bash
# Shared by the scripts in bin/ and scripts/.

BUILDPACK_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=lib/versions.sh
. "$BUILDPACK_DIR/lib/versions.sh"

step() { echo "-----> $*"; }
info() { echo "       $*"; }
warn() { echo "       **WARNING** $*"; }
fail() { echo "       **ERROR** $*" >&2; exit 1; }

indent() { sed -u 's/^/       /'; }

download() { # url file
  curl --fail --silent --show-error --location --retry 3 --connect-timeout 20 \
    --output "$2" "$1" || fail "Could not download $1"
}

verify() { # file sha256
  local actual
  actual=$(sha256sum "$1" | cut -d' ' -f1)
  [ "$actual" = "$2" ] || fail "Checksum mismatch for $(basename "$1"): expected $2, got $actual"
}

# The version to install: $BLOOD_VERSION, else the project's toolchain pin, else the default.
blood_version() { # build_dir
  local version=${BLOOD_VERSION:-} file
  for file in workspace.blood package.blood; do
    [ -z "$version" ] && [ -f "$1/$file" ] || continue
    version=$(sed -nE 's/^[^/]*\btoolchain:[[:space:]]*"([^"]*)".*/\1/p' "$1/$file" | head -n 1)
  done
  version=${version:-$DEFAULT_BLOOD_VERSION}
  [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Blood version must look like 0.0.26, got '$version'"
  echo "$version"
}

blood_archive() { echo "blood-$1-linux-x86_64.tar.gz"; }
clang_archive() { echo "clang-$CLANG_VERSION-slim-x86_64.tar.gz"; }

fetch_blood() { # version file
  local archive sha tmp=$2.part
  archive=$(blood_archive "$1")
  sha=$(awk -v v="$1" '$1 == v { print $2 }' <<<"$BLOOD_SHA256S")
  if [ -z "$sha" ]; then
    download "$BLOOD_RELEASES/v$1/SHA256SUMS.txt" "$tmp"
    sha=$(awk -v f="$archive" '$2 == f { print $1 }' "$tmp")
    [ -n "$sha" ] || fail "Blood $1 has no published checksum for $archive"
  fi
  download "$BLOOD_RELEASES/v$1/$archive" "$tmp"
  verify "$tmp" "$sha"
  mv "$tmp" "$2"
}

# LLVM's archive is about 1 GB. Keep only the compiler, the linker and Clang's own headers.
fetch_clang() { # file
  local work major=${CLANG_VERSION%%.*}
  work=$(mktemp -d)
  download "$CLANG_URL" "$work/llvm.tar.xz"
  verify "$work/llvm.tar.xz" "$CLANG_SHA256"
  mkdir "$work/clang"
  tar -xJf "$work/llvm.tar.xz" -C "$work/clang" --strip-components=1 --no-same-owner --wildcards \
    '*/bin/clang' "*/bin/clang-$major" '*/bin/lld' '*/bin/ld.lld' "*/lib/clang/$major/include"
  tar -czf "$1.part" -C "$work/clang" .
  mv "$1.part" "$1"
  rm -rf "$work"
}
