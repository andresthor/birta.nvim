-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/annotate_flag.lua
-- Uses fake birtas that fail and echo their arguments as the error.
local notes = {}
vim.notify = function(msg) table.insert(notes, msg) end

local function fake_birta(help)
  local path = vim.fn.tempname()
  vim.fn.writefile({
    "#!/bin/sh",
    'if [ "$1" = --help ]; then ' .. (help and ("echo '" .. help .. "'; exit 0") or "exit 2") .. "; fi",
    'echo "Error: args: $*" >&2',
    "exit 1",
  }, path)
  vim.fn.setfperm(path, "rwx------")
  return path
end
-- birta 0.24+ lists --no-annotate in its help; older ones don't know it
local new = fake_birta("      --no-annotate          Turn annotations off")
local old = fake_birta("      --annotate             Take annotations from every client")

vim.cmd("runtime plugin/birta.lua")
local b = require("birta")
vim.cmd("edit README.md")

---@return string[] the arguments birta was started with
local function args_for(opts, run)
  notes = {}
  b.setup(vim.tbl_extend("force", { cmd = new, no_open = true, static_mode = false }, opts))
  run()
  vim.wait(3000, function() return #notes > 0 end)
  return vim.split((notes[1] or ""):match("args: (.*)") or "", "%s+", { trimempty = true })
end

local start, diff = b.start, function() b.diff() end
local cases = {
  { "true passes --annotate", args_for({ annotate = true }, start), "--annotate" },
  { "false passes --no-annotate to birta 0.24+", args_for({ annotate = false }, start), "--no-annotate" },
  { "false passes nothing to older birta", args_for({ annotate = false, cmd = old }, start), nil },
  { "true still passes --annotate to older birta", args_for({ annotate = true, cmd = old }, start), "--annotate" },
  { "diff leaves it out", args_for({ annotate = true }, diff), nil },
  { "diff leaves --no-annotate out", args_for({ annotate = false }, diff), nil },
  { "static_mode leaves it out", args_for({ annotate = true, static_mode = true }, start), nil },
  { "static_mode leaves --no-annotate out", args_for({ annotate = false, static_mode = true }, start), nil },
}
-- setup() merges into the current config, so unset needs a fresh module
package.loaded.birta = nil
b = require("birta")
table.insert(cases, { "unset keeps birta's default", args_for({}, b.start), nil })
vim.fn.delete(new)
vim.fn.delete(old)

local failed = false
for _, c in ipairs(cases) do
  local args, want = c[2], c[3]
  local got = vim.tbl_filter(function(a) return a == "--annotate" or a == "--no-annotate" end, args)
  local ok = #args > 0 and (want == nil and #got == 0 or (#got == 1 and got[1] == want))
  failed = failed or not ok
  io.write((ok and "ok: " or "FAIL: ") .. c[1] .. " " .. vim.inspect(args) .. "\n")
end
os.exit(failed and 1 or 0)
