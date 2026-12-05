-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/annotate_flag.lua
-- Uses a fake birta that fails and echoes its arguments as the error.
local notes = {}
vim.notify = function(msg) table.insert(notes, msg) end

local fake = vim.fn.tempname()
vim.fn.writefile({ "#!/bin/sh", 'echo "Error: args: $*" >&2', "exit 1" }, fake)
vim.fn.setfperm(fake, "rwx------")

vim.cmd("runtime plugin/birta.lua")
local b = require("birta")
vim.cmd("edit README.md")

local function args_for(opts, run)
  notes = {}
  b.setup(vim.tbl_extend("force", { cmd = fake, no_open = true, annotate = true, static_mode = false }, opts))
  run()
  vim.wait(3000, function() return #notes > 0 end)
  return notes[1] or ""
end

local cases = {
  { "start passes --annotate", args_for({}, b.start), true },
  { "diff leaves it out", args_for({}, function() b.diff() end), false },
  { "static_mode leaves it out", args_for({ static_mode = true }, b.start), false },
  { "off by default", args_for({ annotate = false }, b.start), false },
}
vim.fn.delete(fake)

local failed = false
for _, c in ipairs(cases) do
  local ok = (c[2]:find("--annotate", 1, true) ~= nil) == c[3]
  failed = failed or not ok
  io.write((ok and "ok: " or "FAIL: ") .. c[1] .. " " .. vim.inspect(c[2]) .. "\n")
end
os.exit(failed and 1 or 0)
