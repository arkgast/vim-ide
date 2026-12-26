local lint = require("lint")

-- Only linters that add something no language server already reports:
--   JS/TS  -> `eslint` LSP / denols (settings.deno.lint = true)
--   Python -> `ruff` LSP (types from pyright)
--   Rust   -> rust-analyzer runs clippy on save (rustaceanvim check.command)
lint.linters_by_ft = {
  lua = { "luacheck" },
  go = { "golangcilint" },
  -- only with a .solhint.json in the project (without one it reports nothing)
  solidity = { "solhint" },
}

-- Linters that read their config from the working directory run from the
-- project root rather than from wherever Neovim was started.
local cwd_markers = {
  solidity = { ".solhint.json", "foundry.toml", "hardhat.config.ts", "hardhat.config.js", ".git" },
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
    local ft = vim.bo[args.buf].filetype
    local names = available_linters(ft)
    if #names > 0 then
      local markers = cwd_markers[ft]
      lint.try_lint(names, { cwd = markers and vim.fs.root(args.buf, markers) or nil })
    end
  end,
})
