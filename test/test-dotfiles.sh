#!/bin/bash
set -e

HOME_DIR="$HOME"
export PATH="$HOME_DIR/.local/bin:$PATH"
PASSED=0
FAILED=0

pass() {
    echo "✓ $1"
    ((PASSED++)) || true
}

fail() {
    echo "✗ $1"
    ((FAILED++)) || true
}

echo "=== Dotfiles Test Suite ==="
echo

cd "$HOME_DIR"

echo "--- Syntax Tests ---"

if zsh -n .zshrc 2>/dev/null; then
    pass "Zsh syntax valid"
else
    fail "Zsh syntax error"
fi

echo
echo "--- Load Tests ---"

if zsh -i -c 'exit 0' 2>/dev/null; then
    pass "Zsh loads without error"
else
    fail "Zsh failed to load"
fi

echo
echo "--- Startup Performance Tests ---"

ZSH_STARTUP_MAX_SECONDS="${ZSH_STARTUP_MAX_SECONDS:-0.20}"
ZSH_STARTUP_RUNS="${ZSH_STARTUP_RUNS:-5}"
ZSH_STARTUP_TIMES=""

# Warm startup cache once (for example compdump/lazy completion state).
zsh -i -c exit >/dev/null 2>&1 || true

for _ in $(seq 1 "$ZSH_STARTUP_RUNS"); do
    if [ -x /usr/bin/time ]; then
        STARTUP_SECONDS=$( { /usr/bin/time -f '%e' zsh -i -c exit >/dev/null; } 2>&1 )
    else
        TIMEFORMAT='%R'
        STARTUP_SECONDS=$( { time zsh -i -c exit >/dev/null; } 2>&1 )
    fi
    ZSH_STARTUP_TIMES+="$STARTUP_SECONDS\n"
done

ZSH_STARTUP_MEDIAN=$(printf "%b" "$ZSH_STARTUP_TIMES" | sort -n | awk 'NF {a[++n]=$1} END {if (n == 0) {print "nan"; exit 1} if (n % 2) {printf "%.3f", a[(n+1)/2]} else {printf "%.3f", (a[n/2]+a[n/2+1])/2}}')
ZSH_STARTUP_AVG=$(printf "%b" "$ZSH_STARTUP_TIMES" | awk 'NF {sum+=$1; n++} END {if (n == 0) {print "nan"; exit 1} printf "%.3f", sum/n}')

echo "  startup runs: $ZSH_STARTUP_RUNS"
echo "  startup avg: ${ZSH_STARTUP_AVG}s"
echo "  startup median: ${ZSH_STARTUP_MEDIAN}s"
echo "  startup threshold: ${ZSH_STARTUP_MAX_SECONDS}s"

if awk -v m="$ZSH_STARTUP_MEDIAN" -v max="$ZSH_STARTUP_MAX_SECONDS" 'BEGIN {exit !(m <= max)}'; then
    pass "Zsh interactive startup median <= ${ZSH_STARTUP_MAX_SECONDS}s"
else
    fail "Zsh interactive startup median too slow (${ZSH_STARTUP_MEDIAN}s > ${ZSH_STARTUP_MAX_SECONDS}s)"
fi

echo
echo "--- Alias Tests ---"

ZSH_ALIASES=$(zsh -i -c "alias" 2>/dev/null || echo "")

if echo "$ZSH_ALIASES" | grep -q "^ll="; then
    pass "Alias 'll' exists"
else
    fail "Alias 'll' not found"
fi

if echo "$ZSH_ALIASES" | grep -q "^la="; then
    pass "Alias 'la' exists"
else
    fail "Alias 'la' not found"
fi

echo
echo "--- Git Config Tests ---"

if git config --global user.name >/dev/null 2>&1; then
    pass "Git user.name configured"
else
    fail "Git user.name not configured"
fi

if git config --global include.path 2>/dev/null | grep -q '.gitconfig.local'; then
    pass "Git user.email sourced from untracked ~/.gitconfig.local"
else
    fail "Git .gitconfig does not include ~/.gitconfig.local"
fi

echo '[user]
	email = test@example.com' > "$HOME_DIR/.gitconfig.local"
if [ "$(git config --global --includes user.email 2>/dev/null)" = "test@example.com" ]; then
    pass "Git user.email resolves via ~/.gitconfig.local"
else
    fail "Git user.email did not resolve via ~/.gitconfig.local"
fi
rm -f "$HOME_DIR/.gitconfig.local"

echo
echo "--- Tools Tests ---"

if command -v mise &> /dev/null; then
    pass "mise installed"
else
    fail "mise not found"
fi

if zsh -i -c "command -v node >/dev/null && node --version >/dev/null" 2>/dev/null; then
    if zsh -i -c "node --version" >/dev/null 2>&1; then
        pass "node installed"
    else
        fail "node not runnable"
    fi
else
    fail "node not found"
fi

if zsh -i -c "command -v npm >/dev/null && npm --version >/dev/null" 2>/dev/null; then
    if zsh -i -c "npm --version" >/dev/null 2>&1; then
        pass "npm installed"
    else
        fail "npm not runnable"
    fi
