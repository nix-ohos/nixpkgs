# shellcheck shell=bash
# Once HarmonyOS has run a signed file, its mode and times can no longer
# change (it can still be replaced). A build may run its outputs after the
# fixup phase (installCheckPhase does), before Nix registers them and sets
# the metadata of store files. So set it now, after ohos.signHook.
# Native builds only: cross builds do not run what they build.

# Registered once every setup hook has been sourced, so that it runs after
# the fixups they add (multiple-outputs.sh, autoPatchelfHook, ...).
postHooks+=(_ohosCanonicaliseOutputsRegister)
_ohosCanonicaliseOutputsRegister() {
    postFixupHooks+=(_ohosCanonicaliseOutputs)
}

_ohosCanonicaliseOutputs() {
    local output dir
    for output in $(getAllOutputNames); do
        dir="${!output}"
        [ -e "$dir" ] || continue
        find "$dir" -type f -exec chmod a-w {} + -exec touch -h -d @1 {} +
    done
}
