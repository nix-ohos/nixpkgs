# shellcheck shell=bash
# Like ../../../build-support/setup-hooks/update-autotools-gnu-config-scripts.sh,
# with config.sub and config.guess that know HarmonyOS, but at the start of
# the configure phase: autoreconfHook and autogen.sh run before it and put
# back automake's copies, which do not know HarmonyOS.

preConfigureHooks+=(updateAutotoolsGnuConfigScriptsPhase)

updateAutotoolsGnuConfigScriptsPhase() {
    if [ -n "${dontUpdateAutotoolsGnuConfigScripts-}" ]; then return; fi

    for script in config.sub config.guess; do
        for f in $(find . -type f -name "$script"); do
            echo "Updating Autotools / GNU config script to a newer upstream version: $f"
            cp -f "@gnu_config@/$script" "$f"
        done
    done
}
