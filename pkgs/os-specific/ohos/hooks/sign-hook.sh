# shellcheck shell=bash
# Prepares the ELF executables and shared objects in the outputs for
# HarmonyOS, after all other fixups:
#  1. drops the libc stub directory from their RUNPATH, and any other mention
#     of it: the system's dynamic linker is the libc, so the stub is only
#     needed for linking and must not become a runtime dependency;
#  2. signs them, since HarmonyOS only runs signed ELF files. This must come
#     last: any later change to a file invalidates its signature.
# Set dontOhosSign=1 to skip a derivation.
#
# It only needs binary-sign-tool, patchelf, grep, sed and od on PATH (and
# objcopy to replace a signature), so that the bootstrap stages of
# pkgs/stdenv/ohos can use it as it is.

# Registered once every setup hook has been sourced, so that it runs after
# the fixups they add (multiple-outputs.sh, autoPatchelfHook, ...).
postHooks+=(_ohosSignOutputsRegister)
_ohosSignOutputsRegister() {
    postFixupHooks+=(_ohosSignOutputs)
}

_ohosElfType() {
    # Prints "<e_type> <e_machine>" of a little-endian ELF file.
    od -An -tu2 -j16 -N4 "$1" | tr -s ' ' | sed 's/^ //'
}

_ohosDropLibc() {
    local file="$1" libc="$2" runpath entry kept=()
    runpath=$(patchelf --print-rpath "$file" 2>/dev/null) || return 0
    if [ -n "$runpath" ]; then
        local IFS=:
        for entry in $runpath; do
            case "$entry" in
                "$libc" | "$libc"/*) ;;
                *) kept+=("$entry") ;;
            esac
        done
        local filtered="${kept[*]}"
        if [ "$filtered" != "$runpath" ]; then
            if [ -n "$filtered" ]; then
                patchelf --set-rpath "$filtered" "$file"
            else
                patchelf --remove-rpath "$file"
            fi
        fi
    fi
    # patchelf leaves the old string in .dynstr; this is what
    # remove-references-to does.
    local hash=${libc#"$NIX_STORE"/}
    hash=${hash%%-*}
    sed -i -e "s|$hash|eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee|g" "$file"
}

_ohosSignOnce() {
    local file="$1" log="$2" signed
    signed=$(mktemp "$file.ohos-sign.XXXXXX")
    if binary-sign-tool sign -inFile "$file" -outFile "$signed" -selfSign 1 > "$log" 2>&1 \
        && grep -q 'success' "$log"; then
        chmod --reference="$file" "$signed"
        mv -f "$signed" "$file"
    else
        rm -f "$signed"
        return 1
    fi
}

ohosSignElf() {
    local file="$1" log objcopy="${OBJCOPY:-objcopy}"
    log=$(mktemp)
    # binary-sign-tool replaces an existing signature only while .codesign is
    # the last section; native builds sign at link time already (see
    # bintools-wrapper), and strip can move it. Then drop it and sign again.
    if _ohosSignOnce "$file" "$log" \
        || { grep -q 'section already exists' "$log" \
            && command -v "$objcopy" > /dev/null \
            && "$objcopy" --remove-section=.codesign "$file" \
            && _ohosSignOnce "$file" "$log"; }; then
        rm -f "$log"
        return 0
    fi
    cat "$log" >&2
    rm -f "$log"
    echo "ohos-sign: failed to sign $file" >&2
    return 1
}

_ohosSignOutputs() {
    [ -z "${dontOhosSign-}" ] || return 0
    local output dir file count=0 libc=
    if [ -n "${NIX_BINTOOLS-}" ] && [ -f "$NIX_BINTOOLS/nix-support/orig-libc" ]; then
        libc=$(< "$NIX_BINTOOLS/nix-support/orig-libc")
    fi
    for output in $(getAllOutputNames); do
        dir="${!output}"
        [ -e "$dir" ] || continue
        while IFS= read -r -d '' file; do
            isELF "$file" || continue
            # Executables (2) and shared objects (3) for AArch64 (183).
            # Object files and archives are never loaded by the system.
            case "$(_ohosElfType "$file")" in
                "2 183" | "3 183") ;;
                *) continue ;;
            esac
            case "$file" in
                */lib/debug/*) continue ;;
            esac
            if [ -n "$libc" ]; then
                _ohosDropLibc "$file" "$libc"
            fi
            ohosSignElf "$file"
            count=$((count + 1))
        done < <(find "$dir" -type f -print0)
    done
    if [ "$count" -gt 0 ]; then
        echo "ohos-sign: signed $count ELF file(s)"
    fi
}
