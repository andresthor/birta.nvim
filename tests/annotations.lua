-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/annotations.lua
-- Needs birta 0.20+ and curl in PATH. Exits non-zero on failure.
if vim.fn.executable("birta") == 0 or vim.fn.executable("curl") == 0 then
  io.write("SKIP: birta or curl not in PATH\n")
  os.exit(2)
end

-- Every birta below inherits this, so the real annotation store is never touched
local root = vim.fn.tempname()
vim.env.XDG_STATE_HOME = root .. "/state"
vim.fn.mkdir(root .. "/notes", "p")
local file = root .. "/notes/t.md"
vim.fn.writefile({ "# T", "", "The quick brown fox.", "", "Gone soon." }, file)

local failures = {}
local function check(ok, what)
  io.write((ok and "ok: " or "FAIL: ") .. what .. "\n")
  if not ok then table.insert(failures, what) end
end
local notes = {}
vim.notify = function(msg) table.insert(notes, msg) end

-- Leave two annotations the way the page does, through a live server
local port
local server = vim.system({ "birta", "--annotate", "--no-open", "--keep-alive", file }, {
  stderr = function(_, data) port = port or (data and tonumber(data:match("127%.0%.0%.1:(%d+)"))) end,
})
local seeded, why = pcall(function()
  assert(vim.wait(5000, function() return port ~= nil end), "birta never reported its port")
  local listing = vim.system({ "birta", "--annotations", file, "--json" }, { text = true }):wait()
  local rev = vim.json.decode(listing.stdout).rev
  local function annotate(body)
    body.rev = rev
    local res = vim.system({
      "curl", "-s", "-f", "-X", "POST", "-H", "Content-Type: application/json",
      "-H", "Origin: http://127.0.0.1:" .. port, "--data", vim.json.encode(body),
      "http://127.0.0.1:" .. port .. "/api/annotations/t.md",
    }):wait()
    assert(res.code == 0, "annotating failed: curl exit " .. res.code)
  end
  annotate({ kind = "comment", comment = "say why\n:!rm -rf ~", lines = { start = 3, ["end"] = 3 }, quote = "brown fox" })
  annotate({ kind = "delete", lines = { start = 5, ["end"] = 5 }, quote = "Gone soon." })
end)
-- A --keep-alive server outlives this script unless killed
server:kill(15)
server:wait()
if not seeded then
  vim.fn.delete(root, "rf")
  io.write("FAIL: setup: " .. tostring(why) .. "\n")
  os.exit(1)
end

-- Removing the quoted text orphans the delete request
vim.fn.writefile({ "# T", "", "The quick brown fox." }, file)
check(vim.fn.isdirectory(root .. "/state/birta/annotations") == 1, "annotations stored under the temporary XDG_STATE_HOME")

vim.cmd("runtime plugin/birta.lua")
vim.cmd("edit " .. file)
vim.cmd("Birta annotations")
local items = vim.fn.getqflist()
check(#items == 2, "one quickfix entry per annotation, got " .. #items)
local comment, orphan = items[1] or {}, items[2] or {}
check(comment.lnum == 3 and vim.api.nvim_buf_get_name(comment.bufnr or 0) == vim.fn.resolve(file),
  "comment points at line 3 of the file")
check(comment.text == '#1 [comment] "brown fox" → say why\\n:!rm -rf ~',
  "comment text kept as data, newline escaped: " .. vim.inspect(comment.text))
check(orphan.lnum == 0 and (orphan.text or ""):find("^#2 %[delete%] %(orphaned%)") ~= nil,
  "orphan kept and flagged: " .. vim.inspect(orphan.text))
check(vim.fn.getqflist({ title = 0 }).title:find("t.md", 1, true) ~= nil, "list titled after the file")

-- From the quickfix window, clear acts on the file the list shows
vim.cmd("Birta annotations clear 2")
check(#vim.fn.getqflist() == 1 and vim.fn.getqflist()[1].text:find("^#1") ~= nil, "clear IDS removes only #2 and refreshes the list")
check(vim.iter(notes):any(function(n) return n:find("#2", 1, true) ~= nil end), "birta's clear report is shown")

vim.cmd("Birta annotations clear 1,,2")
check(notes[#notes]:find("ids must look like", 1, true) ~= nil, "malformed ids are refused before running birta")

vim.cmd("wincmd p")
vim.cmd("Birta annotations clear")
check(#vim.fn.getqflist() == 0, "clear removes the rest")
local left = vim.system({ "birta", "--annotations", file, "--json" }, { text = true }):wait()
check(#vim.json.decode(left.stdout).annotations == 0, "the store is empty")

vim.cmd("Birta annotations")
check(notes[#notes]:find("no annotations on t.md", 1, true) ~= nil, "an empty file says so")

vim.fn.delete(root, "rf")
os.exit(#failures == 0 and 0 or 1)
