-- Python debugging through debugpy. The adapter is the global
-- `debugpy-adapter` (`uv tool install debugpy`, setup.sh); the program runs
-- with the project's venv python (lua/python_venv.lua, the same lookup as
-- pyright), so the project needs no debugpy of its own. Registers the
-- `python` adapter and launch configs, so the generic dap keymaps in
-- nvim-dap-ui.lua (<leader>db, <leader>dc, ...) work.
local dap = require("dap")
local dap_python = require("dap-python")
local python_venv = require("python_venv")

-- include_configs = false: its configs are named `file`, `attach`, ...;
-- ours below use the same names as the other languages.
dap_python.setup("debugpy-adapter", { include_configs = false })

local function buf_dir()
  local name = vim.api.nvim_buf_get_name(0)
  return name ~= "" and vim.fs.dirname(name) or vim.fn.getcwd()
end

local function python()
  return python_venv.python(buf_dir()) or "python3"
end

-- Also used by test_method/test_class (<leader>dt) and neotest's <leader>td.
dap_python.resolve_python = python

local root_markers = { "manage.py", "pyproject.toml", "setup.py", "setup.cfg", "requirements.txt", "Pipfile", ".git" }

local function project_root()
  return vim.fs.root(0, root_markers) or vim.fn.getcwd()
end

local function manage_py()
  local root = vim.fs.root(0, { "manage.py" })
  if not root then
    vim.notify("No manage.py above " .. buf_dir(), vim.log.levels.ERROR)
    return dap.ABORT
  end
  return vim.fs.joinpath(root, "manage.py")
end

local function ask_args()
  local input = vim.fn.input("Arguments: ")
  return input == "" and {} or require("dap.utils").splitstr(input)
end

dap.configurations.python = {
  {
    type = "python",
    request = "launch",
    name = "Launch file",
    program = "${file}",
    cwd = project_root,
    pythonPath = python,
    console = "integratedTerminal",
  },
  {
    type = "python",
    request = "launch",
    name = "Launch file with arguments",
    program = "${file}",
    args = ask_args,
    cwd = project_root,
    pythonPath = python,
    console = "integratedTerminal",
  },
  {
    -- --noreload: the autoreloader runs the app in a child process, where
    -- breakpoints would not be hit.
    type = "python",
    request = "launch",
    name = "Django: runserver",
    program = manage_py,
    args = { "runserver", "--noreload" },
    django = true,
    cwd = project_root,
    pythonPath = python,
    console = "integratedTerminal",
  },
  {
    -- The app waits for us: python -m debugpy --listen 5678 --wait-for-client app.py
    -- (needs debugpy in the project venv: uv add --dev debugpy)
    type = "python",
    request = "attach",
    name = "Attach to debugpy (port 5678)",
    connect = function()
      local port = tonumber(vim.fn.input("Port [5678]: ")) or 5678
      return { host = "127.0.0.1", port = port }
    end,
  },
}

-- <leader>dT re-runs the last test debugged with <leader>dt, like Go's.
local last_test
local function debug_test()
  dap_python.test_method()
end
dap.listeners.on_config["dap-python-last-test"] = function(config)
  if config.type == "python" and config.module and dap_python.test_runners[config.module] then
    last_test = vim.deepcopy(config)
  end
  return config
end
local function debug_last_test()
  if not last_test then
    vim.notify("No Python test debugged yet (<leader>dt)", vim.log.levels.WARN)
    return
  end
  dap.run(last_test)
end

local function set_test_keymaps(bufnr)
  vim.keymap.set("n", "<leader>dt", debug_test, { buffer = bufnr, desc = "Debug nearest Python test" })
  vim.keymap.set("n", "<leader>dT", debug_last_test, { buffer = bufnr, desc = "Debug last Python test" })
end

-- The plugin loads on the first Python buffer (ft = "python"), so map that one too.
set_test_keymaps(vim.api.nvim_get_current_buf())
vim.api.nvim_create_autocmd("FileType", {
  pattern = "python",
  callback = function(args)
    set_test_keymaps(args.buf)
  end,
})
