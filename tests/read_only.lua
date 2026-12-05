-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/read_only.lua
-- Uses a fake birta that fails and echoes its arguments as the error.
local notes = {}
vim.notify = function(msg) table.insert(notes, msg) end

local fake = vim.fn.tempname()
vim.fn.writefile({ "#!/bin/sh", 'echo "Error: args: $*" >&2', "exit 1" }, fake)
vim.fn.setfperm(fake, "rwx------")

vim.cmd("runtime plugin/birta.lua")
local b = require("birta")
b.setup({ cmd = fake, no_open = true, read_only = true })
vim.cmd("edit README.md")

b.start()
vim.wait(3000, function() return #notes > 0 end)
vim.fn.delete(fake)

local msg = notes[1] or ""
local ok = msg:find("--read-only", 1, true) ~= nil
io.write((ok and "ok: " or "FAIL: ") .. "notified " .. vim.inspect(msg) .. "\n")
os.exit(ok and 0 or 1)
