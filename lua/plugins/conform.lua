local conform = require("conform")

local slow_format_filetypes = {}

local function format_on_save(bufnr)
  if slow_format_filetypes[vim.bo[bufnr].filetype] then
    return
  end

  local function on_format(err)
    if err and err:match("timeout$") then
      slow_format_filetypes[vim.bo[bufnr].filetype] = true
    end
  end

  return { timeout_ms = 200, lsp_fallback = true }, on_format
end

local function format_after_save(bufnr)
  if not slow_format_filetypes[vim.bo[bufnr].filetype] then
    return
  end

  return { lsp_fallback = true }
end

conform.setup({
  format_on_save = format_on_save,
  format_after_save = format_after_save,
  formatters_by_ft = {
    lua = { "stylua" },
    -- goimports adds/removes imports, gofumpt matches gopls (gofumpt = true)
    go = { "goimports", "gofumpt" },
    rust = { "rustfmt" },
    -- clang-format honors the project's .clang-format (and sorts includes)
    c = { "clang-format" },
    cpp = { "clang-format" },
    objc = { "clang-format" },
    objcpp = { "clang-format" },
    cuda = { "clang-format" },
    python = { "black" },
    htmldjango = { "djlint" },
    javascript = { "prettierd", "prettier", stop_after_first = true },
    typescript = { "prettierd", "prettier", stop_after_first = true },
    typescriptreact = { "prettierd", "prettier", stop_after_first = true },
    json = { "fixjson" },
    css = { "prettierd", "prettier", stop_after_first = true },
    yaml = { "yq" },
    solidity = { "forge" },
    nginx = { "nginxfmt" },
    -- ["*"] = { "codespell" },
  },
  formatters = {
    -- Python tools prefer the project's venv copy (lua/python_venv.lua), else
    -- the global one; args/cwd come from conform's builtin definitions.
    black = {
      command = function(_, ctx)
        return require("python_venv").bin_or_global(ctx.dirname, "black")
      end,
    },
    forge = {
      command = "forge",
      args = { "fmt", "--raw", "--" },
      stdin = true,
    },
    -- Not run on save: used by :OrganizeImports for Python. Removes unused
    -- imports (F401) and sorts them (I) in one pass, nothing else. Respects
    -- the project's ruff config (isort settings, per-file-ignores); unsafe
    -- removals, e.g. re-exports in __init__.py, are skipped.
    ruff_imports = {
      command = function(_, ctx)
        return require("python_venv").bin_or_global(ctx.dirname, "ruff")
      end,
      args = { "check", "--fix-only", "--select", "F401,I", "--stdin-filename", "$FILENAME", "-" },
      stdin = true,
      cwd = require("conform.util").root_file({ "pyproject.toml", "ruff.toml", ".ruff.toml" }),
    },
    deno = {
      command = "deno",
      args = { "fmt", "-" },
      stdin = true,
    },
    nginxfmt = {
      command = "nginxfmt",
      args = { "-" },
      stdin = true,
    },
  },
})
