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

### Manual Application Installation

- Happy Hacking Keyboard.app

### Installation (Windows)

Windows uses the same HHKB Studio profile as macOS (Profile1 in `hardware/hhkb-studio/custom.hks`), so switching the Bluetooth connection between the two needs no profile switch. A Scancode Map registry entry and an AutoHotkey v2 script, `windows/autohotkey/mac-keybindings.ahk`, turn the Mac keys into their Windows equivalents. See [`hardware/README.md`](hardware/README.md) for the keyboard side.

Run the following in PowerShell.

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

Then run the following in PowerShell as administrator, and restart Windows. It replaces any existing Scancode Map.

```powershell
# Make the right Win key (the right ◇ key, Right Cmd in Profile1) send right Ctrl for every keyboard
# Layout: 8-byte header, entry count including the terminator, then (new, old) scancode pairs
$map = [byte[]](0,0,0,0, 0,0,0,0, 2,0,0,0, 0x1D,0xE0,0x5C,0xE0, 0,0,0,0)
New-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layout' -Name 'Scancode Map' -PropertyType Binary -Value $map -Force
```

After that, complete the following steps.

1. **Keyboard layout.** Set the hardware keyboard layout to English (101/102 keys) under Settings > Time & language > Language & region > Japanese > Language options.
2. **HHKB profile.** Use Profile1, the same one as on macOS. Check it with `Fn` + `V` and switch with `Fn` + `C`, then `1` if needed.

AutoHotkey Dash opens after the install. It is only a menu for writing scripts, so close it. The running script shows a green "H" icon in the system tray, whose menu has Reload Script, Suspend Hotkeys, and Exit.

#### Key bindings

In Profile1 the right ◇ key (the Command position) sends right Win, and the Scancode Map turns it into right Ctrl at the OS level, so Command + C/V/Z and the like act as Ctrl + C/V/Z without the script, and Command + L never locks the screen. The script remaps only right Ctrl combinations, so left Ctrl shortcuts such as those in a terminal are untouched.

| Mac shortcut | Windows action |
| --- | --- |
| Command + ←/→ | Home / End |
| Command + ↑/↓ | Ctrl+Home / Ctrl+End |
| Command + Z/X/C/V on the thumb `Fn3` layer (sent as left Win + Z/X/C/V) | Ctrl+Z/X/C/V |
| Option + ←/→ | Ctrl+←/→ (move by word), replacing Alt+←/→ (browser back/forward) |
| Command + Delete | Delete to line start |
| Option + Delete | Ctrl+Backspace (delete word) |
| Command + Tab | Switch apps |
| Command + Q | Alt+F4 |
| Command + Space | Windows Search |
| Command + Shift + 4 | Region screenshot |
| Control + Space | Toggle IME |

#### Update and uninstall

```powershell
# Pull the latest script and restart it (#SingleInstance Force replaces the running one)
git -C "$HOME\dotfiles" pull
Invoke-Item "$HOME\dotfiles\windows\autohotkey\mac-keybindings.ahk"

# Stop running the script at sign-in
Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup')) 'mac-keybindings.lnk')

# Restore the right Win key (as administrator, then restart Windows)
Remove-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layout' -Name 'Scancode Map'
```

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

To preserve Bluetooth switching, tmux bindings (`Left Alt` + `h/j/k/l` and thumb `Fn` + `H/J/K/L`), left-hand copy/paste, and Aqua Voice without conflicts, `hardware/hhkb-studio/custom.hks` (`Profile1`, shared by macOS and Windows) uses the following layout:

| Key Position | Assignment (`Profile1`) | Purpose |
| --- | --- | --- |
| Left of `A` | `Left Ctrl` | Primary `Ctrl` |
| Right of Right `Shift` | `Fn1` | Dedicated to HHKB system shortcuts (Bluetooth switching `Fn + Ctrl + 1`–`4`, USB `Fn + Ctrl + 0`, profile switching `Fn + C`) |
| Bottom-left | `Left Alt` | tmux navigation (`M-h/j/k/l`, etc.) |
| Left of `Space` | `Fn3` | Thumb-accessible layer: `H/J/K/L` arrow movement and `Z/X/C/V` shortcuts (`Cmd+Z/X/C/V`, turned into `Ctrl+Z/X/C/V` on Windows by the AutoHotkey script). Using `Fn3` avoids accidentally triggering `Fn1 + C` profile-switch mode |
| Right of `Space` | `Right Cmd` | General `Cmd` shortcuts (`⌘+Tab`, `⌘+Click`, etc.). Windows turns it into `Right Ctrl` with a Scancode Map |
| Bottom-right (default Right `Alt` position) | `Right Option` | Dedicated Aqua Voice activation key (no conflict with `Left Ctrl`, `Right Cmd`, or the built-in MacBook keyboard) |

- **HHKB Studio Keymap Tool:** Connect via USB and write `hardware/hhkb-studio/custom.hks` to the keyboard (see [`hardware/README.md`](hardware/README.md) for the HHKB Studio cheat sheet).
- **Aqua Voice:** Open **Settings → Keybindings** and assign **Right `Option`** as the activation shortcut. Using a standard HID key instead of OS-level `hidutil`/Karabiner remapping keeps Aqua Voice working consistently across Bluetooth-switched Macs.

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
