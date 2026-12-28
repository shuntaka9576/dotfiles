# dotfiles

<details>
<summary><h2>Initial Setup</h2></summary>

### Setup PC

This config assumes username `shuntaka`. Update if different.

### Installation (macOS)

Xcode Command Line Tools (if not already installed)

```bash
xcode-select --install
```

Run installation script:

```bash
bash <(curl -sSL https://raw.githubusercontent.com/shuntaka9576/dotfiles/main/install.sh)
```

This script will:

- Check for Xcode Command Line Tools (will exit if missing)
- Install Homebrew (if not already installed)
- Install Nix package manager
- Clone this repository to `~/dotfiles` (using nix-shell)
- Set up nix-darwin with home-manager
- Install mise tools

### Post-Installation Setup

After running the installation script, complete the following steps:

1. **Configure Secrets**
Copy the example secrets file and fill in your actual values:

```bash
cp home-manager/programs/agent/mcp/secrets.jsonnet.example home-manager/programs/agent/mcp/secrets.jsonnet
# Edit home-manager/programs/agent/mcp/secrets.jsonnet with your actual tokens and credentials
```

2. **Neovim Setup**

```bash
nvim
```

Inside Neovim:

```nvim
:Lazy update
```

3. **Script Editor Notification Setup**

Open Script Editor and run the following command to enable notifications:

```applescript
display notification "Hello" with title "Script Editor"
```

Grant permission when prompted.

4. **1Password SSH Agent Setup**

```bash
mkdir -p ~/.ssh && touch ~/.ssh/config
echo 'Host *\n  IdentityAgent "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"' >> ~/.ssh/config
```

5. **Install Haskell** (optional)
```bash
curl --proto '=https' --tlsv1.2 -sSf https://get-ghcup.haskell.org | sh
ghcup tui
```

6. **Claude Code Codex Plugin Setup**

```bash
/plugin marketplace add openai/codex-plugin-cc
/plugin install codex@openai-codex
/reload-plugins
/codex:setup
```

Authenticate if needed:

```bash
!codex login
```

7. **Claude Code PR Review Toolkit Plugin Setup**

```bash
/plugin marketplace add anthropics/claude-code
/plugin install pr-review-toolkit@anthropics-claude-code
/reload-plugins
```

8. **Lean 4 Toolchain Setup** (optional)

```bash
elan default stable
```

9. **Rex GUI Settings** (optional)

Quit Rex (`Cmd+Q`) if it is running, then apply the tracked GUI preferences snapshot:

```bash
make rex-apply
```

