-- nvim --headless -u NONE --cmd 'set rtp+=.' -l tests/annotate_live.lua
-- Needs birta 0.24+ and curl in PATH. Exits non-zero on failure.
if vim.fn.executable("birta") == 0 or vim.fn.executable("curl") == 0 then
  io.write("SKIP: birta or curl not in PATH\n")
  os.exit(2)
end
if not vim.system({ "birta", "--help" }, { text = true }):wait().stdout:find("--no-annotate", 1, true) then
  io.write("SKIP: birta predates --no-annotate\n")
  os.exit(2)
end

-- Every birta below inherits this, so the real annotation store is never touched
local root = vim.fn.tempname()
vim.env.XDG_STATE_HOME = root .. "/state"
vim.fn.mkdir(root .. "/notes", "p")
local file = root .. "/notes/t.md"
vim.fn.writefile({ "# T", "", "The quick brown fox." }, file)

local function free_port()
  local tcp = vim.uv.new_tcp()
  tcp:bind("127.0.0.1", 0)
  local port = tcp:getsockname().port
  tcp:close()
  return port
end

local function curl(port, args)
  local base = { "curl", "-s", "-f", "-o", "/dev/null", "-H", "Origin: http://127.0.0.1:" .. port }
  return vim.system(vim.list_extend(base, args)):wait().code == 0
end

vim.cmd("runtime plugin/birta.lua")
vim.cmd("edit " .. file)

--- Start a preview through the plugin and report whether it takes an annotation from this machine.
local function accepts_annotation(opts)
  package.loaded.birta = nil
  local b = require("birta")
  local port = free_port()
  b.setup(vim.tbl_extend("force", { no_open = true, keep_alive = true, port = port }, opts))
  b.start()
  local url = "http://127.0.0.1:" .. port
  local up = vim.wait(5000, function() return curl(port, { url .. "/" }) end, 100)
  local rev = vim.json.decode(vim.system({ "birta", "--annotations", file, "--json" }, { text = true }):wait().stdout).rev
  local body = { kind = "comment", comment = "hi", lines = { start = 3, ["end"] = 3 }, quote = "brown fox", rev = rev }
  local ok = up and curl(port, {
    "-X", "POST", "-H", "Content-Type: application/json", "--data", vim.json.encode(body),
    url .. "/api/annotations/t.md",
  })
  b.stop()
  vim.system({ "birta", "--annotations", file, "--clear" }):wait()
  return up, ok
end

local failures = 0
local function check(name, opts, want)
  local up, got = accepts_annotation(opts)
  local ok = up and got == want
  if not ok then failures = failures + 1 end
  io.write((ok and "ok: " or "FAIL: ") .. name .. (up and "" or " (server never came up)") .. "\n")
end

check("annotate = false turns annotations off", { annotate = false }, false)
check("unset keeps birta's default, on for this machine", {}, true)
check("annotate = true takes annotations", { annotate = true }, true)

vim.fn.delete(root, "rf")
os.exit(failures == 0 and 0 or 1)
