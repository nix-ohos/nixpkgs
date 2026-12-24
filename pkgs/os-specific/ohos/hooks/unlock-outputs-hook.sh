# shellcheck shell=bash
# Once HarmonyOS has run a signed file, its mode and times can no longer
# change, but the file can still be replaced. A package that runs its own
# outputs in the install phase (to generate shell completions or manual pages
# with $out/bin/...) leaves such files behind, and the fixup phase then fails
# to make the outputs writable. At the end of the install phase, replace them
# with copies, which have not been run. Do the same after postFixup, before
# ohos.signHook patches and signs the files (it registers its fixup hook only
# after all setup hooks have been sourced, so it runs after this one).
#
# For native builds of such packages only; the standard environment does not
# include it.

postInstallHooks+=(_ohosUnlockOutputs)
postFixupHooks+=(_ohosUnlockOutputs)

_ohosUnlockOutputs() {
    local output dir file
    for output in $(getAllOutputNames); do
        dir="${!output}"
        [ -e "$dir" ] || continue
        chmod -R u+w "$dir" 2> /dev/null && continue
        while IFS= read -r -d '' file; do
            chmod u+w "$file" 2> /dev/null && continue
            echo "ohos-unlock: replacing $file, which has been run"
            cp -p "$file" "$file.ohos-unlock"
            mv -f "$file.ohos-unlock" "$file"
        done < <(find "$dir" -type f -print0)
    done
}
