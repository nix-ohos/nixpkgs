# shellcheck shell=bash
# HarmonyOS only runs ELF executables and shared objects that carry a code
# signature. Sign every one in the outputs, after all other fixups: any later
# change to a file invalidates its signature.
# Set dontOhosSign=1 to skip a derivation.

postFixupHooks+=(_ohosSignOutputs)

_ohosElfType() {
    # Prints "<e_type> <e_machine>" of a little-endian ELF file.
    od -An -tu2 -j16 -N4 "$1" | tr -s ' ' | sed 's/^ //'
}

ohosSignElf() {
    local file="$1" signed log
    signed=$(mktemp "$file.ohos-sign.XXXXXX")
    log=$(mktemp)
    if ! @signTool@ sign -inFile "$file" -outFile "$signed" -selfSign 1 > "$log" 2>&1 \
        || ! grep -q 'success' "$log"; then
        cat "$log" >&2
        rm -f "$signed" "$log"
        echo "ohos-sign: failed to sign $file" >&2
        return 1
    fi
    chmod --reference="$file" "$signed"
    mv -f "$signed" "$file"
    rm -f "$log"
}

_ohosSignOutputs() {
    [ -z "${dontOhosSign-}" ] || return 0
    local output dir file count=0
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
            ohosSignElf "$file"
            count=$((count + 1))
        done < <(find "$dir" -type f -print0)
    done
    if [ "$count" -gt 0 ]; then
        echo "ohos-sign: signed $count ELF file(s)"
    fi
}
