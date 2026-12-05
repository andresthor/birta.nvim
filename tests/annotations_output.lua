-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/annotations_output.lua
-- Uses a fake birta that prints canned --annotations output. Exits non-zero on failure.
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local fake = dir .. "/birta"
vim.fn.writefile({
  "#!/bin/sh",
  'cat "$BIRTA_FAKE_DIR/out"',
  'cat "$BIRTA_FAKE_DIR/err" >&2',
  'exit "$(cat "$BIRTA_FAKE_DIR/code")"',
}, fake)
vim.fn.setfperm(fake, "rwx------")
vim.env.BIRTA_FAKE_DIR = dir
local file = dir .. "/t.md"
vim.fn.writefile({ "# T" }, file)

local failures = {}
local function check(ok, what)
  io.write((ok and "ok: " or "FAIL: ") .. what .. "\n")
  if not ok then table.insert(failures, what) end
end
local notes = {}
vim.notify = function(msg) table.insert(notes, msg) end

---@param out string stdout
---@param err? string stderr
---@param code? integer
local function birta_says(out, err, code)
  vim.fn.writefile(vim.split(out, "\n"), dir .. "/out")
  vim.fn.writefile(vim.split(err or "", "\n"), dir .. "/err")
  vim.fn.writefile({ tostring(code or 0) }, dir .. "/code")
end
local function listing(annotations)
  return vim.json.encode({ version = 1, path = file, exists = true, annotations = annotations })
end

vim.cmd("runtime plugin/birta.lua")
local b = require("birta")
b.setup({ cmd = fake })
vim.cmd("edit " .. file)

birta_says("", "error: unexpected argument '--annotations' found\n\nUsage: birta [OPTIONS]", 2)
b.annotations()
check(notes[#notes] == "birta: unexpected argument '--annotations' found (needs birta 0.20+)",
  "an older birta's refusal names the version: " .. vim.inspect(notes[#notes]))

birta_says(vim.json.encode({ version = 2, annotations = {} }))
b.annotations()
check(notes[#notes]:find("version 2 is newer", 1, true) ~= nil, "a newer output version says to update the plugin")

birta_says(vim.json.encode({ version = 1, path = file }))
b.annotations()
check(notes[#notes]:find("unexpected --annotations output", 1, true) ~= nil, "a missing annotations field is refused")

birta_says("not json")
b.annotations()
check(notes[#notes]:find("unexpected --annotations output", 1, true) ~= nil, "output that isn't JSON is refused")

-- No location means no line to point at, whatever the status says
birta_says(listing({ { id = 7, kind = "comment", comment = "hm", status = "moved", quote = "x" } }))
b.annotations()
local items = vim.fn.getqflist()
check(#items == 1 and items[1].lnum == 0 and items[1].text:find("(orphaned)", 1, true) ~= nil,
  "lines: null is listed as orphaned: " .. vim.inspect(items[1] and items[1].text))

-- Cleared elsewhere since the list was made: the list on screen empties too
vim.cmd("wincmd p")
birta_says(listing({}))
b.annotations()
check(#vim.fn.getqflist() == 0, "an empty result clears the stale list")
check(notes[#notes]:find("no annotations on t.md", 1, true) ~= nil, "and says there are none")

vim.fn.delete(dir, "rf")
os.exit(#failures == 0 and 0 or 1)
