local M = {}

local config = {
  cmd = "birta",
  theme = nil,
  syntax_theme = nil,
  css = nil,
  port = nil,
  no_open = false,
  no_theme_swap = false,
  no_toggle = false,
  no_header = false,
  light = false,
  dark = false,
  reading_mode = false,
  raw_mode = false,
  font_body = nil,
  font_mono = nil,
  static_mode = false,
  out = nil,
  no_front_matter = false,
  no_embeds = false,
  tags = false,
  keep_alive = false,
  read_only = false,
  annotate = nil,
  diff_layout = nil,
  bind = nil,
}

-- Per-buffer state: buf -> { job_id, port, scroll_timer, scroll_augroup, watcher, watch_timer, watch_augroup }
local buffers = {}

-- `birta --help` per command, read once: flags birta added later are passed only when it lists them
local help_text = {}

---@param flag string
---@return boolean
local function supports(flag)
  local cmd = config.cmd
  if help_text[cmd] == nil then
    local ok, res = pcall(function() return vim.system({ cmd, "--help" }, { text = true }):wait(5000) end)
    -- leave a failed probe uncached so the next start asks again
    if not (ok and res.code == 0) then return false end
    help_text[cmd] = res.stdout or ""
  end
  return help_text[cmd]:find(vim.pesc(flag) .. "%f[^%w-]") ~= nil
end

---@param targets string[] file to preview, or the `--diff` operands
---@param diff? boolean
local function build_cmd(targets, diff)
  local cmd = { config.cmd }
  if config.theme then table.insert(cmd, "--theme"); table.insert(cmd, config.theme) end
  if config.syntax_theme then table.insert(cmd, "--syntax-theme"); table.insert(cmd, config.syntax_theme) end
  if config.css then table.insert(cmd, "--css"); table.insert(cmd, config.css) end
  if config.port then table.insert(cmd, "--port"); table.insert(cmd, tostring(config.port)) end
  if config.no_open then table.insert(cmd, "--no-open") end
  if config.no_theme_swap then table.insert(cmd, "--no-theme-swap") end
  if config.no_toggle then table.insert(cmd, "--no-toggle") end
  if config.no_header then table.insert(cmd, "--no-header") end
  if config.light then table.insert(cmd, "--light") end
  if config.dark then table.insert(cmd, "--dark") end
  if config.reading_mode then table.insert(cmd, "--reading-mode") end
  if config.raw_mode then table.insert(cmd, "--raw") end
  if config.no_front_matter then table.insert(cmd, "--no-front-matter") end
  if config.no_embeds then table.insert(cmd, "--no-embeds") end
  if config.tags then table.insert(cmd, "--tags") end
  if config.keep_alive then table.insert(cmd, "--keep-alive") end
  if config.read_only then table.insert(cmd, "--read-only") end
  -- birta rejects --static with --diff, and --diff-layout without it
  if diff then
    if config.diff_layout then table.insert(cmd, "--diff-layout"); table.insert(cmd, config.diff_layout) end
  else
    -- birta ignores --annotate for --static, so leave it to the live preview; nil keeps birta's default
    if not config.static_mode then
      if config.annotate == true then
        table.insert(cmd, "--annotate")
      elseif config.annotate == false and supports("--no-annotate") then
        table.insert(cmd, "--no-annotate")
      end
    end
    if config.static_mode then table.insert(cmd, "--static") end
    if config.out then table.insert(cmd, "--out"); table.insert(cmd, config.out) end
  end
  if config.font_body then table.insert(cmd, "--font-body"); table.insert(cmd, config.font_body) end
  if config.font_mono then table.insert(cmd, "--font-mono"); table.insert(cmd, config.font_mono) end
  if config.bind then
    for action, key in pairs(config.bind) do
      table.insert(cmd, "--bind")
      table.insert(cmd, action .. "=" .. key)
    end
  end
  if diff then table.insert(cmd, "--diff") end
  vim.list_extend(cmd, targets)
  return cmd
end

