if vim.g.loaded_birta then
  return
end
vim.g.loaded_birta = true

local subcommands = {
  start = function() require("birta").start() end,
  stop = function() require("birta").stop() end,
  toggle = function() require("birta").toggle() end,
}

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
  fn()
end, {
  nargs = 1,
  complete = function(lead)
    return vim.tbl_filter(function(s) return s:find(lead, 1, true) == 1 end, names)
  end,
})
