# birta.nvim

Neovim plugin for [birta](https://github.com/andresthor/birta) — a fast markdown previewer with GitHub-style rendering.

## Requirements

- Neovim >= 0.9
- [birta](https://github.com/andresthor/birta) CLI in your `PATH`

## Install

### lazy.nvim

```lua
{
  "andresthor/birta.nvim",
  cmd = { "BirtaPreview", "BirtaStop", "BirtaToggle" },
  opts = {},
}
```

### packer.nvim

```lua
use {
  "andresthor/birta.nvim",
  config = function()
    require("birta").setup()
  end,
}
```

## Commands

| Command | Description |
|---------|-------------|
| `:BirtaPreview` | Start preview for the current buffer |
| `:BirtaStop` | Stop preview for the current buffer |
| `:BirtaToggle` | Toggle preview on/off |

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
  font_body = nil,           -- body font family
  font_mono = nil,           -- monospace font family
})
```

All options map directly to `birta` CLI flags.

## Features

- **Per-buffer preview** — each buffer gets its own server instance
- **Scroll sync** — cursor movement in Neovim scrolls the browser preview
- **Auto-cleanup** — preview stops when the buffer is deleted or Neovim exits
