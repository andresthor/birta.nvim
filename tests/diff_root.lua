-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/diff_root.lua
-- Needs git. Uses a fake birta that fails and echoes its arguments as the error,
-- then real birta, when installed, to check it serves the folder diff.
local notes = {}
vim.notify = function(msg) table.insert(notes, msg) end

local failed = false
local function check(name, cond, got)
  io.write((cond and "ok: " or "FAIL: ") .. name .. (cond and "" or (" (got " .. vim.inspect(got) .. ")")) .. "\n")
  failed = failed or not cond
end

local function sh(cmd, cwd) return vim.system(cmd, { cwd = cwd, text = true }):wait() end
local repo = vim.fn.resolve(vim.fn.tempname())
vim.fn.mkdir(repo .. "/notes", "p")
vim.fn.writefile({ "one" }, repo .. "/notes/a.md")
local git = { "git", "-c", "user.email=t@t", "-c", "user.name=t" }
sh({ "git", "init", "-q" }, repo)
sh(vim.list_extend(vim.list_extend({}, git), { "add", "." }), repo)
sh(vim.list_extend(vim.list_extend({}, git), { "commit", "-qm", "one" }), repo)
vim.fn.writefile({ "two" }, repo .. "/notes/a.md")

local fake = vim.fn.tempname()
vim.fn.writefile({ "#!/bin/sh", 'echo "Error: args: $*" >&2', "exit 1" }, fake)
vim.fn.setfperm(fake, "rwx------")

vim.cmd("runtime plugin/birta.lua")
local b = require("birta")
b.setup({ cmd = fake, no_open = true })

local function ends_with(s, suffix) return s:sub(-#suffix) == suffix end

local function run(cmd)
  notes = {}
  vim.cmd(cmd)
  vim.wait(3000, function() return #notes > 0 end)
  return notes[1] or ""
end

vim.cmd("edit " .. repo .. "/notes/a.md")
local msg = run("Birta diff!")
check(":Birta diff! diffs the git root against HEAD", ends_with(msg, "--diff " .. repo), msg)
msg = run("Birta diff! HEAD")
check(":Birta diff! REV passes REV:ROOT ROOT", ends_with(msg, "--diff HEAD:" .. repo .. " " .. repo), msg)
msg = run("Birta diff! nope")
check("an unknown revision is refused", msg:find("unknown git revision 'nope'", 1, true) ~= nil, msg)

vim.cmd("edit " .. repo .. "/notes")
msg = run("Birta diff!")
check("a folder buffer diffs its own repository", ends_with(msg, "--diff " .. repo), msg)

vim.cmd("enew")
msg = run("Birta diff!")
check("the empty start-up buffer is refused", msg:find("open a file or folder", 1, true) ~= nil, msg)

vim.cmd.cd(repo .. "/notes")
vim.cmd("enew | setlocal buftype=nofile | file help-like")
msg = run("Birta diff!")
check("a special buffer uses the working directory", ends_with(msg, "--diff " .. repo), msg)
vim.cmd.cd("-")

local outside = vim.fn.tempname()
vim.fn.mkdir(outside, "p")
vim.fn.writefile({ "x" }, outside .. "/x.md")
vim.cmd("edit " .. outside .. "/x.md")
msg = run("Birta diff!")
check("a file outside git is refused", msg:find("not in a git repository", 1, true) ~= nil, msg)

if vim.fn.executable("birta") == 1 then
  b.setup({ cmd = "birta" })
  vim.cmd("edit " .. repo .. "/notes/a.md")
  notes = {}
  vim.cmd("Birta diff! HEAD")
  vim.wait(1500)
  check("birta serves the folder diff", b.is_running(), notes)
  if b.is_running() then b.stop() end
  vim.wait(300)
else
  io.write("SKIP: birta not in PATH, live folder diff not checked\n")
end

vim.fn.delete(repo, "rf")
vim.fn.delete(outside, "rf")
vim.fn.delete(fake)
os.exit(failed and 1 or 0)
