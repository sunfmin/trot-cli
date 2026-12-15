#!/bin/sh
# tide-cli skeleton 27, 519caef513842330: tide-cli upgrade rewrites this file while the hash matches the rest of it; delete this line to keep your edits.
# The scratch directories the tests leave (scratch/scratch.mbt makes and
# removes each one): gate.sh lists them before the tests and checks after.
#
#   scratch-left.sh list            each of this user's entries in /tmp named
#                                   with scratch.mbt's prefix, one a line
#   scratch-left.sh check <before>  fails naming each entry not in <before>
#                                   whose maker has ended
#   scratch-left.sh sweep           removes each entry whose maker has ended,
#                                   naming it on stderr: what a run ended by
#                                   a signal (its limit) left, as no defer
#                                   of its tests ran. All leave /tmp at
#                                   once, renamed into _build/scratch-left,
#                                   then are removed: a limit's SIGKILL
#                                   follows its SIGTERM by 2 s, which
#                                   removing them one by one outlasts on a
#                                   loaded host. What one cut short left
#                                   there, the next removes
#
# An entry's name is <prefix><name>.<pid>.<random>, the pid its maker's: one
# whose maker still runs is another run's, in progress (a gate beside this
# one), and is not counted.
set -eu
cd "$(dirname "$0")/.."
prefix=$(sed -n 's/^pub let prefix : String = "\(.*\)"$/\1/p' scratch/scratch.mbt)
[ -n "$prefix" ] || {
    echo "scratch-left: no prefix in scratch/scratch.mbt" >&2
    exit 1
}
# A glob, not find: find fails, naming it, on an entry another run removes
# while it reads /tmp (24 of 300 runs beside a loop making and removing one
# entry, on 2026-12-15; this list, 0 of 300); a glob only names what it
# read, and -O asks each now.
list() {
    for path in /tmp/"$prefix"*; do
        if [ -O "$path" ]; then echo "$path"; fi
    done | sort
}
# The paths read, each whose maker (the pid in its name) has ended and
# that is still there: asked after the maker, as a maker ending between
# the list and this (another gate's test) has removed its own by then.
ended() {
    while IFS= read -r path; do
        pid=${path%.*} && pid=${pid##*.}
        if [ -n "${pid##*[!0-9]*}" ]; then
            kill -0 "$pid" 2>/dev/null || [ ! -e "$path" ] || echo "$path"
        else
            echo "$path"
        fi
    done
}
aside=_build/scratch-left
mount_of() { df -P "$1" | awk 'END { print $NF }'; }
case "${1:-}" in
list) list ;;
check)
    left=$(list | comm -13 "$2" - | ended)
    [ -z "$left" ] || {
        echo "scratch-left: the tests left these in /tmp; make each with @scratch.with_dir, which removes it:" >&2
        printf '%s\n' "$left" >&2
        exit 1
    }
    ;;
sweep)
    set --
    while IFS= read -r path; do
        [ -n "$path" ] || continue
        echo "scratch-left: removing $path, its maker ended" >&2
        set -- "$@" "$path"
    done <<LEFT
$(list | ended)
LEFT
    # On another file system a move is a copy, slower than removing.
    if [ $# -gt 0 ] && [ "$(mount_of /tmp)" = "$(mount_of .)" ]; then
        mkdir -p "$aside"
        # One another sweep took first is gone: no failure of this one.
        mv "$@" "$aside/" 2>/dev/null || :
    fi
    rm -rf "$@" "$aside"
    ;;
*)
    echo "usage: scratch-left.sh list | check <before> | sweep" >&2
    exit 2
    ;;
esac
