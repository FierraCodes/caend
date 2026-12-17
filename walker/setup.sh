#!/usr/bin/env bash
# Make Walker caend's spotlight: caend theme coloured by the caelestia scheme, plus caend's Walker defaults. Safe to re-run.
# The shell opens Walker on SUPER, SUPER+V and SUPER+. once `walker` is on PATH (restart the shell after installing it).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
config="${XDG_CONFIG_HOME:-$HOME/.config}"
state="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/theme"

# 1. Register the CLI template (symlink so `git pull` updates it).
mkdir -p "$config/caelestia/templates"
ln -sfn "$here/caend-walker.css" "$config/caelestia/templates/caend-walker.css"

# 2. Point the "caend" Walker theme at the generated file; Walker re-reads it on every open.
mkdir -p "$config/walker/themes/caend"
ln -sfn "$state/caend-walker.css" "$config/walker/themes/caend/style.css"

# 3. caend's Walker config, unless the user already has one.
if [[ -e "$config/walker/config.toml" || -L "$config/walker/config.toml" ]]; then
    grep -q '^theme *= *"caend"' "$config/walker/config.toml" ||
        echo "note: $config/walker/config.toml exists; add 'theme = \"caend\"' to it for caend colours" >&2
else
    ln -s "$here/config.toml" "$config/walker/config.toml"
fi

# 4. caend's app-search defaults (hides helper and debug entries), unless the user has their own.
mkdir -p "$config/elephant"
if [[ ! -e "$config/elephant/desktopapplications.toml" && ! -L "$config/elephant/desktopapplications.toml" ]]; then
    ln -s "$here/elephant/desktopapplications.toml" "$config/elephant/desktopapplications.toml"
    pkill -x elephant && { elephant >/dev/null 2>&1 & disown; } || true
fi

# 5. Generate the colours once from the current scheme (any `scheme set` re-applies all templates).
if command -v caelestia >/dev/null; then
    caelestia scheme set -m "$(caelestia scheme get -m)" || echo "warning: 'caelestia scheme set' failed; change scheme once to generate colours" >&2
else
    echo "warning: caelestia CLI not found; colours appear after it is installed and a scheme is set" >&2
fi

for bin in walker elephant; do
    command -v "$bin" >/dev/null || echo "warning: $bin is not installed (see README: Walker spotlight)" >&2
done
echo "Done. Restart the shell (CTRL+SUPER+ALT+R) so SUPER opens Walker."
