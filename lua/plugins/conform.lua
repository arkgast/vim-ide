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
    go = { "gofmt" },
    rust = { "rustfmt" },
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
    -- Prefer the project's own black (pinned version, same as CI), else the
    -- global one. Args/cwd come from conform's builtin black definition.
    black = {
      command = function(_, ctx)
        local venv = vim.fs.find({ ".venv", "venv" }, { path = ctx.dirname, upward = true, type = "directory" })[1]
        local local_black = venv and vim.fs.joinpath(venv, "bin", "black")
        if local_black and vim.fn.executable(local_black) == 1 then
          return local_black
        end
        return "black"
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
      command = "ruff",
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
