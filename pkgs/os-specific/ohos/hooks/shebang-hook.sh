# shellcheck shell=bash
# HarmonyOS hangs in execve() when a script's interpreter is not a system
# binary: the kernel spins and the exec never completes, whether the
# interpreter is a Nix-built bash or any other self-signed program. Executing
# that interpreter directly works, and so does a system interpreter such as
# /usr/bin/env, which then execs the real one directly.
#
# So rewrite "#!/nix-store/path/interp" to "#!/usr/bin/env /nix-store/path/interp"
# when interp is an AArch64 program, i.e. the script is meant for the device.
# toybox env has no -S, so a shebang argument cannot follow; for bash and sh
# it becomes a `set` line instead (makeWrapper writes "#!.../bash -e").
#
# This runs as an exit hook, after a successful build, so it also covers
# derivations that only have a buildCommand (writeShellScript, runCommand).
# Set dontOhosPatchShebangs=1 to skip a derivation.
#
# Builds on the device also run scripts during the build (configure, ...)
# after patchShebangs has pointed them at the store, so patchShebangs is
# wrapped too: the files it patched get the same treatment right away.

exitHooks+=(_ohosPatchShebangs)
# After all setup hooks, so that patchShebangs is defined.
postHooks+=(_ohosWrapPatchShebangs)

_ohosWrapPatchShebangs() {
    declare -F patchShebangs > /dev/null || return 0
    declare -F _ohosOrigPatchShebangs > /dev/null && return 0
    eval "_ohosOrigPatchShebangs()$(declare -f patchShebangs | tail -n +2)"
    patchShebangs() {
        _ohosOrigPatchShebangs "$@" || return
        [ -z "${dontOhosPatchShebangs-}" ] || return 0
        local arg file
        for arg in "$@"; do
            case "$arg" in
                --build | --host | --update | --) continue ;;
            esac
            [ -e "$arg" ] || continue
            while IFS= read -r -d '' file; do
                _ohosPatchShebang "$file" || return 1
            done < <(find "$arg" -type f -perm -0100 -print0)
        done
    }
}

_ohosPatchShebang() {
    local file="$1" magic line rest interp args new tmp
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
    if [ -n "$args" ]; then
        case "${interp##*/}" in
            bash | sh) ;;
            *)
                echo "ohos-shebangs: warning: cannot keep shebang argument '$args' in $file" >&2
                return 0
                ;;
        esac
    fi
    if [ "${#new}" -gt 255 ]; then
        echo "ohos-shebangs: $file: shebang longer than the kernel accepts: $new" >&2
        return 1
    fi
    tmp=$(mktemp "$file.ohos-shebang.XXXXXX")
    {
        printf '%s\n' "$new"
        if [ -n "$args" ]; then
            printf 'set %s\n' "$args"
        fi
        tail -n +2 "$file"
    } > "$tmp"
    chmod --reference="$file" "$tmp"
    # Keep the timestamp, as patchShebangs does, so make does not think
    # generated files are out of date.
    touch --reference="$file" "$tmp"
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
        done < <(find "$dir" -type f -perm -0100 -print0)
    done
}