else
    fail "npm not found"
fi

if zsh -i -c "command -v java >/dev/null && java --version >/dev/null" 2>/dev/null; then
    pass "Temurin Java installed via mise"
else
    fail "Temurin Java not found or not runnable via mise"
fi

for tool in claude fzf zoxide opencode jq yq fd rg bat eza gradle; do
    if zsh -i -c "command -v $tool >/dev/null && $tool --version >/dev/null" 2>/dev/null; then
        pass "$tool installed via mise"
    else
        fail "$tool not found or not runnable via mise"
    fi
done

# jdtls has no --version flag (it starts a language server), so only check it resolves.
if zsh -i -c "command -v jdtls >/dev/null" 2>/dev/null; then
    pass "jdtls installed via mise"
else
    fail "jdtls not found via mise"
fi

# These report their version through a subcommand, not --version.
for entry in "kubectl:kubectl version --client" \
             "minikube:minikube version" \
             "skaffold:skaffold version" \
             "helm:helm version" \
             "helmfile:helmfile version"; do
    tool="${entry%%:*}"
    version_cmd="${entry#*:}"
    if zsh -i -c "command -v $tool >/dev/null && $version_cmd >/dev/null" 2>/dev/null; then
        pass "$tool installed via mise"
    else
        fail "$tool not found or not runnable via mise"
    fi
done

if command -v docker &> /dev/null || [ -f /usr/bin/docker ]; then
    pass "docker installed"
else
    echo "  (docker requires root to install, skipping)"
fi

if command -v code &> /dev/null || [ -f /usr/bin/code ]; then
    pass "VS Code installed"
else
    echo "  (VS Code requires root to install, skipping)"
fi

if [ -d "$HOME/.local/share/JetBrains/Toolbox" ]; then
    pass "JetBrains Toolbox installed"
else
    fail "JetBrains Toolbox not found"
fi

echo
echo "--- Dotfiles State Tests ---"

if grep -q 'flatpak install --user -y flathub be\.alexandervanhee\.gradia' "$HOME/git/dotfiles/bootstrap/08-dotfiles.sh"; then
    pass "Gradia is managed as a user-scope Flatpak application"
else
    fail "Gradia Flatpak application is missing"
fi

FLATPAK_ENV_FILE="$HOME/.config/environment.d/flatpak.conf"
if [ -f "$FLATPAK_ENV_FILE" ] \
    && grep -q '/var/lib/flatpak/exports/share' "$FLATPAK_ENV_FILE" \
    && grep -q "\${HOME}/.local/share/flatpak/exports/share" "$FLATPAK_ENV_FILE"; then
    pass "Flatpak desktop entries are on XDG_DATA_DIRS"
else
    fail "Flatpak desktop-entry paths are missing from XDG_DATA_DIRS"
fi

if [ -f "$FLATPAK_ENV_FILE" ] && grep -q '/var/lib/snapd/desktop' "$FLATPAK_ENV_FILE"; then
    pass "Snap desktop entries are on XDG_DATA_DIRS"
else
    fail "Snap desktop-entry path is missing from XDG_DATA_DIRS"
fi

WORKHOURS="$HOME/git/dotfiles/dotfiles/bin/workhours"
if bash -n "$WORKHOURS" && "$WORKHOURS" --help >/dev/null 2>&1; then
    pass "workhours script is valid"
else
    fail "workhours script is missing or invalid"
fi

UNBOX_TABLES="$HOME/git/dotfiles/dotfiles/bin/unbox-tables"
if ! command -v python3 &> /dev/null; then
    [ -x "$UNBOX_TABLES" ] && pass "unbox-tables script is present (python3 unavailable, conversion not tested)" \
        || fail "unbox-tables script is missing"
elif printf '┌───┬───┐\n│ A │ B │\n├───┼───┤\n│ 1 │ x|y │\n└───┴───┘\n' | "$UNBOX_TABLES" \
        | grep -qF '| 1   | x\|y |'; then
    pass "unbox-tables converts box tables"
else
    fail "unbox-tables script is missing or invalid"
fi

GRADIA_LAUNCHER="$HOME/.local/bin/gradia"
if [ -x "$GRADIA_LAUNCHER" ] \
    && grep -qx 'exec flatpak run be.alexandervanhee.gradia "$@"' "$GRADIA_LAUNCHER"; then
    pass "Gradia launcher is available on PATH"
else
    fail "Gradia launcher is missing or invalid"
fi

if ! grep -q '^\[tools\]' "$HOME/git/dotfiles/mise.toml" \
    && grep -q '^\[tools\]' "$HOME/.config/mise/config.toml"; then
    pass "mise tools have one managed global source"
else
    fail "mise tool configuration is duplicated or missing"
fi

if (cd "$HOME/git/dotfiles" && mise bootstrap dotfiles status --missing >/dev/null 2>&1); then
    pass "mise dotfiles status clean"
else
    fail "mise dotfiles status reports drift"
fi

echo
echo "=== Results ==="
echo "Passed: $PASSED"
echo "Failed: $FAILED"
echo

if [ $FAILED -gt 0 ]; then
    exit 1
fi

exit 0
