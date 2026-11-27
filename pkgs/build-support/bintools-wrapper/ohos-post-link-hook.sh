# Sourced by ld-wrapper.sh after a successful link for HarmonyOS; see
# default.nix. Relocatable links (-r) produce objects, which are not loaded
# and need no signature.
if [ -f "${linkerOutput:-a.out}" ] && command -v binary-sign-tool > /dev/null 2>&1; then
    case " ${params[*]-} " in
        *" -r "* | *" --relocatable "*) ;;
        *)
            if ! binary-sign-tool sign -inFile "${linkerOutput:-a.out}" -outFile "${linkerOutput:-a.out}" -selfSign 1 > /dev/null 2>&1; then
                echo "ld-wrapper: could not sign ${linkerOutput:-a.out}" >&2
            fi
            ;;
    esac
fi
