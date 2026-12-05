-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/error_message.lua
-- Needs birta in PATH. Exits non-zero on failure.
if vim.fn.executable("birta") == 0 then
  io.write("SKIP: birta not in PATH\n")
  os.exit(2)
end

local notes = {}
vim.notify = function(msg) table.insert(notes, msg) end

vim.cmd("runtime plugin/birta.lua")
local b = require("birta")
b.setup({ no_open = true })

-- birta refuses secret-shaped paths and says so on stderr
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ "KEY=1" }, dir .. "/.env")
vim.cmd("edit " .. dir .. "/.env")

b.start()
vim.wait(3000, function() return #notes > 0 end)
vim.fn.delete(dir, "rf")

local msg = notes[1] or ""
local ok = msg:find("secret", 1, true) ~= nil and not msg:find("exited with code", 1, true)
io.write((ok and "ok: " or "FAIL: ") .. "notified " .. vim.inspect(msg) .. "\n")
os.exit(ok and 0 or 1)