local function setup_scroll(buf, port)
  local timer = vim.uv.new_timer()
  local last_line = 0
  local augroup = vim.api.nvim_create_augroup("BirtaScroll" .. buf, { clear = true })

  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorHold" }, {
    group = augroup,
    buffer = buf,
    callback = function()
      local line = vim.api.nvim_win_get_cursor(0)[1]
      if line == last_line then return end
      last_line = line
      timer:stop()
      timer:start(50, 0, vim.schedule_wrap(function()
        vim.system({
          "curl", "-s", "-o", "/dev/null", "-X", "POST",
          string.format("http://127.0.0.1:%d/scroll/%d", port, line),
        })
      end))
    end,
  })

  local state = buffers[buf]
  if state then
    state.scroll_timer = timer
    state.scroll_augroup = augroup
  end
end

local function teardown_scroll(buf)
  local state = buffers[buf]
  if not state then return end
  if state.scroll_timer then
    state.scroll_timer:stop()
    state.scroll_timer:close()
    state.scroll_timer = nil
  end
  if state.scroll_augroup then
    vim.api.nvim_del_augroup_by_id(state.scroll_augroup)
    state.scroll_augroup = nil
  end
end

local function teardown_watch(buf)
  local state = buffers[buf]
  if not state then return end
  if state.watch_timer then
    state.watch_timer:stop()
    state.watch_timer:close()
    state.watch_timer = nil
  end
  if state.watcher then
    state.watcher:stop()
    state.watcher:close()
    state.watcher = nil
  end
  if state.watch_augroup then
    vim.api.nvim_del_augroup_by_id(state.watch_augroup)
    state.watch_augroup = nil
  end
end

