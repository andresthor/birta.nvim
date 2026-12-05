<p align="center">
  <img src="https://raw.githubusercontent.com/hugvit/birta/main/assets/readme/birta-logo.png" width="120" alt="birta logo"/>
</p>

<h3 align="center">
  birta.nvim
</h3>

<p align="center">
  Neovim plugin for <a href="https://github.com/hugvit/birta">birta</a> — a fast markdown previewer with GitHub-style rendering
</p>

## Features

- **Per-buffer preview** — each buffer gets its own server instance
- **Scroll sync** — cursor movement in Neovim scrolls the browser preview
- **Two-way checkboxes** — ticking a task in the browser reloads the buffer in Neovim
- **Theme support** — custom and bundled; GitHub, Dracula, Nord, Catppuccin, Tokyo Night, and more, with live hot-swap in the browser
- **Reading mode** — distraction-free centered layout for prose
- **Raw source view** — toggle between rendered preview and syntax-highlighted source
- **Live git diff** — see the current file's changes, or every changed note in the repository, against `HEAD` or any revision
- **Auto-cleanup** — preview stops when the buffer is deleted or Neovim exits

## Requirements

- Neovim >= 0.10
- [birta](https://github.com/hugvit/birta) CLI in your `PATH` (0.14+ for `:Birta diff`, 0.16+ for `:Birta diff!`, 0.17+ for `read_only`)

## Install

### lazy.nvim

```lua
{
  "hugvit/birta.nvim",
  cmd = { "Birta" },
  opts = {},  -- see Configuration options
}
```

### packer.nvim

```lua
use {
  "hugvit/birta.nvim",
  config = function()
    require("birta").setup()  -- see Configuration options
  end,
}
```

## Commands

| Command              | Description                                                  |
| -------------------- | ------------------------------------------------------------ |
| `:Birta start`       | Start preview for the current buffer                         |
| `:Birta stop`        | Stop preview for the current buffer                          |
| `:Birta toggle`      | Toggle preview on/off                                        |
| `:Birta diff [REV]`  | Live diff of the current file against `REV` (default `HEAD`) |
| `:Birta diff! [REV]` | Live diff of the whole git repository against `REV`          |

`:Birta diff` compares the file on disk, so the diff refreshes when you `:write`. Pass a revision to compare against an older version, e.g. `:Birta diff HEAD~1` or `:Birta diff main`. The file must be in a git repository and exist at that revision; for an untracked file, use `:Birta start` instead. `:Birta diff!` compares the whole repository of the current file or folder on one page: every added, removed and changed markdown file, e.g. `:Birta diff! main` for everything a branch changed. A buffer runs one preview or diff at a time; `:Birta stop` ends either, and so does deleting the buffer.

<sub>The previous commands `:BirtaPreview`, `:BirtaStop`, and `:BirtaToggle` have been deprecated in favor of the subcommand pattern above.</sub>

## Configuration

```lua
require("birta").setup({
  cmd = "birta",             -- path to birta binary
  theme = nil,               -- theme name or path to .toml file
  syntax_theme = nil,        -- path to .tmTheme file
  css = nil,                 -- path to custom CSS file
  port = nil,                -- fixed port (nil = auto-assign)
  no_open = false,           -- don't open browser automatically
  no_theme_swap = false,     -- disable theme switching dropdown
  no_toggle = false,         -- disable light/dark toggle
  no_header = false,         -- hide the header bar
  light = false,             -- start in light mode
  dark = false,              -- start in dark mode
  reading_mode = false,      -- start in reading mode
  raw_mode = false,          -- start in raw mode (source view)
  font_body = nil,           -- body font family
  font_mono = nil,           -- monospace font family
  static_mode = false,       -- export a self-contained HTML bundle, open it, and exit (no live server)
  out = nil,                 -- output dir for static_mode (nil = temp birta-<name> folder)
  no_front_matter = false,   -- show YAML front matter as markdown instead of a table
  no_embeds = false,         -- leave Obsidian ![[image]] embeds as plain text
  tags = false,              -- render Obsidian #tags as tags
  keep_alive = false,        -- keep serving after the last browser tab closes
  read_only = false,         -- never write the file from the browser (checkbox toggles off)
  diff_layout = nil,         -- :Birta diff layout: "auto" | "unified" | "split" (nil = birta default, auto)
  bind = nil,                -- keybinding overrides (table, see below)
})
```

All options map directly to `birta` CLI flags. `static_mode` and `out` apply only to `:Birta start`, and `diff_layout` only to `:Birta diff`.

By default, the preview stops when you close its last browser tab, and `:Birta start` opens a new one. With `keep_alive = true`, the server keeps running until `:Birta stop` or until you delete the buffer. Reopen the tab yourself at the same URL.

By default, ticking a task-list checkbox in the browser writes the change to the file. While a preview runs, the plugin reloads the buffer when its file changes on disk. If the buffer has unsaved changes, or `'autoread'` is off, it warns you instead and leaves the buffer as it is. Set `read_only = true` to keep the browser from writing your files (birta 0.17+).

If birta refuses or fails to start a preview (a missing file, a secret-shaped path such as `.env`, a binary or oversized file), the plugin shows birta's own error message.

### Keybindings

The `bind` option lets you override birta's browser keybindings. Pass a table mapping action names to key strings:

```lua
require("birta").setup({
  bind = {
    toggle_reading = "Alt+r",
    toggle_dark = "Alt+d",
    toggle_raw = "Alt+u",
    focus_theme = "Alt+t",
    exit_reading = "Escape",
  },
})
```

The default keybindings in birta are single letters (`r`, `d`, `t`) which may conflict with browser extensions like Vimium. Use `Alt+` prefixed keys to avoid collisions. Set a key to `"none"` to disable a binding.
