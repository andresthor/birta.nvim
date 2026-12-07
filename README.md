<p align="center">
  <img src="https://raw.githubusercontent.com/andresthor/birta/main/assets/readme/birta-logo.png" width="120" alt="birta logo"/>
</p>

<h3 align="center">
  birta.nvim
</h3>

<p align="center">
  Neovim plugin for <a href="https://github.com/andresthor/birta">birta</a> — a fast markdown previewer with GitHub-style rendering
</p>

## Features

- **Per-buffer preview** — each buffer gets its own server instance
- **Scroll sync** — cursor movement in Neovim scrolls the browser preview
- **Two-way checkboxes and edits** — ticking a task or saving an edit in the browser reloads the buffer in Neovim
- **Edit conflict guard** — a browser save over unsaved buffer changes keeps both sides and warns you, and `:Birta compare` shows the difference
- **Theme support** — custom and bundled; GitHub, Dracula, Nord, Catppuccin, Tokyo Night, and more, with live hot-swap in the browser
- **Reading mode** — distraction-free centered layout for prose
- **Raw source view** — toggle between rendered preview and syntax-highlighted source
- **Live git diff** — see the current file's changes, or every changed note in the repository, against `HEAD` or any revision
- **Annotations to quickfix** — comments and delete requests left in the browser become a quickfix list you can jump through
- **Auto-cleanup** — preview stops when the buffer is deleted or Neovim exits

## Requirements

- Neovim >= 0.10
- [birta](https://github.com/andresthor/birta) CLI in your `PATH`, 0.14+. Some features need a later birta:

| Feature                                   | birta  |
| ----------------------------------------- | ------ |
| `:Birta diff`                             | 0.14+  |
| `:Birta diff!` and its `REV` argument     | 0.16+  |
| `read_only`                               | 0.17+  |
| Buffer reload after a checkbox toggle     | 0.19+  |
| `annotate`, `:Birta annotations`          | 0.20+  |
| Editing in the browser                    | 0.21+  |
| Annotations on by default on this machine | 0.24+  |

## Install

### lazy.nvim

```lua
{
  "andresthor/birta.nvim",
  cmd = { "Birta" },
  opts = {},  -- see Configuration options
}
```

### packer.nvim

```lua
use {
  "andresthor/birta.nvim",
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
| `:Birta annotations` | List the current file's annotations in the quickfix list     |
| `:Birta annotations clear [IDS]` | Remove all of the file's annotations, or only `IDS` (`3,4`) |
| `:Birta compare`     | Diff the buffer against its file on disk                     |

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
  read_only = false,         -- never write the file from the browser (checkbox toggles and edits off)
  annotate = nil,            -- true: take annotations from every client | false: off | nil: birta's default
  diff_layout = nil,         -- :Birta diff layout: "auto" | "unified" | "split" (nil = birta default, auto)
  bind = nil,                -- keybinding overrides (table, see below)
})
```

All options map directly to `birta` CLI flags. `static_mode` and `out` apply only to `:Birta start`, and `diff_layout` only to `:Birta diff`.

By default, the preview stops when you close its last browser tab, and `:Birta start` opens a new one. With `keep_alive = true`, the server keeps running until `:Birta stop` or until you delete the buffer. Reopen the tab yourself at the same URL.

By default, the browser can write to the file: ticking a task-list checkbox writes the change, and birta 0.21+ adds an editor (press `e` in the preview). While a preview runs, the plugin reloads the buffer when its file changes on disk. If `'autoread'` is off, it warns you instead and leaves the buffer as it is. Set `read_only = true` to keep the browser from writing your files (birta 0.17+).

### Editing in Neovim and the browser at once

If the browser saves while the buffer has unsaved changes, the plugin keeps both: the buffer keeps your changes, the file keeps the browser's save, and you get a warning. Then:

- `:Birta compare` opens the file on disk next to the buffer in a diff split. Merge into the buffer, then close the split.
- `:write` asks before it replaces the browser's save, as for any file changed on disk.
- `:edit!` drops your changes and loads the browser's save.

The other way round is birta's to guard: if you `:write` while the browser editor has unsaved changes, birta refuses the browser's save and offers to reload, overwrite or copy the text. See birta's [editing guide](https://github.com/andresthor/birta/blob/main/docs/usage.md#editing-in-the-browser). Browser edits are taken only from the machine birta runs on, unless birta's own config sets `remote_edits = true` ([security notes](https://github.com/andresthor/birta/blob/main/docs/security.md#edits)). The plugin passes no option for this.

If birta refuses or fails to start a preview (a missing file, a secret-shaped path such as `.env`, a binary or oversized file), the plugin shows birta's own error message.

### Annotations

With annotations on, you can select text in the browser preview and leave a comment on it, or ask for it to be deleted (birta 0.20+). birta keeps annotations in its own state folder and never writes them into the file.

| `annotate`      | birta 0.24+                                             | birta 0.20–0.23 |
| --------------- | ------------------------------------------------------- | --------------- |
| `nil` (default) | on for a browser on this machine                        | off             |
| `true`          | on for every client, such as through a proxy or tailnet | on              |
| `false`         | off (`--no-annotate`)                                   | off             |

The plugin checks `birta --help` once to see whether birta knows `--no-annotate`. The `annotate` option applies only to `:Birta start`, not to diffs or `static_mode`.

`:Birta annotations` fills the quickfix list with one entry per annotation, for example `#1 [comment] "brown fox" → say why`, at the line where the text is now. An annotation whose text is no longer in the file is still listed, marked `(orphaned)`, without a line. Once you've dealt with them, `:Birta annotations clear` removes them all, and `:Birta annotations clear 1,3` removes only `#1` and `#3`. Both commands work from the quickfix window too, and `clear` refreshes the list.

Anyone who can reach the preview server can leave annotations. The plugin shows comment text as plain text in the quickfix list and never runs it. See birta's [annotations guide](https://github.com/andresthor/birta/blob/main/docs/annotations.md) for how annotations are found again after edits, and its [security notes](https://github.com/andresthor/birta/blob/main/docs/security.md#annotations).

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
    edit = "Alt+e",           -- open the browser editor (birta 0.21+)
  },
})
```

The default keybindings in birta are single letters (`r`, `d`, `t`) which may conflict with browser extensions like Vimium. Use `Alt+` prefixed keys to avoid collisions. Set a key to `"none"` to disable a binding.
