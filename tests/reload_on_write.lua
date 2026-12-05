-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/reload_on_write.lua
-- A fake birta that just stays up; the test plays its checkbox write.
local fake = vim.fn.tempname()
vim.fn.writefile({ "#!/bin/sh", "exec sleep 30" }, fake)
vim.fn.setfperm(fake, "rwx------")
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local file = dir .. "/notes.md"

local notes = {}
vim.notify = function(msg) table.insert(notes, msg) end

vim.cmd("runtime plugin/birta.lua")
local b = require("birta")
b.setup({ cmd = fake, no_open = true })

local failed = false
local function check(name, cond)
  io.write((cond and "ok: " or "FAIL: ") .. name .. "\n")
  failed = failed or not cond
end

-- birta writes a toggle atomically: a temp file renamed over the original
local function birta_writes(line)
  vim.fn.writefile({ line }, dir .. "/.notes.md.tmp")
  os.rename(dir .. "/.notes.md.tmp", file)
  vim.wait(400)
end

---@param autoread boolean
---@param edit? string unsaved line to leave in the buffer
local function run(autoread, edit)
  vim.fn.writefile({ "- [ ] task" }, file)
  vim.o.autoread = autoread
  vim.cmd("edit! " .. file)
  local buf = vim.api.nvim_get_current_buf()
  if edit then vim.api.nvim_buf_set_lines(buf, 0, -1, false, { edit }) end
  notes = {}
  b.start()
  vim.wait(200)
  birta_writes("- [x] task")
  local first = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1]
  return first, buf
end

local first = run(true)
check("autoread reloads the buffer", first == "- [x] task" and #notes == 0)
b.stop()

first = run(false)
check("noautoread warns and keeps the buffer", first == "- [ ] task" and #notes == 1)
notes = {}
vim.cmd("edit!")
vim.cmd("silent write")
vim.wait(400)
check("noautoread: our own :write is not reported", #notes == 0)
b.stop()

first = run(false)
notes = {}
os.remove(file)
vim.wait(400)
check("noautoread: a removed file warns without an error", #notes == 1)
b.stop()

local _, buf = run(true)
notes = {}
vim.cmd("silent write")
vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "typed right after :write" })
vim.wait(400)
check("an edit right after our own :write is not reported", #notes == 0)
b.stop()

first = run(true, "unsaved")
check("unsaved edits are kept, with a warning", first == "unsaved" and #notes == 1)
b.stop()

vim.fn.delete(dir, "rf")
vim.fn.delete(fake)
os.exit(failed and 1 or 0)
