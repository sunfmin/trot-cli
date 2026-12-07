#!/bin/sh
# One version of trot-cli, for macOS arm64 only, released as tide-cli is
# (tide-cli's ADR 0006): this repo builds it; sunfmin/homebrew-tap's release
# workflow, run with `archs=arm64`, signs, notarizes and publishes it.
# factorium.toml's cut step runs `packaging/release.sh cut $FACTORIUM_VERSION`
# in a worktree at the base's tip, then factorium tags what it left at HEAD
# and `brew upgrade`s the formula.
#
#   release.sh build <vX.Y.Z[-pre]> <outdir>
#                             install the moon .moon-version pins when
#                             $HOME/.moon/bin has none (the tap's runner has
#                             none) and update its registry index, build
#                             cmd/main for native with the tag's version
#                             stamped (RELEASE_VERSION, read by
#                             scripts/version.sh; moon.mod is not edited), check
#                             it is arm64 and `trot-cli --version` says it:
#                             <outdir> holds `trot-cli` and the formula
#                             `trot-cli.rb`, its url and sha256 left as @URL@
#                             and @SHA256@ for the tap to fill in. Signs
#                             nothing, needs no secret.
#   release.sh cut <vX.Y.Z>   build, push the tag to origin, run the tap's
#                             release.yml on it and wait for that run, bounded
#                             (RELEASE_WAIT_LIMIT seconds from its start,
#                             default 2400); a failing `gh run list` / `gh run
#                             view` is asked again until then, and a run still
#                             unfinished when the cut fails is cancelled.
#                             Publishes nothing from this host
set -eu
cd "$(dirname "$0")/.."
PATH="$HOME/.moon/bin:$PATH"
export PATH

NAME=trot-cli
REPO=https://github.com/sunfmin/$NAME
TAP=sunfmin/homebrew-tap
ARCHS=arm64
# The installer at cli.moonbitlang.com names a toolchain by moonc's version;
# .moon-version holds moon's. build checks the one it installs says what
# .moon-version holds.
MOONC=1.0.0-rc1+3c0520448
# The binary's version, written by cmd/main's pre-build; moon does not run it
# again when only RELEASE_VERSION changes, so build removes it before and
# after.
STAMP=cmd/main/version.mbt

usage() {
    echo "usage: release.sh build <vX.Y.Z[-pre]> <outdir> | cut <vX.Y.Z>" >&2
    exit 2
}

# check_tag <tag> [pre]: a version tag vX.Y.Z (with pre, vX.Y.Z-<pre> too),
# or usage.
check_tag() {
    pattern='^v[0-9]+\.[0-9]+\.[0-9]+$'
    [ -z "${2:-}" ] || pattern='^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$'
    printf '%s\n' "$1" | grep -Eq "$pattern" || usage
}

# moon_installed: the moon .moon-version pins, at $HOME/.moon/bin, installed
# there when it has none. A fresh install's registry index predates modules
# moon.mod may name, so it is brought up to date (`moon update`) at once; a
# moon already here keeps the index it has, which the gate's builds use.
moon_installed() {
    want=$(cat .moon-version)
    if ! command -v moon >/dev/null 2>&1; then
        echo "release: no moon at $HOME/.moon/bin, installing moonc $MOONC" >&2
        moon_home=$HOME/.moon
        installer=$(mktemp -d)
        curl -fsSL https://cli.moonbitlang.com/install/unix.sh -o "$installer/install.sh"
        # A HOME of its own: the installer appends to the shell's rc files.
        HOME=$installer MOON_HOME=$moon_home bash "$installer/install.sh" "$MOONC" >&2
        rm -rf "$installer"
        moon update >&2
    fi
    have=$(moon version)
    [ "$have" = "$want" ] || {
        echo "release: moon is '$have', .moon-version pins '$want'" >&2
        exit 1
    }
}

