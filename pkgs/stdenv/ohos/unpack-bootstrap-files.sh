# Unpacks the HarmonyOS bootstrap tools (see make-bootstrap-tools.nix). Their
# programs find their libraries relative to themselves and are already signed,
# so nothing in them has to change.
set -e

"$src/bin/mkdir" "$out"
"$src/bin/tar" -I "$src/bin/xz" -C "$out" -xf "$bootstrapTools"

# Recreate the scripts that the archive leaves out. HarmonyOS only accepts a
# system program as a script's interpreter, hence /usr/bin/env. The archive
# comes with the modes of store files, so make bin/ writable meanwhile.
"$src/bin/chmod" u+w "$out/bin"
script() {
    printf '#!/usr/bin/env %s\nexec %s "$@"\n' "$out/bin/bash" "$2" > "$out/bin/$1"
    "$src/bin/chmod" 0555 "$out/bin/$1"
}
script egrep "$out/bin/grep -E"
script fgrep "$out/bin/grep -F"
script gunzip "$out/bin/gzip -d"
script zcat "$out/bin/gzip -dc"
"$src/bin/chmod" u-w "$out/bin"

# Sanity check: the programs can run.
"$out/bin/true"
