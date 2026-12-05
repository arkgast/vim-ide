local lint = require("lint")

-- Only linters that add something no language server already reports:
--   JS/TS  -> `eslint` LSP / denols (settings.deno.lint = true)
--   Python -> `ruff` LSP (types from pyright)
--   Rust   -> rust-analyzer runs clippy on save (rustaceanvim check.command)
lint.linters_by_ft = {
  lua = { "luacheck" },
  go = { "golangcilint" },
}

-- Linter names for a filetype whose executable is installed, so a missing
-- tool is silently skipped instead of erroring on every save.
local function available_linters(ft)
  local names = {}
  for _, name in ipairs(lint.linters_by_ft[ft] or {}) do
    local linter = lint.linters[name]
    if type(linter) == "function" then
      linter = linter()
    end
    local cmd = linter and linter.cmd
    if type(cmd) == "function" then
      cmd = cmd()
    end
    if cmd and vim.fn.executable(cmd) == 1 then
      table.insert(names, name)
    end
  end
  return names
end

vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "InsertLeave" }, {
  group = vim.api.nvim_create_augroup("nvim_lint", { clear = true }),
  callback = function(args)
    if vim.bo[args.buf].buftype ~= "" then
      return
    end
    local names = available_linters(vim.bo[args.buf].filetype)
    if #names > 0 then
      lint.try_lint(names)
    end
  end,
})
