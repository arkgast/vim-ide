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
local skip_dirs = { [".git"] = true, ["node_modules"] = true, ["CMakeFiles"] = true, [".cache"] = true }

local function project_root()
  return vim.fs.root(0, root_markers) or vim.fn.getcwd()
end

-- Mach-O (64-bit, either byte order, or universal) or ELF.
local function is_binary(path)
  local f = io.open(path, "rb")
  if not f then
    return false
  end
  local magic = f:read(4) or ""
  f:close()
  return magic == "\207\250\237\254"
    or magic == "\254\237\250\207"
    or magic == "\202\254\186\190"
    or magic == "\190\186\254\202"
    or magic == "\127ELF"
end

-- Executables built under the project root, newest first (the last build wins).
local function find_executables(root)
  local found = {}
  for name, type in
    vim.fs.dir(root, {
      depth = 5,
      skip = function(dir)
        return not skip_dirs[vim.fs.basename(dir)] and not dir:match("%.dSYM$")
      end,
    })
  do
    if type == "file" then
      local path = vim.fs.joinpath(root, name)
      local stat = vim.uv.fs_stat(path)
      -- owner-executable bit, then the magic number (skips scripts)
      if stat and bit.band(stat.mode, 64) ~= 0 and is_binary(path) then
        table.insert(found, { path = path, mtime = stat.mtime.sec })
      end
    end
  end
  table.sort(found, function(a, b)
    return a.mtime > b.mtime
  end)
  return vim.tbl_map(function(e)
    return e.path
  end, found)
end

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