--- Reload the buffer when its file changes on disk, e.g. a checkbox ticked in the browser.
--- Watches the folder, not the file: birta replaces the file by rename, which ends a file watch.
---@param buf number
---@param path string
local function setup_watch(buf, path)
  local state = buffers[buf]
  if not state then return end
  local watcher, timer = vim.uv.new_fs_event(), vim.uv.new_timer()
  if not (watcher and timer) then return end
  state.watcher, state.watch_timer = watcher, timer
  local dir, name = vim.fn.fnamemodify(path, ":h"), vim.fn.fnamemodify(path, ":t")

  -- Tells the file's own writes (:write, a reload) apart from changes made elsewhere
  local function stat_key()
    local st = vim.uv.fs_stat(path)
    return st and table.concat({ st.ino, st.size, st.mtime.sec, st.mtime.nsec }, ":") or "gone"
  end
  local seen = stat_key()
  state.watch_augroup = vim.api.nvim_create_augroup("BirtaWatch" .. buf, { clear = true })
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = state.watch_augroup,
    buffer = buf,
    callback = function() seen = stat_key() end,
  })

  local function reload()
    if buffers[buf] ~= state or not vim.api.nvim_buf_is_valid(buf) then return end
    local key = stat_key()
    if key == seen then return end
    seen = key
    local autoread = vim.api.nvim_get_option_value("autoread", { buf = buf })
    if autoread == nil then autoread = vim.o.autoread end
    -- Not checktime: it would prompt, and keys typed meanwhile would answer the prompt
    if key == "gone" then
      vim.notify("birta: " .. name .. " was removed or renamed on disk", vim.log.levels.WARN)
      return
    end
    if vim.bo[buf].modified then
      -- Likely a browser save; :write still asks first. One line: a wrapped one prompts mid-typing
      local tail = " changed on disk; unsaved changes kept (:Birta compare)"
      local room = math.max(vim.v.echospace - #"birta: " - #tail, 8)
      local shown = name
      if vim.fn.strdisplaywidth(name) > room then
        shown = "…" .. vim.fn.strcharpart(name, vim.fn.strchars(name) - room + 1)
      end
      vim.notify("birta: " .. shown .. tail, vim.log.levels.WARN)
      return
    end
    if not autoread then
      vim.notify("birta: " .. name .. " changed on disk (:edit loads it)", vim.log.levels.WARN)
      return
    end
    vim.cmd.checktime(buf)
  end

  local ok = watcher:start(dir, {}, function(err, fname)
    if err or (fname and fname ~= name) then return end
    -- One write is several events (temp file, rename); act once they settle
    timer:stop()
    timer:start(100, 0, vim.schedule_wrap(reload))
  end)
  if not ok then teardown_watch(buf) end
end

--- Stop all running previews on Neovim exit.
vim.api.nvim_create_autocmd("VimLeavePre", {
  callback = function()
    for buf, state in pairs(buffers) do
      teardown_scroll(buf)
      teardown_watch(buf)
      if state.job_id then
        vim.fn.jobstop(state.job_id)
      end
    end
    buffers = {}
  end,
})

--- Return the current buffer and its file, or nil if a preview can't start.
---@return number?, string?
local function current_target()
  local buf = vim.api.nvim_get_current_buf()

  if buffers[buf] then
    vim.notify("birta: already running for this buffer", vim.log.levels.WARN)
    return
  end

  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" then
    vim.notify("birta: buffer has no file", vim.log.levels.ERROR)
    return
  end
  return buf, file
end

---@param buf number
---@param cmd string[]
---@param opts? { scroll?: boolean } scroll defaults to true
local function launch(buf, cmd, opts)
  local scroll = not (opts and opts.scroll == false)
  local state = {
    job_id = nil, port = nil, scroll_timer = nil, scroll_augroup = nil,
    watcher = nil, watch_timer = nil, watch_augroup = nil,
  }
  buffers[buf] = state
  -- birta (and clap) print why a run failed as "Error: ..." / "error: ..." on stderr
  local err_lines, partial = {}, ""
  local function collect(line)
    if #err_lines == 0 and not line:match("^[Ee]rror:") then return end
    -- clap's tip/usage footer is CLI advice, not the reason
    if line:match("^%s*tip:") or line:match("^Usage:") or line:match("^For more information") then return end
    if line ~= "" and #err_lines < 10 then table.insert(err_lines, line) end
  end

  local job_id = vim.fn.jobstart(cmd, {
    on_stderr = function(_, data)
      -- data[1] continues the previous chunk's last line; the last item may be partial
      data[1] = partial .. data[1]
      partial = table.remove(data)
      for _, line in ipairs(data) do
        collect(line)
        local p = line:match("127%.0%.0%.1:(%d+)")
        if p and not state.port and scroll then
          state.port = tonumber(p)
          vim.schedule(function()
            if buffers[buf] == state then
              setup_scroll(buf, state.port)
            end
          end)
        end
      end
    end,
    on_exit = function(_, code)
      collect(partial)
      vim.schedule(function()
        -- A stopped job can exit after a newer one took over this buffer
        if buffers[buf] == state then
          teardown_scroll(buf)
          teardown_watch(buf)
          buffers[buf] = nil
        end
        if code ~= 0 and code ~= 143 then
          local msg = "exited with code " .. code
          if #err_lines > 0 then
            msg = (table.concat(err_lines, "\n"):gsub("^[Ee]rror:%s*", ""))
          end
          vim.notify("birta: " .. msg, vim.log.levels.WARN)
        end
      end)
    end,
  })

  if job_id <= 0 then
    buffers[buf] = nil
    vim.notify("birta: failed to start (is " .. config.cmd .. " in PATH?)", vim.log.levels.ERROR)
    return
  end

  state.job_id = job_id

  vim.api.nvim_create_autocmd("BufDelete", {
    buffer = buf,
    once = true,
    callback = function()
      M.stop(buf)
    end,
  })
end

--- Start preview for the current buffer.
function M.start()
  local buf, file = current_target()
  if not buf then return end
  launch(buf, build_cmd({ file }))
  -- A static export exits at once, and a read-only preview never writes the file
  if buffers[buf] and not config.static_mode and not config.read_only then
    setup_watch(buf, vim.fn.resolve(vim.fn.fnamemodify(file, ":p")))
  end
end

---@param args string[]
---@param cwd string
---@return boolean
local function git_ok(args, cwd)
  local ok, res = pcall(function()
    return vim.system(vim.list_extend({ "git", "-C", cwd }, args), { text = true }):wait()
  end)
  return ok and res.code == 0
end

--- Start a live diff of the current buffer's file against a git revision.
--- Diffs the file on disk, so unsaved changes show after `:write`.
---@param rev? string revision to compare against (default HEAD)
function M.diff(rev)
  local buf, file = current_target()
  if not buf then return end

  -- git rejects paths that reach the repo through a symlink
  local path = vim.fn.resolve(vim.fn.fnamemodify(file, ":p"))
  local dir = vim.fn.fnamemodify(path, ":h")
  local name = vim.fn.fnamemodify(path, ":t")

  if vim.fn.filereadable(path) == 0 then
    vim.notify("birta: " .. name .. " is not saved to disk yet", vim.log.levels.ERROR)
    return
  end
  if not git_ok({ "rev-parse", "--is-inside-work-tree" }, dir) then
    vim.notify("birta: " .. name .. " is not in a git repository", vim.log.levels.ERROR)
    return
  end
  local target = rev or "HEAD"
  if not git_ok({ "rev-parse", "--verify", "--quiet", target .. "^{commit}" }, dir) then
    vim.notify("birta: unknown git revision '" .. target .. "'", vim.log.levels.ERROR)
    return
  end
  if not git_ok({ "cat-file", "-e", target .. ":./" .. name }, dir) then
    local why = rev and ("does not exist at " .. rev) or "is not committed yet (untracked or newly added)"
    vim.notify("birta: " .. name .. " " .. why, vim.log.levels.ERROR)
    return
  end

  local targets = rev and { rev .. ":" .. path, path } or { path }
  launch(buf, build_cmd(targets, true))
end

--- Start a live diff of the whole git repository of the current buffer's file or folder (or of
--- the working directory, from a help or terminal buffer) against a git revision.
---@param rev? string revision to compare against (default HEAD)
function M.diff_root(rev)
  local buf = vim.api.nvim_get_current_buf()
  if buffers[buf] then
    vim.notify("birta: already running for this buffer", vim.log.levels.WARN)
    return
  end

  local name = vim.api.nvim_buf_get_name(buf)
  -- :edit reuses the empty start-up buffer, and deleting it would end the diff
  if name == "" and vim.bo[buf].buftype == "" then
    vim.notify("birta: open a file or folder in the repository first", vim.log.levels.ERROR)
    return
  end
  local dir = vim.fn.getcwd()
  -- Help, terminal and plugin buffers carry no file of the user's: use the working directory
  if vim.bo[buf].buftype == "" then
    local path = vim.fn.resolve(vim.fn.fnamemodify(name, ":p"))
    if vim.fn.isdirectory(path) == 1 then
      dir = path
    elseif vim.fn.isdirectory(vim.fn.fnamemodify(path, ":h")) == 1 then
      dir = vim.fn.fnamemodify(path, ":h")
    end
  end

  local ok, res = pcall(function()
    return vim.system({ "git", "-C", dir, "rev-parse", "--show-toplevel" }, { text = true }):wait()
  end)
  if not ok or res.code ~= 0 then
    vim.notify("birta: " .. dir .. " is not in a git repository", vim.log.levels.ERROR)
    return
  end
  local root = vim.trim(res.stdout)

  local target = rev or "HEAD"
  if not git_ok({ "rev-parse", "--verify", "--quiet", target .. "^{commit}" }, root) then
    vim.notify("birta: unknown git revision '" .. target .. "'", vim.log.levels.ERROR)
    return
  end

  local targets = rev and { rev .. ":" .. root, root } or { root }
  -- A cursor line means nothing on a page of many files
  launch(buf, build_cmd(targets, true), { scroll = false })
