-- Rex (https://www.superlogical.com/rex/) configuration
-- Based on https://tellme.tokyo/post/2026/12/16/rex/

-- tmux-style prefix (ctrl+s) key sequences
rex.bind("ctrl+s>ctrl+s", "pane.send_key", { key = "ctrl+s" })
rex.bind("ctrl+s>v", "pane.split", { direction = "right" })
rex.bind("ctrl+s>x", "pane.close")
rex.bind("ctrl+s>shift+h", "pane.resize", { direction = "left" })
rex.bind("ctrl+s>n", "client.tab.next")
rex.bind("ctrl+s>p", "client.tab.previous")

-- rex-workspaces: a session per repository, a tab per git worktree
-- Installed via Homebrew (babarot/tap/rex-workspaces)
local lua = "/opt/homebrew/share/rex-workspaces/lua/"
package.path = lua .. "?.lua;" .. lua .. "?/init.lua;" .. package.path

local workspaces = require("rex-workspaces")
workspaces.setup({
  repos = "ghq list --full-path",
  layout = function(wt)
    -- Claude Code on top, shell below
    return rex.layout.vertical(0.67, workspaces.pane(wt, "claude"), workspaces.pane(wt))
  end,
})
rex.bind("cmd+n", "workspaces_open_repo")
rex.bind("ctrl+cmd+n", "workspaces_open")
