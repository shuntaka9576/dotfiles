-- Rex (https://www.superlogical.com/rex/) configuration
-- Based on https://tellme.tokyo/post/2026/12/16/rex/ and home-manager/programs/tmux/.tmux.conf

local VIM_DIRECTIONS = {
  left = "h",
  down = "j",
  up = "k",
  right = "l",
}

local function is_interactive_client(ctx)
  return ctx.client_id ~= nil and (ctx.origin == "key" or ctx.origin == "palette")
end

local function is_vim_process(name)
  if not name or name == "" then
    return false
  end
  local base = name:lower():match("([^/]+)$") or name:lower()
  base = base:gsub("^%-", "")
  return base == "vi"
    or base == "vim"
    or base == "nvim"
    or base == "gvim"
    or base == "view"
    or base == "gview"
    or base == "vimdiff"
    or base == "nvimdiff"
    or base == "vimx"
end

local function session_view_attached(session_id)
  local view, err = rex.session.view({ session_id = session_id })
  if view == nil and tostring(err):find("not attached", 1, true) then
    rex.call("session.attach", { session_id = session_id })
    view, err = rex.session.view({ session_id = session_id })
  end
  return view, err
end

local function tokyonight_theme_path()
  local home = os.getenv("HOME") or ""
  local xdg = os.getenv("XDG_CONFIG_HOME")
  local config_base = (xdg and xdg ~= "") and xdg or (home .. "/.config")
  local candidates = {
    config_base .. "/rex/themes/tokyonight_night",
    home .. "/dotfiles/home-manager/programs/rex/tokyonight_night",
  }
  for _, path in ipairs(candidates) do
    local f = io.open(path, "r")
    if f then
      f:close()
      return path
    end
  end
  return nil, candidates[1]
end

local function active_window_state(session_id)
  local view = session_view_attached(session_id)
  if not view then
    return nil
  end
  for _, w in ipairs(view.windows or {}) do
    if w.window_id == view.active_window_id then
      return w
    end
  end
  return nil
end

-- Vim-aware pane focus (matches tmux-navigator in .tmux.conf)
rex.action({
  name = "focus_pane_or_vim",
  title = "Focus Pane (Vim-aware)",
  description = "Move focus to an adjacent pane, or send Ctrl+W h/j/k/l when Vim/Neovim is active",
  category = "Pane",
  args = { direction = "string" },
  run = function(ctx, args)
    local dir = args.direction
    local key = VIM_DIRECTIONS[dir]
    if not key then
      error("unknown direction: " .. tostring(dir))
    end
    local proc = ctx.block_id
      and rex.block.call("com.superlogical.terminal", "process", {
        session_id = ctx.session_id,
        block_id = ctx.block_id,
      })
    local fg = proc and proc.foreground
    local name = fg and (fg.name or fg.argv0)
    if is_vim_process(name) then
      if is_interactive_client(ctx) then
        rex.client.queue("pane.send_key", { key = "ctrl+w" })
        rex.client.queue("pane.send_key", { key = key })
      else
        rex.block.call("com.superlogical.terminal", "write", {
          session_id = ctx.session_id,
          block_id = ctx.block_id,
          data = "\23" .. key,
        })
      end
      return { target = "vim", direction = dir }
    end
    if is_interactive_client(ctx) then
      rex.client.queue("pane.focus", { direction = dir })
    else
      rex.session.focus_direction({ session_id = ctx.session_id, direction = dir, wrap = true })
    end
    return { target = "pane", direction = dir }
  end,
})

-- Called from Neovim at a window edge to focus the adjacent Rex pane (mirrors nvim-tmux-navigation)
rex.action({
  name = "focus_pane_from_vim",
  title = "Focus Pane (From Vim)",
  description = "Move focus to an adjacent Rex pane when Vim/Neovim is at a window edge (no-op while zoomed)",
  category = "Pane",
  args = { direction = "string" },
  run = function(ctx, args)
    local dir = args.direction
    if not VIM_DIRECTIONS[dir] then
      error("unknown direction: " .. tostring(dir))
    end
    local win = active_window_state(ctx.session_id)
    if win then
      if ctx.block_id and win.focused_block_id and win.focused_block_id ~= ctx.block_id then
        return { target = "unfocused", direction = dir }
      end
      if
        (win.zoomed_block_id ~= nil and win.zoomed_block_id ~= "")
        or (ctx.block_id and win.tiled_zoomed_block_id == ctx.block_id)
      then
        return { target = "zoomed", direction = dir }
      end
    end
    if is_interactive_client(ctx) then
      rex.client.queue("pane.focus", { direction = dir, wrap = true })
    else
      rex.session.focus_direction({ session_id = ctx.session_id, direction = dir, wrap = true })
    end
    return { target = "pane", direction = dir }
  end,
})

-- Sort tabs alphabetically by label (matches tmux-sort-windows.sh on M-S)
rex.action({
  name = "sort_tabs",
  title = "Sort Tabs Alphabetically",
  description = "Sort tabs in the current session alphabetically (case-insensitive)",
  category = "Tab",
  keywords = "tab window sort order alphabetical",
  run = function(ctx)
    local view, err = session_view_attached(ctx.session_id)
    if not view then
      error(err or "failed to read session view")
    end
    local windows = view.windows or {}
    if #windows < 2 then
      return { moved = 0 }
    end
    local sorted = {}
    for i, w in ipairs(windows) do
      sorted[i] = {
        window_id = w.window_id,
        key = (w.label or ""):lower(),
        orig = i,
      }
    end
    table.sort(sorted, function(a, b)
      if a.key ~= b.key then
        return a.key < b.key
      end
      return a.orig < b.orig
    end)
    local already_sorted = true
    for i = 1, #windows do
      if sorted[i].window_id ~= windows[i].window_id then
        already_sorted = false
        break
      end
    end
    if already_sorted then
      return { moved = 0 }
    end
    for _, w in ipairs(sorted) do
      local _, move_err = rex.session.move_window({
        session_id = ctx.session_id,
        window_id = w.window_id,
      })
      if move_err then
        error(move_err)
      end
    end
    return { moved = #sorted }
  end,
})

-- Switch to any tab across all sessions (matches tmux choose-tree -w on M-w)
rex.action({
  name = "pick_tab",
  title = "Switch Tab…",
  description = "Choose a tab across all sessions",
  category = "Tab",
  keywords = "tab window switch choose-tree",
  run = function(ctx)
    local listed, err = rex.call("session.list", {})
    if not listed then
      error(err or "failed to list sessions")
    end
    local items = {}
    local targets = {}
    for _, s in ipairs(listed.sessions or {}) do
      local view = session_view_attached(s.session_id)
      local s_label = (s.label and s.label ~= "") and s.label or s.session_id
      for idx, w in ipairs(view and view.windows or {}) do
        local id = tostring(#items + 1)
        local w_label = (w.label and w.label ~= "") and w.label or ("Tab " .. tostring(idx))
        local detail = (s.session_id == ctx.session_id and w.window_id == view.active_window_id) and "current" or ""
        items[#items + 1] = {
          id = id,
          title = w_label,
          subtitle = s_label,
          detail = detail,
        }
        targets[id] = { session_id = s.session_id, window_id = w.window_id }
      end
    end
    if #items == 0 then
      return
    end
    local choice = rex.ui.pick({
      title = "Switch Tab",
      placeholder = "Filter tabs across sessions…",
      items = items,
    })
    if not choice then
      return
    end
    local target = targets[choice]
    if target and ctx.client_id then
      rex.client.queue("session.select", {
        session_id = target.session_id,
        window_id = target.window_id,
      })
    end
    return target
  end,
})

-- Create a named session (matches tmux M-N command-prompt "new-session -n '%1'")
rex.action({
  name = "new_named_session",
  title = "New Named Session…",
  description = "Prompt for a name and create a new session",
  category = "Session",
  keywords = "session new create name",
  args = { name = "string?" },
  run = function(ctx, args)
    local name = args and args.name
    if name == nil then
      local input, why = rex.ui.input({
        title = "New Session",
        placeholder = "Session name (leave blank for automatic)",
        confirm = "Create Session",
      })
      if input == nil then
        if why == "cancelled" or why == "timeout" then
          return
        end
        error("could not read session name: " .. tostring(why))
      end
      name = input
    end
    local req = {
      initial_windows = {
        {
          layout = rex.layout.block({ flavor = "com.superlogical.terminal.shell" }),
        },
      },
    }
    if name ~= "" then
      req.label = name
    end
    local created, err = rex.call("session.create", req)
    if not created then
      error(err or "failed to create session")
    end
    if is_interactive_client(ctx) then
      rex.client.queue("session.select", { session_id = created.session_id })
    end
    return created
  end,
})

-- Official theme import helper for new environments (preserves existing themes/settings)
rex.action({
  name = "import_tokyonight_theme",
  title = "Theme: Import Tokyo Night",
  description = "Import tokyonight_night via Rex's official importer (run once on a new machine)",
  category = "Themes",
  keywords = "theme tokyo night dark color palette import",
  run = function(ctx)
    if not ctx.client_id then
      error("import_tokyonight_theme must be run from the Rex app")
    end
    local path, expected = tokyonight_theme_path()
    if not path then
      error("theme file not found: " .. expected)
    end
    rex.client.queue("client.theme.import", { path = path })
    return { path = path }
  end,
})

-- Existing tmux-style prefix (ctrl+s) key sequences (preserved and extended)
rex.bind("ctrl+s>ctrl+s", "pane.send_key", { key = "ctrl+s" })
rex.bind("ctrl+s>v", "pane.split", { direction = "right" })
rex.bind("ctrl+s>s", "pane.split", { direction = "down" })
rex.bind("ctrl+s>x", "pane.close")
rex.bind("ctrl+s>z", "pane.zoom")
rex.bind("ctrl+s>[", "pane.copy_mode.enter")
rex.bind("ctrl+s>h", "focus_pane_or_vim", { direction = "left" })
rex.bind("ctrl+s>j", "focus_pane_or_vim", { direction = "down" })
rex.bind("ctrl+s>k", "focus_pane_or_vim", { direction = "up" })
rex.bind("ctrl+s>l", "focus_pane_or_vim", { direction = "right" })
rex.bind("ctrl+s>shift+h", "pane.resize", { direction = "left" })
rex.bind("ctrl+s>shift+j", "pane.resize", { direction = "down" })
rex.bind("ctrl+s>shift+k", "pane.resize", { direction = "up" })
rex.bind("ctrl+s>shift+l", "pane.resize", { direction = "right" })
rex.bind("ctrl+s>n", "client.tab.next")
rex.bind("ctrl+s>p", "client.tab.previous")

-- tmux.conf prefix (ctrl+k) key sequences
rex.bind("ctrl+k>ctrl+k", "pane.send_key", { key = "ctrl+k" })
rex.bind("ctrl+k>h", "focus_pane_or_vim", { direction = "left" })
rex.bind("ctrl+k>j", "focus_pane_or_vim", { direction = "down" })
rex.bind("ctrl+k>k", "focus_pane_or_vim", { direction = "up" })
rex.bind("ctrl+k>l", "focus_pane_or_vim", { direction = "right" })
rex.bind("ctrl+k>[", "pane.copy_mode.enter")
rex.bind("ctrl+k>z", "pane.zoom")
rex.bind("ctrl+k>x", "pane.close")

-- rex-workspaces: a session per repository, a tab per git worktree
-- Installed via Homebrew (babarot/tap/rex-workspaces)
local lua = "/opt/homebrew/share/rex-workspaces/lua/"
package.path = lua .. "?.lua;" .. lua .. "?/init.lua;" .. package.path

local workspaces = require("rex-workspaces")
workspaces.setup({
  -- The Rex server started by the app runs with launchd's PATH (/usr/bin:/bin:/usr/sbin:/sbin)
  bin = "/opt/homebrew/bin/rex-workspaces",
  repos = "ghq list --full-path",
  layout = function(wt)
    -- Run d in the new worktree and keep an interactive shell for its editor
    return workspaces.pane(wt, "zsh -ic 'd; exec zsh -i'")
  end,
})
rex.bind("cmd+n", "workspaces_open_repo")
rex.bind("ctrl+cmd+n", "workspaces_open")

-- Match tmux Option bindings for pickers, splits, tabs, sessions, and resizing
rex.bind("alt+t", "pane.go_to")
rex.bind("alt+s", "session.switch")
rex.bind("alt+w", "pick_tab")

rex.bind("alt+n", "client.tab.new")
rex.bind("alt+h", "client.tab.previous")
rex.bind("alt+l", "client.tab.next")
rex.bind("alt+r", "client.tab.rename")
rex.bind("alt+i", "client.tab.close")
rex.bind("alt+shift+s", "sort_tabs")

rex.bind("alt+shift+n", "new_named_session")
rex.bind("alt+j", "session.next")
rex.bind("alt+k", "session.previous")

rex.bind("alt+/", "pane.split.right")
rex.bind("alt+-", "pane.split.down")

rex.bind("alt+shift+h", "pane.resize", { direction = "left", amount = 10 })
rex.bind("alt+shift+j", "pane.resize", { direction = "down", amount = 10 })
rex.bind("alt+shift+k", "pane.resize", { direction = "up", amount = 10 })
rex.bind("alt+shift+l", "pane.resize", { direction = "right", amount = 10 })

rex.action({
  name = "pick_file",
  title = "Insert File Paths…",
  description = "Pick paths with fzf and insert them into the originating terminal",
  category = "Pane",
  run = function(ctx)
    if not ctx.session_id or not ctx.block_id then
      return
    end
    local target = { session_id = ctx.session_id, block_id = ctx.block_id }
    local info, err = rex.session.describe_block(target)
    if not info then
      error(err)
    end
    local block = info.block
    if block.creator_name ~= "com.superlogical.terminal" or not block.window_id then
      return
    end
    local server, server_err = rex.call("server.status", {})
    if not server then
      error(server_err)
    end
    if not server.host_id or server.host_id ~= block.host_id then
      error("The file picker requires a terminal on the Rex server's host")
    end
    local endpoint
    for _, listener in ipairs(server.listeners or {}) do
      if listener.transport == "unix" then
        endpoint = listener.endpoint
        break
      end
    end
    if not endpoint then
      error("The file picker requires a local Rex Unix socket")
    end

    local process, process_err = rex.block.call("com.superlogical.terminal", "process", target)
    if not process then
      error(process_err)
    end
    local foreground = process.foreground
    if not foreground or not foreground.cwd or foreground.cwd:sub(1, 1) ~= "/" then
      error("The terminal's working directory is unavailable")
    end
    local agents = { claude = true, codex = true, gemini = true }
    local function is_agent(proc)
      for _, field in ipairs({ "name", "argv0", "script", "invoked_path" }) do
        local name = (proc[field] or ""):match("([^/]+)$")
        if agents[name] then
          return true
        end
      end
      return false
    end
    local at_prefix = is_agent(foreground)
    for _, ancestor in ipairs(process.ancestors or {}) do
      at_prefix = at_prefix or is_agent(ancestor)
    end

    local layer, layer_err = rex.session.new_layer({
      session_id = ctx.session_id,
      window_id = block.window_id,
      bounds = { 0.05, 0.05, 0.9, 0.9 },
      focus = true,
      layout = rex.layout.block({
        flavor = "com.superlogical.terminal.shell",
        label = "File Picker",
        options = {
          cwd = foreground.cwd,
          command = {
            "rex-file-picker",
            endpoint,
            ctx.session_id,
            ctx.block_id,
            foreground.cwd,
            tostring(foreground.pid),
            at_prefix and "mention" or "shell",
          },
        },
      }),
    })
    if not layer then
      error(layer_err)
    end
    return layer
  end,
})
rex.bind("ctrl+f", "pick_file")
-- Match WezTerm font-size shortcuts.
rex.bind("ctrl+=", "client.font.increase")
rex.bind("ctrl+-", "client.font.decrease")
rex.bind("ctrl+0", "client.font.reset")
rex.unbind("cmd+shift+n")