# build <release or empty> <outdir>: the binary and the formula in <outdir>;
# answers (in $version) the version the binary says. An empty release builds
# the development form.
build() {
    moon_installed
    if [ -n "$1" ]; then export RELEASE_VERSION="$1"; else unset RELEASE_VERSION; fi
    rm -f "$STAMP"
    built=$(moon build --target native --release cmd/main) || {
        rm -f "$STAMP"
        exit 1
    }
    rm -f "$STAMP"
    exe=$(printf '%s\n' "$built" | sed -n 's/^.* native  *\(\/.*main\.exe\)$/\1/p')
    [ -f "$exe" ] || {
        echo "release: moon build named no main.exe: $built" >&2
        exit 1
    }
    rm -rf "$2"
    mkdir -p "$2"
    cp "$exe" "$2/$NAME"
    archs=$(lipo -archs "$2/$NAME")
    [ "$archs" = "$ARCHS" ] || {
        echo "release: $2/$NAME holds '$archs', not '$ARCHS'" >&2
        exit 1
    }
    version=$("$2/$NAME" --version | sed "s/^$NAME //")
    [ -z "$1" ] || [ "$version" = "$1" ] || {
        echo "release: $2/$NAME --version says '$NAME $version', not '$NAME $1'" >&2
        exit 1
    }
    desc=$(sed -n 's/^description = "\(.*\)"$/\1/p' moon.mod)
    cat >"$2/$NAME.rb" <<FORMULA
class TrotCli < Formula
  desc "$desc"
  homepage "$REPO"
  url "@URL@"
  sha256 "@SHA256@"
  version "$version"

  depends_on arch: :arm64
  depends_on :macos

  def install
    bin.install "$NAME"
  end

  test do
    assert_equal "$NAME #{version}", shell_output("#{bin}/$NAME --version").strip
  end
end
FORMULA
    ruby -c "$2/$NAME.rb" >/dev/null
}

# finish: what the cut leaves when it ends, however it ends. A run it
# dispatched and did not see finish is cancelled first, so it does not go on
# to fail on a tag taken away; then a tag this cut pushed is taken away.
tmp=
pending=
pushed=
finish() {
    rm -rf "$tmp"
    if [ -n "$pending" ]; then
        echo "release: cancelling run $pending" >&2
        gh run cancel "$pending" -R "$TAP" >&2 || true
    fi
    [ -z "$pushed" ] || git push --quiet origin ":refs/tags/$tag"
}

# push_tag <tag>: origin has <tag> on HEAD. factorium's own tag step tags
# HEAD after the cut and fails on a tag origin already holds, so a tag this
# cut pushed is taken away again when the cut ends (finish).
push_tag() {
    head=$(git rev-parse HEAD)
    # An annotated tag's peeled line (^{}) comes after it: the last line is the commit.
    there=$(git ls-remote origin "refs/tags/$1" "refs/tags/$1^{}" | tail -n1 | cut -f1)
    if [ -z "$there" ]; then
        git push --quiet origin "$head:refs/tags/$1"
        pushed=yes
    elif [ "$there" != "$head" ]; then
        echo "release: origin's $1 is on $there, not HEAD ($head)" >&2
        exit 1
    fi
}

# latest_run <tag>: the id of the newest run of the tap's release.yml on
# trot-cli <tag>, or nothing.
latest_run() {
    gh run list -R "$TAP" --workflow release.yml --event workflow_dispatch --limit 50 \
        --json databaseId,displayTitle \
        --jq "[.[] | select(.displayTitle == \"$NAME $1\") | .databaseId] | max // empty"
}

case "${1:-}" in
build)
    [ $# -eq 3 ] || usage
    check_tag "$2" pre
    build "${2#v}" "$3"
    echo "release: built $NAME $version, $ARCHS, in $3"
    exit 0
    ;;
cut) [ $# -eq 2 ] || usage ;;
*) usage ;;
esac
check_tag "$2"
tag=$2
started=$(date +%s)
limit=${RELEASE_WAIT_LIMIT:-2400}

# Built here first: a tag goes out only on a commit that builds at its version.
tmp=$(mktemp -d)
trap finish EXIT
build "${tag#v}" "$tmp/dist"
before=$(latest_run "$tag")
push_tag "$tag"
gh workflow run release.yml -R "$TAP" -f repo="$NAME" -f "tag=$tag" -f "archs=$ARCHS"

run=
while :; do
    # A failing gh (seen: HTTP 500) is asked again, within the limit.
    run=$(latest_run "$tag") || run=
    [ -n "$run" ] && [ "$run" != "$before" ] && break
    [ $(($(date +%s) - started)) -lt "$limit" ] || {
        echo "release: no release.yml run of $NAME $tag in $TAP after ${limit}s" >&2
        exit 1
    }
    sleep 5
done
pending=$run
echo "release: waiting for https://github.com/$TAP/actions/runs/$run"
while :; do
    state=$(gh run view "$run" -R "$TAP" --json status,conclusion --jq '.status + " " + .conclusion') ||
        state="unknown (gh run view failed)"
    case "$state" in
    "completed success")
        pending=
        break
        ;;
    completed*)
        pending=
        echo "release: run $run of $NAME $tag ended '$state'" >&2
        gh run view "$run" -R "$TAP" --log-failed >&2 || true
        exit 1
        ;;
    esac
    [ $(($(date +%s) - started)) -lt "$limit" ] || {
        echo "release: run $run of $NAME $tag still '$state' after ${limit}s: gh run view $run -R $TAP" >&2
        exit 1
    }
    sleep 15
done
echo "release: $NAME $tag is published ($(($(date +%s) - started))s)"
