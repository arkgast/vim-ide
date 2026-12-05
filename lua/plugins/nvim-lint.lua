local lint = require("lint")

-- JS/TS linting is handled by language servers, not nvim-lint:
--   eslint -> the `eslint` LSP (vscode-eslint-language-server), with code actions
--   deno   -> denols (settings.deno.lint = true)
-- Python linting likewise comes from the `ruff` LSP (types from pyright).
lint.linters_by_ft = {
  rust = { "clippy" },
  lua = { "luacheck" },
  go = { "golangci-lint" },
}
