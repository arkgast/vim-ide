-- C/C++ (and Objective-C) debugging through lldb-dap. Xcode ships it; setup.sh
-- links it into ~/.local/bin (the same binary rustaceanvim uses for Rust).
-- Registers the `lldb-dap` adapter and launch configs, so the generic dap
-- keymaps in nvim-dap-ui.lua (<leader>db, <leader>dc, ...) work.
local dap = require("dap")

dap.adapters["lldb-dap"] = {
  type = "executable",
  command = "lldb-dap",
  name = "lldb-dap",
}

-- Same order as clangd's (nvim-lspconfig.lua): build files after .git.
local root_markers =
  { "compile_commands.json", "compile_flags.txt", ".clangd", ".git", "CMakeLists.txt", "Makefile", "meson.build" }
local function project_root()
  return vim.fs.root(0, root_markers) or vim.fn.getcwd()
end

local find_executables = require("executables").find

-- Like Go's "Debug main package": works from any file, asks which program
-- when the build produced several.
local function pick_program()
  local root = project_root()
  local exes = find_executables(root)
  if #exes == 0 then
    vim.notify("No built executable under " .. root .. " (build first, with -g)", vim.log.levels.ERROR)
    return dap.ABORT
  end
  if #exes == 1 then
    return exes[1]
  end
  return coroutine.create(function(dap_run_co)
    vim.ui.select(exes, {
      prompt = "Program:",
      format_item = function(path)
        return vim.fs.relpath(root, path) or path
      end,
    }, function(choice)
      coroutine.resume(dap_run_co, choice or dap.ABORT)
    end)
  end)
end

local function ask_args()
  local input = vim.fn.input("Arguments: ")
  return input == "" and {} or require("dap.utils").splitstr(input)
end

local configs = {
  {
    type = "lldb-dap",
    request = "launch",
    name = "Launch program",
    program = pick_program,
    cwd = project_root,
    args = {},
    stopOnEntry = false,
  },
  {
    type = "lldb-dap",
    request = "launch",
    name = "Launch program with arguments",
    program = pick_program,
    cwd = project_root,
    args = ask_args,
    stopOnEntry = false,
  },
  {
    type = "lldb-dap",
    request = "attach",
    name = "Attach to process",
    pid = require("dap.utils").pick_process,
  },
}

for _, language in ipairs({ "c", "cpp", "objc", "objcpp", "cuda" }) do
  dap.configurations[language] = configs
end
