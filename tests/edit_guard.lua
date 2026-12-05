-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/edit_guard.lua
-- A fake birta that just stays up; the test plays a save from its browser editor.
local fake = vim.fn.tempname()
vim.fn.writefile({ "#!/bin/sh", "exec sleep 30" }, fake)
vim.fn.setfperm(fake, "rwx------")
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local file = dir .. "/notes.md"

local notes = {}
vim.notify = function(msg, level) table.insert(notes, { msg = msg, level = level }) end

vim.cmd("runtime plugin/birta.lua")
local b = require("birta")
b.setup({ cmd = fake, no_open = true })

local failed = false
local function check(name, cond)
  io.write((cond and "ok: " or "FAIL: ") .. name .. "\n")
  failed = failed or not cond
end

-- birta saves an edit as it writes a toggle: a temp file renamed over the original
local function browser_saves(lines)
  vim.fn.writefile(lines, dir .. "/.notes.md.tmp")
  os.rename(dir .. "/.notes.md.tmp", file)
  vim.wait(400)
end

vim.o.autoread = true
vim.fn.writefile({ "# Notes", "first" }, file)
vim.cmd("edit! " .. file)
local buf = vim.api.nvim_get_current_buf()
vim.api.nvim_buf_set_lines(buf, 1, 2, false, { "typed in nvim" })
b.start()
vim.wait(200)
browser_saves({ "# Notes", "saved in the browser" })

local msg = notes[1] and notes[1].msg or ""
check("one warning", #notes == 1 and notes[1].level == vim.log.levels.WARN)
check("the warning says the unsaved changes are kept and names :Birta compare",
  msg:find("unsaved changes kept", 1, true) and msg:find(":Birta compare", 1, true))
check("the warning fits one 80-column line", vim.fn.strdisplaywidth(msg) <= 80)
check("the buffer keeps its unsaved line", vim.api.nvim_buf_get_lines(buf, 1, 2, false)[1] == "typed in nvim")
check("the browser's save stays on disk", vim.fn.readfile(file)[2] == "saved in the browser")
check("the buffer is still modified", vim.bo[buf].modified)

vim.cmd("Birta compare")
local wins = vim.api.nvim_tabpage_list_wins(0)
local disk
for _, w in ipairs(wins) do
  local wb = vim.api.nvim_win_get_buf(w)
  if wb ~= buf then disk = wb end
end
check("compare opens a second window", #wins == 2 and disk ~= nil)
check("compare stays in the buffer's window", vim.api.nvim_get_current_buf() == buf)
check("the other side holds the file on disk",
  disk and vim.api.nvim_buf_get_lines(disk, 1, 2, false)[1] == "saved in the browser")
check("the disk side is a read-only scratch copy",
  disk and vim.bo[disk].buftype == "nofile" and not vim.bo[disk].modifiable)
check("both windows are in diff mode", vim.wo[wins[1]].diff and vim.wo[wins[2]].diff)
-- The old compare window now shows another file: a new compare must leave it open
local other = vim.api.nvim_tabpage_list_wins(0)[1] == vim.api.nvim_get_current_win()
  and vim.api.nvim_tabpage_list_wins(0)[2] or vim.api.nvim_tabpage_list_wins(0)[1]
vim.api.nvim_win_call(other, function() vim.cmd("enew") end)
vim.cmd("Birta compare")
check("compare leaves a reused window open", vim.api.nvim_win_is_valid(other) and #vim.api.nvim_tabpage_list_wins(0) == 3)
vim.api.nvim_win_close(other, true)
vim.cmd("Birta compare")
check("a second compare replaces the first", #vim.api.nvim_tabpage_list_wins(0) == 2)
for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
  if vim.api.nvim_win_get_buf(w) ~= buf then disk = vim.api.nvim_win_get_buf(w) end
end
vim.api.nvim_buf_delete(disk, { force = true })
check("closing the disk side ends diff mode", not vim.wo[vim.api.nvim_get_current_win()].diff)

-- A long file name is shortened so the warning still fits one line
vim.o.columns = 100
local long = dir .. "/" .. string.rep("long-name-", 12) .. ".md"
vim.fn.writefile({ "x" }, long)
vim.cmd("edit! " .. long)
local lbuf = vim.api.nvim_get_current_buf()
vim.api.nvim_buf_set_lines(lbuf, 0, -1, false, { "typed" })
b.start()
vim.wait(200)
notes = {}
vim.fn.writefile({ "saved" }, long .. ".tmp")
os.rename(long .. ".tmp", long)
vim.wait(400)
local lmsg = notes[1] and notes[1].msg or ""
check("a long name is shortened to fit one line",
  lmsg:find("…", 1, true) and lmsg:find(":Birta compare", 1, true) and vim.fn.strdisplaywidth(lmsg) <= vim.v.echospace)
b.stop()
vim.cmd("buffer " .. buf)

-- Taking the file: the warning's other way out
notes = {}
vim.cmd("edit!")
vim.wait(400)
check(":edit! loads the browser's save without a new warning",
  vim.api.nvim_buf_get_lines(buf, 1, 2, false)[1] == "saved in the browser" and #notes == 0)
b.stop()

notes = {}
vim.cmd("enew")
vim.cmd("Birta compare")
check("compare refuses a buffer with no file", notes[1] and notes[1].msg:find("no file", 1, true) ~= nil)

notes = {}
vim.cmd("edit " .. dir .. "/unsaved.md")
vim.cmd("Birta compare")
check("compare refuses a file not on disk", notes[1] and notes[1].msg:find("not on disk", 1, true) ~= nil)

vim.fn.delete(dir, "rf")
vim.fn.delete(fake)
os.exit(failed and 1 or 0)