end

-- Context key that marks a quickfix list as the annotations of one file
local QF_KEY = "birta_annotations"

--- Escape control characters, so a comment can't break or forge a quickfix line.
---@param text string
---@return string
local function escape(text)
  local named = { ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
  return (text:gsub("%c", function(c) return named[c] or string.format("\\x%02x", c:byte()) end))
end

---@param text string
---@param max integer characters
---@return string
local function clip(text, max)
  if vim.fn.strchars(text) <= max then return text end
  return vim.fn.strcharpart(text, 0, max - 1) .. "…"
end

--- The file whose annotations to read: the current buffer's, or the one the quickfix list shows.
---@return string?
local function annotations_target()
  local buf = vim.api.nvim_get_current_buf()
  if vim.bo[buf].buftype == "quickfix" then
    local ctx = vim.fn.getqflist({ context = 0 }).context
    if type(ctx) == "table" and type(ctx[QF_KEY]) == "string" then return ctx[QF_KEY] end
  end
  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" or vim.bo[buf].buftype ~= "" then
    vim.notify("birta: buffer has no file", vim.log.levels.ERROR)
    return
  end
  return vim.fn.resolve(vim.fn.fnamemodify(file, ":p"))
end

--- Run `birta --annotations ARGS --json` and decode what it prints.
---@param args string[]
---@return table?, string? decoded JSON, and birta's stderr
local function run_annotations(args)
  local cmd = vim.list_extend({ config.cmd, "--annotations" }, args)
  table.insert(cmd, "--json")
  local ok, res = pcall(function() return vim.system(cmd, { text = true }):wait(10000) end)
  if not ok then
    vim.notify("birta: failed to run (is " .. config.cmd .. " in PATH?)", vim.log.levels.ERROR)
    return
  end
  if res.code ~= 0 then
    local why = vim.trim(res.stderr or ""):match("[^\n]*"):gsub("^[Ee]rror:%s*", "")
    if why == "" then why = "exited with code " .. res.code end
    -- An older birta rejects the flag itself
    if why:find("unexpected argument '--annotations'", 1, true) then why = why .. " (needs birta 0.20+)" end
    vim.notify("birta: " .. why, vim.log.levels.ERROR)
    return
  end
  local decoded, data = pcall(vim.json.decode, res.stdout or "", { luanil = { object = true, array = true } })
  if decoded and type(data) == "table" and type(data.version) == "number" and data.version > 1 then
    vim.notify("birta: annotation output version " .. data.version .. " is newer than this plugin reads; update birta.nvim",
      vim.log.levels.ERROR)
    return
  end
  if not decoded or type(data) ~= "table" or data.version ~= 1 or type(data.annotations) ~= "table" then
    vim.notify("birta: unexpected --annotations output (needs birta 0.20+)", vim.log.levels.ERROR)
    return
  end
  return data, res.stderr
end

--- One quickfix entry per annotation. Comment and quote are reader-supplied text: shown, never run.
---@param annotations table[]
---@param file string
---@return table[]
local function qf_items(annotations, file)
  local items = {}
  for _, a in ipairs(annotations) do
    local lines = type(a.lines) == "table" and a.lines or nil
    local parts = { "#" .. tostring(a.id), "[" .. tostring(a.kind) .. "]" }
    if a.status == "orphaned" or not lines then table.insert(parts, "(orphaned)") end
    if type(a.quote) == "string" and a.quote ~= "" then
      table.insert(parts, '"' .. escape(clip(a.quote, 60)) .. '"')
    end
    if type(a.comment) == "string" and a.comment ~= "" then
      table.insert(parts, "→ " .. escape(a.comment))
    end
    table.insert(items, {
      filename = file,
      -- An orphan has no place in the file now; line 0 says so instead of pointing somewhere wrong
      lnum = lines and tonumber(lines.start) or 0,
      end_lnum = lines and tonumber(lines["end"]) or nil,
      text = table.concat(parts, " "),
    })
  end
  return items
end

--- Replace the items of the quickfix list on screen if it lists `file`'s annotations.
---@param file string
---@param items table[]
local function refresh_qf(file, items)
  local current = vim.fn.getqflist({ id = 0, context = 0 })
  if type(current.context) == "table" and current.context[QF_KEY] == file then
    vim.fn.setqflist({}, "r", { id = current.id, items = items })
  end
end

---@param file string
---@return string
local function qf_title(file)
  return "birta annotations: " .. vim.fn.fnamemodify(file, ":~:.")
end

--- Fill the quickfix list with the annotations readers left on the current file in the browser.
function M.annotations()
  local file = annotations_target()
  if not file then return end
  local data = run_annotations({ file })
  if not data then return end
  local name = vim.fn.fnamemodify(file, ":t")
  if #data.annotations == 0 then
    -- They may have been cleared in the browser or by another tool since the list was made
    refresh_qf(file, {})
    vim.notify("birta: no annotations on " .. name, vim.log.levels.INFO)
    return
  end
  vim.fn.setqflist({}, " ", {
    title = qf_title(file),
    items = qf_items(data.annotations, file),
    context = { [QF_KEY] = file },
  })
  vim.cmd("botright copen")
end

--- Remove the current file's annotations: all of them, or the ids in `ids` ("3,4").
---@param ids? string
function M.clear_annotations(ids)
  if ids and not (ids:match("^[%d,]+$") and ids:match("^%d") and ids:match("%d$") and not ids:find(",,", 1, true)) then
    vim.notify("birta: annotation ids must look like 3 or 3,4", vim.log.levels.ERROR)
    return
  end
  local file = annotations_target()
  if not file then return end
  local data, stderr = run_annotations({ file, ids and ("--clear=" .. ids) or "--clear" })
  if not data then return end
  -- birta reports on stderr what it cleared and which ids it didn't find
  local report = vim.trim(stderr or "")
  if report ~= "" then vim.notify(report, vim.log.levels.INFO) end

  refresh_qf(file, qf_items(data.annotations, file))
end

--- Show the current buffer against its file on disk, in a diff split. The disk side is a scratch
--- copy: edit the buffer, then :write, or :edit! to take the file as it is.
-- buf -> window showing its disk copy
local compare_wins = {}

function M.compare()
  local buf = vim.api.nvim_get_current_buf()
  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" or vim.bo[buf].buftype ~= "" then
    vim.notify("birta: buffer has no file", vim.log.levels.ERROR)
    return
  end
  local path = vim.fn.fnamemodify(file, ":p")
  if vim.fn.filereadable(path) == 0 then
    vim.notify("birta: " .. vim.fn.fnamemodify(path, ":t") .. " is not on disk", vim.log.levels.ERROR)
    return
  end
  local ok, lines = pcall(vim.fn.readfile, path)
  if not ok then
    vim.notify("birta: can't read " .. path, vim.log.levels.ERROR)
    return
  end

  -- A second compare replaces the first, so one closed split can't end the other's diff
  local prev = compare_wins[buf]
  -- The window may show another file by now; close it only while it holds the disk copy
  if prev and vim.api.nvim_win_is_valid(prev)
    and vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(prev)):find("^birta://disk/") then
    vim.api.nvim_win_close(prev, true)
  end
  local win = vim.api.nvim_get_current_win()
  vim.cmd("vertical leftabove new")
  compare_wins[buf] = vim.api.nvim_get_current_win()
  local disk = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(disk, 0, -1, false, lines)
  vim.bo[disk].buftype = "nofile"
  vim.bo[disk].bufhidden = "wipe"
  vim.bo[disk].swapfile = false
  vim.bo[disk].modifiable = false
  vim.bo[disk].filetype = vim.bo[buf].filetype
  pcall(vim.api.nvim_buf_set_name, disk, "birta://disk/" .. path)
  vim.cmd("diffthis")
  vim.api.nvim_win_call(win, function() vim.cmd("diffthis") end)
  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = disk,
    once = true,
    callback = function()
      if vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_call(win, function() vim.cmd("diffoff") end)
      end
    end,
  })
  vim.api.nvim_set_current_win(win)
end

--- Stop preview for a buffer (defaults to current).
---@param buf? number
function M.stop(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local state = buffers[buf]
  if not state then
    vim.notify("birta: not running for this buffer", vim.log.levels.WARN)
    return
  end
  teardown_scroll(buf)
  teardown_watch(buf)
  if state.job_id then
    vim.fn.jobstop(state.job_id)
  end
  buffers[buf] = nil
end

--- Toggle preview for the current buffer.
function M.toggle()
  local buf = vim.api.nvim_get_current_buf()
  if buffers[buf] then
    M.stop(buf)
  else
    M.start()
  end
end

--- Check if preview is running for a buffer (defaults to current).
---@param buf? number
---@return boolean
function M.is_running(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  return buffers[buf] ~= nil
end

--- Configure birta options. Call before :BirtaPreview.
---@param opts? table
function M.setup(opts)
  config = vim.tbl_deep_extend("force", config, opts or {})
end

return M
