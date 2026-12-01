-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/restart_same_tick.lua
-- Needs birta in PATH. Exits non-zero on failure.
if vim.fn.executable("birta") == 0 then
  io.write("SKIP: birta not in PATH\n")
  os.exit(2)
end

vim.cmd("runtime plugin/birta.lua")
local b = require("birta")
b.setup({ no_open = true })
vim.cmd("edit README.md")

b.start()
vim.wait(1500)
b.stop()
b.start()
vim.wait(1000)

local ok = b.is_running()
if ok then b.stop() end
vim.wait(500)
io.write((ok and "ok: restart in the same tick keeps the new job" or "FAIL: old on_exit cleared the new job") .. "\n")
os.exit(ok and 0 or 1)