Home Manager [shares Rex server state](#rex-server-state) between the GUI and CLI. To make Rex available after signing in, set up [macOS login items](#macos-login-items). For iPhone timeouts, see [Rex: Reconnect an iPhone over Tailscale](#rex-tailscale-troubleshooting).

10. **Rex Agent Integration** (optional)

The Rex `SessionStart` hooks for Claude Code and Codex are tracked in `home-manager/programs/claude/settings.json` and `home-manager/programs/codex/hooks.json`. After `make switch`, reinstall the Rex skill from a shell (so `CLAUDE_CONFIG_DIR` is set). `rex skill setup` only installs what is missing, so remove the existing skill copies first:

```bash
rm -rf ~/.config/claude/skills/rex ~/.agents/skills/rex ~/.claude/skills/rex
rex skill setup
rex skill status  # every agent should report skill/hook as current
```

Hooks report `unchanged`, and the skill is created again (`~/.config/claude/skills/rex`, `~/.agents/skills/rex`). Do not use `rex skill remove`: it removes the hooks as well, and those live in the Nix-managed files above. Do not use Settings > Integrations > "Integrate with available agents" in the Rex app: the app is launched without `CLAUDE_CONFIG_DIR`, so it installs the Claude Code skill and hook into the unused `~/.claude`.

<a id="github-authentication-for-claude-code-and-codex"></a>

11. **GitHub authentication for Claude Code, Codex and Antigravity** (optional, macOS)

Use `dev c`, `dev co` or `dev a` when you want to continue a session from an iPhone through Rex without approving GitHub pushes in 1Password. Plain `c`, `co`, `a` and the Rex `d` shortcut keep their usual authentication.

On an existing installation, apply the updated dotfiles once from `~/dotfiles`.

```bash
make switch
```

If you already saved the token under `github-ai-development` for `shuntaka9576`, skip token creation and run `ai-github-setup --check` to verify it.

Open GitHub's [pre-filled fine-grained token form](https://github.com/settings/personal-access-tokens/new?name=ai-development&target_name=shuntaka9576&contents=write&pull_requests=write) in your browser.

```bash
open 'https://github.com/settings/personal-access-tokens/new?name=ai-development&target_name=shuntaka9576&contents=write&pull_requests=write'
```

Choose an expiration date and **Only select repositories**, then select the repositories you need. Verify that the owner is `shuntaka9576`, **Contents** and **Pull requests** have **Read and write** access, and **Metadata** has **Read-only** access. Leave other permissions disabled. Click **Generate token** and copy the token.

In a regular terminal on the Mac, run this command and paste the token only at the hidden prompt. It saves the token in Keychain and verifies the GitHub login.

```bash
ai-github-setup
```

From a regular shell or an already running agent, prefix a single command with `dev` to use the dedicated token. No restart is needed. Subsequent plain `git` and `gh` commands keep their original authentication.

```bash
dev git push --dry-run    # Check push access without updating the remote
dev git push
dev gh pr list
dev gh pr create
```

To use the token throughout an agent session, start one of these launchers. They preserve the options from the corresponding shell aliases.

```bash
dev c               # Claude Code
dev co              # Codex
dev a               # Antigravity
dev c --continue    # Continue Claude Code
dev co resume       # Resume Codex
```

For the CLI defaults without alias flags, use `claude-dev`, `codex-dev` or `agy-dev`. Ask the agent to run these read-only checks.

```bash
git ls-remote origin HEAD
gh pr list
```

Complete any Keychain approval on the Mac. Keep the Mac awake, lock the screen and repeat the checks in the same Rex session from your iPhone. A locked Keychain or a separate commit signing policy may still require local approval.

**Scope and security.** The dedicated command or session rewrites GitHub URLs for `shuntaka9576` to HTTPS. Git SSH transport is disabled within that command or session, including for other hosts and submodules. Use a regular session for those repositories. A Git credential helper reads Keychain on demand. A private `gh` wrapper sets `GH_TOKEN` for GitHub CLI and potentially its children. The agent starts without the PAT. Processes under the same macOS account can still request credentials directly. This does not provide OS-level isolation.

**Maintenance.** [Edit the token's repository access](https://github.com/settings/personal-access-tokens) to add repositories. To rotate, run `ai-github-setup` with a new token, verify access and revoke the old token. Running sessions use the new token on their next credential request.

**Removal.** Revoke the token on GitHub and delete only its Keychain entry. To remove the launchers as well, remove the `agent.nix` package from `home-manager/programs/gh/default.nix` and run `make switch`.

```bash
/usr/bin/security delete-generic-password -a shuntaka9576 -s github-ai-development
```

### macOS Login Items

Set these up manually once per macOS account on each Mac. `make switch` and `make rex-apply` leave login items unchanged.

1. Open Figma once so it can install FigmaAgent.
2. Go to [System Settings → General → Login Items & Extensions](https://support.apple.com/guide/mac-help/mh15189/mac) and check **Open at Login**.
3. For each missing app below, click **+**, press `Cmd+Shift+G`, paste the path and confirm. Skip apps already listed.

| App | Path |
| --- | --- |
| Rex | `/Applications/Rex.app` |
| Aqua Voice | `/Applications/Aqua Voice.app` |
| FigmaAgent | `~/Library/Application Support/Figma/FigmaAgent.app` |

Rex also offers **Open Rex at login** in [Settings → General → Startup](https://www.superlogical.com/rex/docs/reference/mac-settings). Use either method once. Rex starts when you sign in to macOS.

Verify that the output includes `Rex`, `Aqua Voice` and `FigmaAgent` in any order.

```sh
osascript -e 'tell application "System Events" to get name of every login item'
```

**App-managed helpers.** Allow these background items in macOS. The apps register them automatically, so skip adding them with **+**.

| App | Setup | Enabled on this Mac |
| --- | --- | --- |
| 1Password | Enable **Start at login** and browser integration in 1Password settings. | 1Password Launcher and 1Password Browser Helper |
| Tailscale | Enable **Start on Login** in Tailscale. Check **Serve over Tailscale** separately in Rex. | TailscaleLoginItemHelper-macsys |
| Karabiner-Elements | Complete [keyboard setup](#hhkb-studio--aqua-voice) and allow its agents and daemons. | Console User Server, Core Service and VirtualHIDDevice Daemon |

Use `sfltool dumpbtm` to inspect app-managed registrations under your user ID. Look for `enabled, allowed` on the relevant app or helper. The Rex Dock plug-in has its own entry.

After enabling Rex, sign in again and run `rex --autostart=false server status` from another terminal before opening Rex manually. Check that Tailscale is running and the HTTPS address is unchanged.

### Manual Application Installation

- Happy Hacking Keyboard.app

</details>

## Usage

Daily update (MCP configuration and nix-darwin)

```bash
make
```

Update all dependencies and apply changes (flake.lock + nvfetcher + MCP + nix-darwin)

```bash
make update
```

Clean up old Nix generations and free up disk space

```bash
make gc
```

Sync Rex GUI preferences (`com.superlogical.rex`) without hand-editing Nix defaults

```bash
make rex-capture  # capture current Rex GUI settings into gui-settings.plist
make rex-diff     # compare live Rex GUI settings with gui-settings.plist
make rex-apply    # apply gui-settings.plist (quit Rex first)
make rex-test     # run isolated settings-sync tests
```

### AWS sign-in from an iPhone

With an existing IAM Identity Center profile in `~/.aws/config`, run this in a Rex shell when the SSO session expires.

```bash
aws-login                  # Uses the private profile
```

Open the URL in Safari on your iPhone, check the device code against the one in Rex and approve the sign-in. Keep the code in Rex and Safari. The command checks AWS access after approval. Your running agent can retry immediately.

For another SSO profile, run `aws-login PROFILE`. Use `aws --profile PROFILE ...` for subsequent commands. The AWS agent skills select the profile explicitly. No global `AWS_PROFILE` is set. The AWS CLI caches SSO tokens under `~/.aws/sso/cache` on the Mac, accessible to processes running as your user. Non-SSO profiles still use aws-vault.

## Shortcuts

A unified quick reference across HHKB Studio (`Profile1`, `Fn` = `Fn1` right of Right Shift, `Left Cmd` = left of Space), `tmux` (prefix `Ctrl+k`), WezTerm, Neovim (`<leader>` = `,`), Pi, and zsh. See [Installation (Windows)](#installation-windows) and [HHKB Studio Cheat Sheet](#hhkb-studio-cheat-sheet) for hardware and OS-specific details.

| Area | Shortcut | Action |
| --- | --- | --- |
| HHKB Studio | `Left Cmd` + `H/J/K/L` | Arrow keys (Karabiner-Elements on macOS, AutoHotkey on Windows) |
| HHKB Studio | `Left Cmd` + `Left Alt` + `H/L` | Move by word (`Option` + `←`/`→`) |
| HHKB Studio | `Right Option` | Activate Aqua Voice |
| HHKB Studio | `Fn` + `C`, `1`–`4` | Switch profile (`Fn` + `V` check, `Fn` + `X` cancel) |
| HHKB Studio | `Fn` + `Ctrl` + `1`–`4` / `0` | Switch Bluetooth host / USB (`Fn` + `Q` pair) |
| HHKB Studio | `Middle button` + `1`–`4` / `B`/`G` | Pointing stick speed (`6`–`9` gesture pad sensitivity) |
| Windows (AHK) | `Cmd` + `←`/`→` / `↑`/`↓` | Home / End / Ctrl+Home / Ctrl+End |
| Windows (AHK) | `Cmd` + `Delete` / `Option` + `Delete` | Delete to line start / Delete word (`Ctrl+Backspace`) |
| Windows (AHK) | `Cmd` + `Tab` / `Q` / `Space` / `Shift+4` | Switch apps / `Alt+F4` / Windows Search / Region screenshot |
| Windows (AHK) | `Ctrl+Space` | Toggle IME |
| tmux | `Alt+n` / `Alt+i` | New window / Kill window |
| tmux | `Alt+h` / `Alt+l` | Previous / Next window |
| tmux | `Alt+r` / `Alt+S` | Rename window / Sort windows |
| tmux | `Alt+/` / `Alt+-` | Split pane horizontally / vertically |
| tmux | `Alt+H/J/K/L` | Resize pane |
| tmux | `Alt+t` / `Alt+w` / `Alt+s` | Tree / Window / Session chooser (`Alt+j`/`k` cycle sessions, `Alt+N` new) |
| tmux | `Ctrl+k`, `h/j/k/l` | Select pane (Neovim-aware) |
| tmux | `Ctrl+f` | File picker popup (`tmux-file-picker`) |
| WezTerm | `Ctrl+=` / `Ctrl+-` / `Ctrl+0` | Increase / Decrease / Reset font size |
| WezTerm | `Cmd+Ctrl+f` | Toggle fullscreen |
| WezTerm | `Shift+Enter` | Insert newline (`\n`) |
| Rex | `Ctrl+s` then `Ctrl+s` / `Ctrl+k` then `Ctrl+k` | Send literal prefix key |
| Rex | `Ctrl+s` then `v` / `s` | Split pane right / down |
| Rex | `Ctrl+s` or `Ctrl+k` then `x` / `z` / `[` | Close / zoom pane / enter copy mode |
| Rex | `Ctrl+s` or `Ctrl+k` then `h/j/k/l` | Focus pane (Neovim-aware) |
| Rex | `Ctrl+s` then `Shift+h/j/k/l` | Resize pane |
| Rex | `Ctrl+s` then `n` / `p` | Next / previous tab |
| Rex | `Cmd+n` / `Ctrl+Cmd+n` | Open repo workspace / open workspace |
| Rex | `Alt+t` / `Alt+s` / `Alt+w` | Pane / session / tab picker |
| Rex | `Alt+n` / `Alt+h` / `Alt+l` / `Alt+r` / `Alt+i` | New / previous / next / rename / close tab |
| Rex | `Alt+Shift+s` / `Alt+Shift+n` | Sort tabs / new named session |
| Rex | `Alt+j` / `Alt+k` | Next / previous session |
| Rex | `Alt+/` / `Alt+-` | Split pane right / down |
| Rex | `Alt+Shift+h/j/k/l` | Resize pane by 10 |
| Rex | `Ctrl+f` | File picker |
| Rex | `Ctrl+=` / `Ctrl+-` / `Ctrl+0` | Increase / decrease / reset font size |
| Neovim | `,` / `,?` | Keymap help popup / Buffer-local keymaps (`which-key.nvim`) |
| Neovim | `jj` (Insert) | Exit insert mode (`<Esc>`) |
| Neovim | `<Space><Space>` | Clear search highlight |
| Neovim | `te` / `Tab` / `Shift+Tab` | New tab / Next tab / Previous tab |
| Neovim | `Ctrl+k`, `h/j/k/l` | Move to window (`Ctrl+k w` cycle, `Ctrl+k r` rotate) |
| Neovim | `,d` | Toggle file tree (`NvimTreeToggle`) |
| Neovim | `Ctrl+j Ctrl+p` / `:D` | Find files / Live grep (`Telescope`) |
| Neovim | `f` / `F` | Jump / Treesitter jump (`flash.nvim`) |
| Neovim | `,t` | Pick buffer (`BufferLinePick`) |
| Neovim (AI) | `,ai` | Toggle Pi in `tmux` split (`sidekick.nvim`) |
| Neovim (AI) | `,aa` / `,as` / `,ad` | Toggle last CLI / Select CLI (`pi`, `claude`, `codex`, `opencode`) / Detach |
| Neovim (AI) | `,at` / `,af` / `,av` | Send cursor position / file / visual selection to active CLI pane |
| Neovim (AI) | `,ap` | Select and send prompt template (`explain`, `review`, `fix`, ...) |
| Neovim (AI) | `Ctrl+.` | Focus active CLI session |
| Neovim (AI) | `,Y` (Visual) | Copy `@path:Lstart-end` reference to clipboard |
| Neovim (Git) | `,gg` / `,gl` / `,gf` | Lazygit popup (`Ctrl+q` hide) / Log / File history (`snacks.nvim`) |
| Neovim (Git) | `,gy` / `,gY` | Yank / Open Git permalink |
| Neovim (LSP) | `gd` / `gD` / `gt` / `gr` | Definition / Implementation / Type definition / References |
| Neovim (LSP) | `K` / `rn` / `,k` | Hover / Rename / Code action |
| Neovim (LSP) | `Ctrl+n` / `Ctrl+p` / `,cd` / `<Space>a` | Next / Previous / Line / Workspace diagnostics |
| Pi | `Shift+Enter` / `Alt+Enter` | Insert newline / Queue follow-up |
| Pi | `Esc` (`pi-vim`) | Switch to Normal mode (`i` for Insert) |
| Pi | `Ctrl+p` / `Shift+Tab` | Cycle models / Cycle thinking level |
| Pi | `/login` / `/config` / `/reload` | Provider auth / Toggle extension resources / Reload config |
| Pi | `/btw` / `/review` / `/answer` | Side chat / Code review / Interactive Q&A (`mitsupi`) |
| Pi | `/subagents` / `/powerline` / `/websearch` | Subagents / Footer config / Web search |
| Shell | `d` | Launch `tmux` workspace (left `nvim` + shell, right 2 panes of `c`/`x`/`o`/`p`/`a`) |
| Shell | `c` / `co` / `a` / `o` / `pi` | Launch Claude Code / Codex / Antigravity / OpenCode / Pi |
| Shell | `dev git` / `dev gh` | Use the [dedicated GitHub token](#github-authentication-for-claude-code-and-codex) for one command |
| Shell | `dev c` / `dev co` / `dev a` | Launch Claude Code / Codex / Antigravity with the [dedicated GitHub token](#github-authentication-for-claude-code-and-codex) |
| Shell | `wsc` | Create and switch git worktree (`wt switch --create`) |

## Design

### Supply Chain Protection

To reduce exposure to newly published compromised packages, a **3-day minimum release age** policy is enforced consistently across package managers and automated dependency updates:

| Tool | Setting | Value | Config |
| --- | --- | --- | --- |
| Renovate | `minimumReleaseAge` | `"3 days"` | `renovate.json` |
| Bun | `minimumReleaseAge` | `259200` (3 days in seconds) | `home-manager/programs/bun/bunfig.toml` |
| pnpm | `minimum-release-age` | `4320` (3 days in minutes) | `home-manager/programs/pnpm/rc` |

**Exceptions (0-day / excluded from the age gate):**

- Trusted core tooling and fast-moving AI coding CLIs are excluded so updates apply immediately without being blocked by the 3-day window (e.g., `pnpm`, `@anthropic-ai/claude-code`, `@openai/codex`, `@opencode/cli`, `@google/gemini-cli`, `@modelcontextprotocol/sdk`, `aws-cdk`).
- Keep exclusion lists in sync between `renovate.json` (`0 days` immediate updates) and `bunfig.toml` / `pnpm/rc`, because `mise` installs global npm packages via the Bun backend (`npm.bun = true`).

**GitHub Actions:**

- Workflow dependencies in `.github/workflows/` are locked via GitHub Actions workflow lockfiles (`.github/workflows/actions.lock`), recording exact commit SHAs, `owner_id`, `repo_id`, and transitive dependencies while keeping readable version tags in workflow files.
- Regenerate or verify the lockfile with `gh actions-lock` (`github/gh-actions-lock`) / `gh actions-lock --verify-local`.

### HHKB Studio & Aqua Voice

HHKB's `Fn` (`Fn1`) key is handled internally by the keyboard firmware for layer switching and system shortcuts (`Fn + Ctrl + 1`–`4` for Bluetooth switching, `Fn + C` for profile switching) and does not emit a macOS `Fn` (Globe) key event, so it cannot trigger Aqua Voice directly.

To preserve Bluetooth switching, tmux bindings (`Left Alt` + `h/j/k/l`), left-thumb arrow keys, left-hand `Cmd` shortcuts, and Aqua Voice without conflicts, `hardware/hhkb-studio/custom.hks` (`Profile1`, shared by macOS and Windows) uses the following layout:

| Key Position | Assignment (`Profile1`) | Purpose |
| --- | --- | --- |
| Left of `A` | `Left Ctrl` | Primary `Ctrl` |
| Right of Right `Shift` | `Fn1` | Dedicated to HHKB system shortcuts (Bluetooth switching `Fn + Ctrl + 1`–`4`, USB `Fn + Ctrl + 0`, profile switching `Fn + C`). `Z/X/C/V` on this layer are left unassigned |
| Bottom-left | `Left Alt` | tmux navigation (`M-h/j/k/l`, etc.) |
| Left of `Space` | `Left Cmd` | A real `Cmd` that stays held, so shortcuts that need it held (Paco's double `⌘C` to edit) work. `Left Cmd` + `H/J/K/L` become arrow keys through Karabiner-Elements, limited to PFU keyboards (`vendor_id` 1278), so the built-in keyboard keeps `⌘H`/`⌘L`. Use `Right Cmd` for those on the HHKB. Windows turns it into Ctrl/arrows with the AutoHotkey script |
| Right of `Space` | `Right Cmd` | General `Cmd` shortcuts (`⌘+Tab`, `⌘+Click`, etc.). Windows turns it into `Right Ctrl` with a Scancode Map |
| Bottom-right (default Right `Alt` position) | `Right Option` | Dedicated Aqua Voice activation key (no conflict with `Left Ctrl`, `Right Cmd`, or the built-in MacBook keyboard) |

- **HHKB Studio Keymap Tool:** Connect via USB and write `hardware/hhkb-studio/custom.hks` to the keyboard (see the [HHKB Studio Cheat Sheet](#hhkb-studio-cheat-sheet)).
- **Karabiner-Elements:** Installed as a Homebrew cask. `~/.config/karabiner` is a symlink to `home-manager/programs/karabiner/config`. On first launch, allow the driver extension and Input Monitoring in System Settings. An earlier layout used an HHKB `Fn3` layer for the arrows, but a layer key sends `Cmd+C` as a single combo and releases `Cmd` with each key, so held-`Cmd` gestures could not work.
- **Aqua Voice:** Open **Settings → Keybindings** and assign **Right `Option`** as the activation shortcut. Using a standard HID key instead of OS-level `hidutil`/Karabiner remapping keeps Aqua Voice working consistently across Bluetooth-switched Macs.

### macOS Menu Bar

Only part of the menu bar can be managed declaratively with nix-darwin:

| What | Managed by nix? | How |
| --- | --- | --- |
| Order of items | Yes | `system.defaults.CustomUserPreferences` in `nix-darwin/default.nix` |
| Visibility of third-party app items | No | **System Settings → Menu Bar → Allow in the Menu Bar** (manual) |
| Visibility / format of built-in items (Bluetooth, Sound, battery %, clock) | Yes | `system.defaults.controlcenter`, `system.defaults.menuExtraClock` |

**Order:** macOS stores each item's position in the owning app's defaults as `"NSStatusItem Preferred Position <name>"`, measured in pixels from the right edge (larger = further left). `<name>` is chosen by the app (`Item-0`, a UUID, or `Sound`/`Battery`/`WiFi` for Control Center), so read the real key from the app's defaults instead of guessing:

```bash
defaults read <bundle-id> | grep "NSStatusItem Preferred Position"
```

- The value is read only when the app creates its status item, so after `darwin-rebuild switch` restart the app (`killall ControlCenter` for built-in items) to apply it.
- Rearranging with `⌘`-drag overwrites the value until the next switch and restart. To change the order, `⌘`-drag the items into place, read the new values, and copy them into `nix-darwin/default.nix`.
- Positions are pixel offsets, so adding or removing items, or icons changing width, can swap neighbors. Re-capture the values when that happens.
- Only apps that persist their position (i.e., the key appears after a `⌘`-drag) can be ordered this way.

**Visibility:** on macOS 26, the per-app toggles are stored in the protected `~/Library/Group Containers/group.com.apple.secure-control-center-preferences` container, which cannot be read or written from the shell. They persist across reboots but must be set again by hand on a new Mac.

### Rex Server State

On macOS, [Home Manager](home-manager/programs/rex/default.nix) links `~/.local/state/rex` to `~/Library/Application Support/rex`. Rex 1.0.1 uses the first path when the shell exports `XDG_STATE_HOME` and the second when it is unset. Sharing the directory keeps the same server identity, sessions and [Tailscale node state](https://pkg.go.dev/tailscale.com/tsnet#example-Server-Dir) across launches. Only the link is managed. The state stays outside Git and the Nix store.

**First migration.** Before `make switch`, check which `host-id` matches the running server. If the active directory will move, save your work, close all Rex sessions, quit the GUI and run `rex server stop --if-idle` from another terminal. Wait until the server has stopped before moving its files.

| Existing state | What `make switch` does |
| --- | --- |
| Both directories | Keeps Application Support and backs up the XDG directory as `~/.local/state/rex.backup`. To keep XDG instead, move the Application Support directory aside before switching. |
| XDG only | Moves the directory into Application Support before linking. |
| Application Support only | Links to the existing directory. |
| Neither | Creates a private directory in Application Support and links to it. |

```sh
# Before migration, compare the live host ID with the two local files.
rex --autostart=false server status --json | jq -r .host_id
for dir in "$HOME/Library/Application Support/rex" "$HOME/.local/state/rex"; do
  if [ -f "$dir/host-id" ]; then printf '%s  ' "$dir"; cat "$dir/host-id"; fi
done

# After make switch, both paths should resolve to the same directory.
test -L "$HOME/.local/state/rex" && \
  test "$HOME/.local/state/rex" -ef "$HOME/Library/Application Support/rex" && \
  echo "Rex state is shared"
```

### Rex GUI Settings

Rex's scriptable config (`home-manager/programs/rex/init.lua`) and theme source (`home-manager/programs/rex/tokyonight_night`) are symlinked via Home Manager, while GUI settings and imported custom themes live in `com.superlogical.rex` UserDefaults. Rather than hardcoding GUI preferences in `nix-darwin` and updating them manually after each GUI change, `home-manager/programs/rex/settings-sync.py` captures and applies an allowlisted snapshot at `home-manager/programs/rex/gui-settings.plist`:

The table records the current snapshot, not a claim that every value differs from Rex's defaults. Defaults not verified in the GUI are marked "unverified". Keys are prefixed with `Workspace.`.

| Key | Snapshot value | Default / GUI location |
| --- | --- | --- |
| `activityGrouping` | `priority` | unverified |
| `appearance` | `dark` | unverified; Interface → Color scheme |
| `customThemes` | custom theme data (`tokyonight_night`) | unverified; Themes |
| `darkThemeID` | `custom-826C165A-E925-4D36-9C6B-0C885B3F0375` | Merino Dark (Default); Themes → Dark Mode |
| `inactivePaneContentOpacity` | approx. `0.86` (86%) | unverified; Interface → Customize panes → Inactive Panes → Content opacity |
| `inactivePaneSurfaceOpacity` | approx. `0.84` (84%) | unverified; Interface → Customize panes → Inactive Panes → Surface opacity |
| `interfaceStyle` | `blendTheme` | unverified |
| `launchKeyboardLayoutID` | `com.apple.keylayout.ABC` | unverified |
| `lightThemeID` | `merino-light` | Merino Light (Default); Themes → Light Mode |
| `paneHeaderVisibility` | `never` (Hidden) | unverified; Interface → Pane header behavior |
| `shellIconTheme` | `themedAlt` | unverified |
| `showsPaneHeaders` | `false` | unverified |
| `tabIconTintMode` | `off` | unverified |
| `tabsFillAvailableSpace` | `true` | unverified |
| `terminalFontPointSize` | `12.0` | unverified; Terminal → Font size |
| `terminalImproveTextContrast` | `false` (OFF) | unverified; Terminal → Colors → Improve text contrast (was ON before this change) |

Verification: after setting both inactive-pane opacities to 100% in the GUI, `make rex-apply` with Rex closed restored them to 70% on relaunch. In a separate test, changing Font size to 21.5 in the GUI and applying the then-22-point snapshot with Rex closed restored it to 22 on relaunch. Contrast OFF was already set and remained unchanged. After the test, Font size was later set to 21.0 and captured at the time; the snapshot now specifies 12.0. The inactive-pane opacities were later set to 86% (content) and 84% (surface) and captured.

- **Capture after GUI changes:** `make rex-capture` reads `com.superlogical.rex` via `defaults export` and updates `gui-settings.plist` atomically (backing up the previous snapshot if changed). Safe to run while Rex is running, though ensure recent GUI edits are settled.
- **Inspect drift:** `make rex-diff` (or `python3 home-manager/programs/rex/settings-sync.py apply --dry-run`) shows planned additions, updates, and deletions without modifying preferences.
- **Apply on another Mac:** quit Rex (`Cmd+Q`), run `make rex-apply`, then relaunch Rex. `apply` refuses to run while Rex is open so `cfprefsd` and the app do not overwrite applied changes, and it is intentionally excluded from `make` (`all`).
- **Backups & rollback:** before changing `gui-settings.plist` or `com.superlogical.rex`, a `0600` backup snapshot is saved under `~/Library/Application Support/RexSettingsSync` (`0700`). To restore a pre-apply backup, quit Rex and run:

  ```bash
  python3 home-manager/programs/rex/settings-sync.py apply "$HOME/Library/Application Support/RexSettingsSync/<backup>.plist"
  ```

- **Curated scope & safety:** only explicitly curated portable GUI keys in `MANAGED_KEYS` (appearance, interface/icon/tab/pane styles, activity grouping, launch keyboard layout, and `Workspace.customThemes`) are captured or touched. Connection targets (`RexSync.*`), server/tailnet/CORS settings (`rex.*`), path/activity/session history (`InsertPath.recentPaths.v2`, `Workspace.lastFocusedSession`, `Workspace.programActivitySeen`), window frames (`NS*`), updater state (`SU*`), and one-time onboarding/prompt/migration flags are excluded and preserved untouched on apply. If a new GUI key appears in UserDefaults after changing a setting in Rex, `capture` reports it as unclassified for review instead of capturing it automatically.
- **Testing:** `make rex-test` runs isolated tests against temporary plist files and never modifies live Rex settings.

## Appendix

### HHKB Studio Cheat Sheet

`hardware/` holds backups of the settings written to the keyboards. Load a `.hks` file in Happy Hacking Keyboard.app (the keymap tool) and write it to the keyboard.

```
hardware/
├── hhkb-studio/   HHKB Studio (PD-ID100Y)
│   ├── factory.hks   Factory settings backup
│   └── custom.hks    Custom settings
└── hhkb-hybrid/   HHKB Professional HYBRID (PD-KB800YNS)
    ├── factory.hks   Factory settings backup
    └── custom.hks    Custom settings
```

Key names follow the US layout manual (`Control` is left of `A`, `Delete` is at the right end of the Tab row). `Fn` below is `Fn1`, the key right of right `Shift` in Profile1. `Left Cmd` (left of `Space`) does not trigger these system operations.

#### Profiles

| No. | Use |
| --- | --- |
| 1 | macOS and Windows (customized from the Windows factory settings; Windows also needs the [Installation (Windows)](#installation-windows) steps) |
| 2 | macOS factory settings |
| 3 | Windows factory settings |
| 4 | Windows factory settings |

- After `Fn` + `C`, the LED at the current profile number blinks white. Pressing a number lights the target position white, and the LED turns off when the switch is done.
- `Fn` + `V` lights the LEDs once each in this order: all four white, the current profile position white, then the connection position blue. All four light blue when connected via USB.
- The keyboard applies the last used profile at power-on.

#### Bluetooth

Up to four devices can be registered, one per number key `1`–`4`.

| Action | Keys |
| --- | --- |
| Pair the first device | `Fn` + `Q` |
| Pair another device | `Fn` + `Q`, then `Fn` + `Control` + `1`–`4` |
| Switch to a registered device | `Fn` + `Control` + `1`–`4` |
| Switch to USB | Plug in the USB cable, then `Fn` + `Control` + `0` |
| Remove one registration | `Fn` + `Q`, then `Fn` + `Control` + `Delete` + `1`–`4` |
| Remove all registrations | `Fn` + `Q`, then `Fn` + `Z` + `Delete` |
| Leave pairing standby or pairing mode | `Fn` + `X` |

##### Pairing

1. Slide the power switch on the back outward to turn the keyboard on (green is visible).
2. Press `Fn` + `Q` to enter pairing standby. The LEDs flow blue from side to side.
3. For the first device, just wait. For another device, choose a slot with `Fn` + `Control` + a number key. Pairing mode starts when the LED at that position blinks blue quickly.
4. On the device, select `HHKB-Studio<number>` in the Bluetooth settings and enter the displayed number.
5. The LEDs turn off when the connection completes.

- Choosing a registered number overwrites the old registration.
- Plugging in a USB cable alone does not switch to USB.

##### Power saving and battery

- On battery, the keyboard enters power-saving mode after 30 minutes without input (10 minutes in pairing mode).
- Press `Return` to wake it. When powered via USB or with DIP switch SW6 on, any key wakes it.
- The leftmost LED blinking orange once every 30 seconds means the battery is low. Blinking twice every 15 seconds means the batteries need replacing.

#### Pointing stick and gesture pad

- Hold the middle mouse button (`Fn2`) and press `1`–`4` (cursor speed, 4 levels), `B`/`G` (fine-tune, 28 steps), or `6`–`9` (gesture pad sensitivity).
- The cursor speed starts at level 1. Choose a rough level first, then fine-tune with `B` / `G`.
- The LEDs blink white twice when fine-tuning reaches the minimum or maximum.
- The gesture pad sensitivity starts at medium.

#### References

- [Key operations for pairing and switching modes](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/use_fnkeys_ope.html)
- [Connecting via Bluetooth](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/connect_bluetooth.html)
- [Switching the connected device](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/connect_device_switch.html)
- [LED indicator states](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/led_status.html)
- [Profiles](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/profile.html)
- [Pointing stick speed](https://happyhackingkb.com/manual/studio/ug-us/jp/ug/topic/set_pointingstick_speed.html)

<a id="installation-windows"></a>
<details>
<summary><h3>Installation (Windows)</h3></summary>

Windows uses the same HHKB Studio profile as macOS (Profile1 in `hardware/hhkb-studio/custom.hks`), so switching the Bluetooth connection between the two needs no profile switch. A Scancode Map registry entry and an AutoHotkey v2 script, `windows/autohotkey/mac-keybindings.ahk`, turn the Mac keys into their Windows equivalents.

1. **Write the keymap (on the Mac).** Connect the HHKB Studio via USB and write `hardware/hhkb-studio/custom.hks` with Happy Hacking Keyboard.app. The keymap is stored in the keyboard, so Windows needs no keymap tool. Use Profile1 on both machines. Check it with `Fn` + `V` and switch with `Fn` + `C`, then `1` (see [Profiles](#profiles)).

2. **Install Git and AutoHotkey v2, clone this repository, and start the script.** Run the following in PowerShell.

   ```powershell
   # Install Git and AutoHotkey v2
   winget install --id Git.Git -e
   winget install --id AutoHotkey.AutoHotkey -e

   # Reload PATH so the new git works in this session
   $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')

   # Clone this repository (public, so no SSH key is needed)
   $dotfiles = "$HOME\dotfiles"
   git clone https://github.com/shuntaka9576/dotfiles.git $dotfiles

   # Run the script at sign-in via a shortcut in the Startup folder
   $script = "$dotfiles\windows\autohotkey\mac-keybindings.ahk"
   $lnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'mac-keybindings.lnk'
   $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
   $shortcut.TargetPath = $script
   $shortcut.Save()

   # Start it now
   Invoke-Item $script
   ```

   AutoHotkey Dash opens after the install. It is only a menu for writing scripts, so close it. The running script shows a green "H" icon in the system tray, whose menu has Reload Script, Suspend Hotkeys, and Exit.

3. **Remap the right Win key to right Ctrl and disable Win + L and Win + H.** Run the following in PowerShell as administrator, then restart Windows. It replaces any existing Scancode Map. Win + L (screen lock) and Win + H (voice typing) are handled by Windows before AutoHotkey sees them, so they are disabled to let left ◇ + `L` / `H` work as → / ←. Lock the screen from the Start menu or Ctrl + Alt + Delete instead.

   ```powershell
   # Make the right Win key (the right ◇ key, Right Cmd in Profile1) send right Ctrl for every keyboard
   # Layout: 8-byte header, entry count including the terminator, then (new, old) scancode pairs
   $map = [byte[]](0,0,0,0, 0,0,0,0, 2,0,0,0, 0x1D,0xE0,0x5C,0xE0, 0,0,0,0)
   New-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layout' -Name 'Scancode Map' -PropertyType Binary -Value $map -Force

   # Disable Win + L (screen lock) so that left ◇ + L reaches the script
   $policy = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\System'
   New-Item -Path $policy -Force | Out-Null
   New-ItemProperty -Path $policy -Name 'DisableLockWorkstation' -PropertyType DWord -Value 1 -Force

   # Disable Win + H (voice typing) so that left ◇ + H reaches the script (takes effect after Explorer restarts)
   $advanced = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
   New-ItemProperty -Path $advanced -Name 'DisabledHotkeys' -PropertyType String -Value 'H' -Force
   ```

4. **Keyboard layout.** Set the hardware keyboard layout to English (101/102 keys) under Settings > Time & language > Language & region > Japanese > Language options.

5. **Check.** Right ◇ + `C` / `V` and left ◇ + `C` / `V` copy and paste, left ◇ + `H/J/K/L` move the cursor, and right ◇ + `L` in a browser moves to the address bar instead of locking the screen.

#### Key conversion notes

Profile1 sends Mac keys, and Windows converts them as follows (see [Shortcuts](#shortcuts) for the mapped Mac shortcuts).

| Key | Arrives on Windows as | Converted by |
| --- | --- | --- |
| Right ◇ (`Right Cmd`) | Right Win | The Scancode Map, into right Ctrl. This happens at the OS level, so Command + C/V/Z and the like act as Ctrl + C/V/Z without the script, and Command + L never locks the screen (Win + L) |
| Left ◇ (`Left Cmd`) + `H/J/K/L` | Left Win + `H/J/K/L` | The script, into arrow keys. Win + L would lock the screen and Win + H would start voice typing, so step 3 disables both |
| Left ◇ + bottom-left + `H/L` | Left Win + Alt + `H/L` | The script, into Ctrl + ←/→ (move by word) |
| Left ◇ + `Z/X/C/V/P/E/S/R/T/I/U` | Left Win + the same key | The script, into Ctrl + the same key (otherwise Win + E opens Explorer, Win + R opens Run, and so on) |

The script remaps only right Ctrl combinations for the Command key, so left Ctrl shortcuts such as those in a terminal are untouched. Fn + `Right Option` stays `Right Option` to match macOS, Left ◇ arrives as left Win, so tapping it alone opens the Start menu. Use Command + Space for Windows Search.

If left ◇ + `C` opens Copilot (Win + C), the script is not running or is out of date (pull and choose Reload Script from the tray icon), or the focused window runs as administrator, which a script started without administrator rights cannot remap.

#### Update and uninstall

```powershell
# Pull the latest script and restart it (#SingleInstance Force replaces the running one)
git -C "$HOME\dotfiles" pull
Invoke-Item "$HOME\dotfiles\windows\autohotkey\mac-keybindings.ahk"

# Stop running the script at sign-in
Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup')) 'mac-keybindings.lnk')

# Restore the right Win key (as administrator, then restart Windows)
Remove-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layout' -Name 'Scancode Map'

# Re-enable Win + L
Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\System' -Name 'DisableLockWorkstation'

# Re-enable Win + H (takes effect after Explorer restarts)
Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'DisabledHotkeys'
```

</details>

## Troubleshooting

### Renovate Debugging

```bash
# Test locally
renovate --platform=local

# Debug mode
renovate --platform=local --log-level=debug
```

### Reset mise

```bash
mise uninstall node --all
mise uninstall python --all
mise uninstall go --all
mise uninstall rust --all
```

### Reset homebrew

```bash
brew list --formula | xargs brew uninstall --force
```
<details>
<summary>Codex CLI: Chrome and Computer Use (macOS)</summary>

Check:
- In macOS System Settings, check ChatGPT's Google Chrome.app access under Privacy & Security → Files and Folders. In ChatGPT settings, check Google Chrome and retry; it showed "Installed" after access was allowed.
- In ChatGPT settings → Computer use, check "Any app". Enabling it installed the Computer Use plugin in the tested setup.
- Start a new Codex CLI session after changing settings. Use `/mcp` to inspect tool status; the existing session did not load Chrome or Computer Use in this test.
- Check `~/.codex/config.toml` for `[mcp_servers.cua_repl]` and its `enabled` state. In the final test this older entry was disabled, while the separate Computer Use plugin worked; it is not evidence that enabling the entry is required.
- Test Chrome with `example.com`, and Computer Use with a Finder screenshot and a click on an empty title-bar area.

Observed with Codex CLI v0.179.0 in Rex: Chrome opened `example.com` and returned its title. Computer Use captured Finder and clicked its empty title bar once without error. The session reported `node_repl` connected and `cua_repl` disabled. Standalone pointer movement was not available in that test.

Unresolved: when the older `cua_repl` entry was enabled with ChatGPT.app as its command, initialization failed with a connection-closed error. The cause and its relationship to [openai/codex#20851](https://github.com/openai/codex/issues/20851) are unconfirmed.

</details>

<a id="rex-tailscale-troubleshooting"></a>

<details>
<summary>Rex: Reconnect an iPhone over Tailscale</summary>

If Rex is unavailable after a restart, first check [Open Rex at login](#macos-login-items) and run `rex --autostart=false server status`. If the host ID changed or the name gained a `-1` suffix, verify the [shared state directory](#rex-server-state) before signing in again or editing grants. If Tailscale Ping succeeds but Rex times out, compare the live Rex node's IP with both TCP 443 grants. Ping alone does not verify access to HTTPS.

**Check the connection.**

1. On the Mac, open **Rex → Settings → Server**. Check that the server is running, **Serve over Tailscale** is on and **Limit access to your Tailscale account** is still enabled. Copy the **Remote Address**.
2. In [Tailscale Machines](https://console.tailscale.com/admin/machines), find the Mac's **Rex** node by matching its MagicDNS name to that address. The Mac itself has a separate node. Verify the owner and current IPv4 address. A suffix such as `-1` can indicate a second registration. Check which node is live before renaming or deleting anything.
3. In [Access controls → Policies](https://console.tailscale.com/admin/acls/visual/general-access-rules), check the two grants below against the live device records. If the Mac Rex IP changed, replace the old destination on both grants. Review the JSON preview before saving each change. Keep the sources and port restricted.

| Source | Destination | Protocol and port |
| --- | --- | --- |
| iPhone's Tailscale node | Mac Rex node | `tcp:443` |
| `rex-iphone` (Rex on iOS) | Mac Rex node | `tcp:443` |

4. If the HTTPS listener still uses an old name, toggle **Serve over Tailscale** off and on once. This interrupts remote access. Leave the server running and stay signed in. Wait for the certificate request to finish and confirm that the Remote Address matches MagicDNS.
5. On the iPhone, open **Rex → Remote Hosts** and reconnect. If the host is missing, select **Add Host → Set Up Manually** and enter the full HTTPS Remote Address. Check for **Connected** and a successful request from `rex-iphone` in the Mac log.

**Check the Mac logs.**

```sh
(
cd "$HOME/Library/Application Support/rex" || exit 1
grep -hE 'tailnet https listener ready|requesting tailnet https certificate' servers/*.log | tail -5
grep -h 'node=rex-iphone' servers/*.log | tail -3
)
```

Keep logs, node state, keys and pairing codes out of Git. The GUI preferences managed by `make rex-apply` exclude Tailscale state and do not update the grants.

**Incident on 2026-12-28.** The old state under `~/.local/state/rex` and the active state under `~/Library/Application Support/rex` had different host IDs. The HTTPS listener initially used a name ending in `-1`. Restarting the Tailscale listener obtained a certificate for the current name, but connections still timed out. Both grants still pointed at the previous node. Updating their destinations restored the iPhone connection. The server logged requests from `rex-iphone` at 12:54 JST.

</details>
