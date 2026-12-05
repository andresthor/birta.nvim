-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/reload_on_write.lua
-- A fake birta that just stays up; the test plays its checkbox write.
local fake = vim.fn.tempname()
vim.fn.writefile({ "#!/bin/sh", "exec sleep 30" }, fake)
vim.fn.setfperm(fake, "rwx------")

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local file = dir .. "/notes.md"
vim.fn.writefile({ "- [ ] task" }, file)

vim.o.autoread = false
vim.cmd("runtime plugin/birta.lua")
local b = require("birta")
b.setup({ cmd = fake, no_open = true })
vim.cmd("edit " .. file)
local buf = vim.api.nvim_get_current_buf()
b.start()
vim.wait(200)

-- birta writes a toggle atomically: a temp file renamed over the original
vim.fn.writefile({ "- [x] task" }, dir .. "/.notes.md.tmp")
os.rename(dir .. "/.notes.md.tmp", file)

local reloaded = vim.wait(3000, function()
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)[1] == "- [x] task"
end)
local restored = vim.api.nvim_get_option_value("autoread", { scope = "local", buf = buf }) == nil
  and vim.o.autoread == false

b.stop()
vim.fn.delete(dir, "rf")
vim.fn.delete(fake)

local ok = reloaded and restored
io.write((ok and "ok: " or "FAIL: ") .. "reloaded=" .. tostring(reloaded) .. " autoread restored=" .. tostring(restored) .. "\n")
os.exit(ok and 0 or 1)
