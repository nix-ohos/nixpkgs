# shellcheck shell=bash
# Use GNU config scripts that know HarmonyOS for both Autotools and autosetup.
# Update them at the start of configure: autoreconfHook and autogen.sh can
# restore automake's copies earlier in the build.

preConfigureHooks+=(updateAutotoolsGnuConfigScriptsPhase)

updateAutotoolsGnuConfigScriptsPhase() {
    if [ -n "${dontUpdateAutotoolsGnuConfigScripts-}" ]; then return; fi

    local script f
    for script in config.sub config.guess; do
        while IFS= read -r -d '' f; do
            echo "Updating GNU config script to a newer upstream version: $f"
            cp -f "@gnu_config@/$script" "$f"
        done < <(find . -type f \( -name "$script" -o -name "autosetup-$script" \) -print0)
    done
}
