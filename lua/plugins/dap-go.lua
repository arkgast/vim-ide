-- Go debugging via Delve (`dlv` on PATH, installed by setup.sh). Registers the
-- `go` DAP adapter and launch configurations (file, package, test, attach), so
-- the generic dap keymaps in nvim-dap-ui.lua (<leader>db, <leader>dc, ...) work.
local dap = require("dap")
local dap_go = require("dap-go")

dap_go.setup()

-- Directories of the module's `main` packages (e.g. the root, cmd/api, cmd/worker).
local function main_packages(root)
  local res = vim
    .system({ "go", "list", "-f", '{{if eq .Name "main"}}{{.Dir}}{{end}}', "./..." }, { cwd = root, text = true })
    :wait()
  if res.code ~= 0 then
    return nil, vim.trim(res.stderr)
  end
  return vim.tbl_filter(function(line)
    return line ~= ""
  end, vim.split(res.stdout, "\n"))
end

local function module_root()
  return vim.fs.root(0, { "go.work", "go.mod" }) or vim.fn.getcwd()
end

-- dap-go's "Debug" builds the current file, so it fails ("Failed to launch")
-- from any file outside `package main`. This one works from any file: it
-- debugs the module's main package, asking which when there are several.
table.insert(dap.configurations.go, 1, {
  type = "go",
  name = "Debug main package",
  request = "launch",
  cwd = module_root,
  -- Delve builds from its own cwd (where Neovim started); outside the module
  -- that fails with "go.mod file not found"
  dlvCwd = module_root,
  program = function()
    local root = module_root()
    local dirs, err = main_packages(root)
    if not dirs or #dirs == 0 then
      vim.notify(err or ("No main package found under " .. root), vim.log.levels.ERROR)
      return dap.ABORT
    end
    if #dirs == 1 then
      return dirs[1]
    end
    return coroutine.create(function(dap_run_co)
      vim.ui.select(dirs, {
        prompt = "Main package:",
        format_item = function(dir)
          return vim.fs.relpath(root, dir) or dir
        end,
      }, function(choice)
        coroutine.resume(dap_run_co, choice or dap.ABORT)
      end)
    end)
  end,
})

local function set_test_keymaps(bufnr)
  vim.keymap.set("n", "<leader>dt", dap_go.debug_test, { buffer = bufnr, desc = "Debug nearest Go test" })
  vim.keymap.set("n", "<leader>dT", dap_go.debug_last_test, { buffer = bufnr, desc = "Debug last Go test" })
end

-- The plugin loads on the first Go buffer (ft = "go"), so map that one too.
set_test_keymaps(vim.api.nvim_get_current_buf())
vim.api.nvim_create_autocmd("FileType", {
  pattern = "go",
  callback = function(args)
    set_test_keymaps(args.buf)
  end,
})
