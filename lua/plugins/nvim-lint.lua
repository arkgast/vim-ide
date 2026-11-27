local lint = require("lint")

lint.linters_by_ft = {
  javascript = { "deno", "eslint_d", "eslint" },
  javascriptreact = { "deno", "eslint_d", "eslint" },
  typescript = { "deno", "eslint_d", "eslint" },
  typescriptreact = { "deno", "eslint_d", "eslint" },
  python = { "pyright" },
  rust = { "clippy" },
  lua = { "luacheck" },
  go = { "golangci-lint" },
}

-- Resolve a linter's command the same way nvim-lint will (local
-- node_modules/.bin first, then PATH) and report whether it can run.
-- try_lint() reports a missing binary asynchronously via vim.notify, so
-- wrapping it in pcall does not suppress the ENOENT error; check up front.
local function linter_available(name)
  local linter = lint.linters[name]
  if not linter then
    return false
  end
  local cmd = type(linter) == "function" and linter().cmd or linter.cmd
  if type(cmd) == "function" then
    cmd = cmd()
  end
  return type(cmd) == "string" and vim.fn.executable(cmd) == 1
end

-- Lint on enter and save for js/ts files
vim.api.nvim_create_autocmd({ "BufWritePost", "BufEnter" }, {
  pattern = { "*.js", "*.jsx", "*.ts", "*.tsx" },
  callback = function()
    if vim.fn.findfile("deno.lock", ".;") ~= "" and linter_available("deno") then
      lint.try_lint("deno")
    end

    local packageFile = vim.fn.findfile("package.json", ".;")
    local yarnFile = vim.fn.findfile("yarn.json", ".;")
    if packageFile ~= "" or yarnFile ~= "" then
      for _, name in ipairs({ "eslint", "eslint_d" }) do
        if linter_available(name) then
          lint.try_lint(name)
          break
        end
      end
    end
  end,
})
