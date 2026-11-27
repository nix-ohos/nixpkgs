# Links the given paths of the unpacked bootstrap tools into $out. Programs
# are symlinked rather than copied, because they find their libraries
# relative to their real location ($ORIGIN).
for path in $paths; do
    if ! [ -e "$src/$path" ]; then
        echo "Error: $path does not exist"
        exit 1
    fi
    mkdir -p "$out/$(dirname "$path")"
    ln -s "$src/$path" "$out/$path"
done
