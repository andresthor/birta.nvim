if vim.g.loaded_birta then
  return
end
vim.g.loaded_birta = true

local subcommands = {
  start = function() require("birta").start() end,
  stop = function() require("birta").stop() end,
  toggle = function() require("birta").toggle() end,
  diff = function(rev) require("birta").diff(rev) end,
  ["diff!"] = function(rev) require("birta").diff_root(rev) end,
}

-- Subcommands that take one optional argument
local takes_arg = { diff = true, ["diff!"] = true }

local names = vim.tbl_keys(subcommands)
table.sort(names)

vim.api.nvim_create_user_command("Birta", function(opts)
  local sub = opts.fargs[1]
  if not sub then
    vim.notify("birta: subcommand required (" .. table.concat(names, ", ") .. ")", vim.log.levels.ERROR)
    return
  end
  local fn = subcommands[sub]
  if not fn then
    vim.notify("birta: unknown subcommand '" .. sub .. "'", vim.log.levels.ERROR)
    return
  end
  local max_args = takes_arg[sub] and 2 or 1
  if #opts.fargs > max_args then
    vim.notify("birta: too many arguments for '" .. sub .. "'", vim.log.levels.ERROR)
    return
  end
  fn(opts.fargs[2])
end, {
  nargs = "+",
  complete = function(lead, line)
    if line:match("^%S*%s+%S+%s+") then return {} end
    return vim.tbl_filter(function(s) return s:find(lead, 1, true) == 1 end, names)
  end,
})
