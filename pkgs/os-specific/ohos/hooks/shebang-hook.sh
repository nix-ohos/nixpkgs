# shellcheck shell=bash
# HarmonyOS hangs in execve() if a script's shebang names a non-system
# interpreter. For device scripts, use the system /usr/bin/env to exec the
# store interpreter. Toybox env has no -S, so short bash/sh options become a
# set line, and other arguments need a /bin/sh wrapper and a hidden script.
# A wrapped script cannot be sourced.
# This exit hook also covers buildCommand-only derivations. Set
# dontOhosPatchShebangs=1 to skip it. The ../exec preload handles native builds.

exitHooks+=(_ohosPatchShebangs)

_ohosPatchShebang() {
    local file="$1" magic line rest interp args new tmp script=
    local shortOpts=$'^-[a-zA-Z]+([ \t]+-[a-zA-Z]+)*$'
    magic=$(head -c 2 "$file" 2>/dev/null) || return 0
    [ "$magic" = "#!" ] || return 0
    IFS= read -r line < "$file" || [ -n "$line" ] || return 0
    rest=${line#\#!}
    rest=${rest#"${rest%%[! $'\t']*}"}
    interp=${rest%%[ $'\t']*}
    case "$interp" in
        "$NIX_STORE"/*) ;;
        *) return 0 ;;
    esac
    # Only scripts meant for the device: some outputs carry scripts that run
    # on the build machine (curl-config, ...), and the build sandbox has no
    # /usr/bin/env. Tell them apart by the interpreter's ELF machine.
    [ -f "$interp" ] || return 0
    [ "$(od -An -tx1 -N4 "$interp" | tr -d ' \n')" = 7f454c46 ] || return 0
    [ "$(od -An -tu2 -j18 -N2 "$interp" | tr -d ' \n')" = 183 ] || return 0
    args=${rest#"$interp"}
    args=${args#"${args%%[! $'\t']*}"}
    args=${args%"${args##*[! $'\t']}"}
    new="#!/usr/bin/env $interp"
    if [[ -n "$args" && ( ! ${interp##*/} =~ ^(bash|sh)$ || ! $args =~ $shortOpts ) ]]; then
        script="${file%/*}/.${file##*/}-ohos-shebang"
        if [[ -e "$script" || -L "$script" ]]; then
            echo "ohos-shebangs: $file: hidden script already exists: $script" >&2
            return 1
        fi
        new='#!/bin/sh'
    fi
    if [ "${#new}" -gt 255 ]; then
        echo "ohos-shebangs: $file: shebang longer than the kernel accepts: $new" >&2
        return 1
    fi
    tmp=$(mktemp "$file.ohos-shebang.XXXXXX") || return 1
    if [ -n "$script" ]; then
        printf "%s\nexec '%s' '%s' '%s' \"\$@\"\n" "$new" \
            "${interp//\'/\'\\\'\'}" "${args//\'/\'\\\'\'}" "${script//\'/\'\\\'\'}" > "$tmp" || return 1
    else
        {
            printf '%s\n' "$new"
            if [ -n "$args" ]; then
                printf 'set %s\n' "$args"
            fi
            tail -n +2 "$file"
        } > "$tmp" || return 1
    fi
    chmod --reference="$file" "$tmp" || return 1
    # Keep the timestamp, as patchShebangs does, so make does not think
    # generated files are out of date.
    touch --reference="$file" "$tmp" || return 1
    if [ -n "$script" ]; then
        mv -T "$file" "$script" || return 1
    fi
    mv -f "$tmp" "$file"
}

_ohosPatchShebangs() {
    [ -z "${dontOhosPatchShebangs-}" ] || return 0
    local output dir file
    for output in $(getAllOutputNames); do
        dir="${!output}"
        [ -e "$dir" ] || continue
        while IFS= read -r -d '' file; do
            if ! _ohosPatchShebang "$file"; then
                echo "ohos-shebangs: failed on $file" >&2
                exit 1
            fi
        done < <(find "$dir" -type f -perm -0100 ! -name '.*-ohos-shebang' -print0)
    done
}
