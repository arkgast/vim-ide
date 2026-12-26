-- Build and run for C/C++, Rust and Go: the same <leader>b keys in each.
--   <leader>bb build: errors and warnings to the quickfix list; Trouble opens
--              only when the build fails
--   <leader>br build, then run the program in a terminal split (it reads
--              stdin; q closes the split)
--   <leader>bR the same, asking for arguments
--   <leader>bl repeat the last build / run / debug
--   <leader>bs stop the running build or program
--   <leader>bt choose the program to run when there are several (remembered
--              per project for the session)
--   <leader>bc clean the build output
--   <leader>bd build, then debug the program (no launch-config picker)
-- Project kinds:
--   C/C++: CMake (configured once into build/, Debug, compile_commands.json
--          linked into the root for clangd), Makefile (`bear -- make` the
--          first time for clangd), else a lone file compiled into a cache dir
--   Rust:  Cargo, else a lone file through rustc
--   Go:    module (go.mod / go.work), else a lone file
-- A folder that looks like a project (inside a git repo, or with several
-- sources) but lacks the project file (CMakeLists.txt, Cargo.toml, go.mod)
-- gets a Yes/No prompt to create it; "No" is remembered for the session and
-- the file is built on its own instead. Nothing touches .gitignore.
local M = {}

local uv = vim.uv
local levels = vim.log.levels
local cache_dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "build-run")

local state = {
  build = nil, -- vim.SystemObj of the running build step
  term = {}, -- { win, buf, job } of the run split
  last = nil, -- function repeating the last action
  targets = {}, -- project root -> chosen program
  declined = {}, -- "kind:root" -> true when the scaffold prompt got "No"
}

local function notify(msg, level)
  vim.notify(msg, level or levels.INFO, { title = "Build" })
end

-- ---------------------------------------------------------------------------
-- Helpers

local function exists(path)
  return uv.fs_stat(path) ~= nil
end

-- errorformat of one of Neovim's :compiler plugins (gcc, cargo, go)
local efm_cache = {}
local function efm(compiler)
  if not efm_cache[compiler] then
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_call(buf, function()
      vim.cmd("compiler " .. compiler)
      efm_cache[compiler] = vim.bo.errorformat
    end)
    vim.api.nvim_buf_delete(buf, { force = true })
  end
  return efm_cache[compiler]
end

-- Quickfix items from a command's output; relative paths resolve from `cwd`.
local function parse(lines, compiler, cwd)
  local prev = vim.fn.getcwd()
  vim.fn.chdir(cwd)
  local items = vim.fn.getqflist({ lines = lines, efm = efm(compiler) }).items
  vim.fn.chdir(prev)
  return items
end

local function sanitize(name)
  local s = name:gsub("[^%w_-]", "_")
  return s ~= "" and s or "app"
end

-- Output path for a lone file, unique per source path.
local function lone_output(file)
  local dir = vim.fs.joinpath(cache_dir, vim.fn.sha256(file):sub(1, 12))
  vim.fn.mkdir(dir, "p")
  return vim.fs.joinpath(dir, sanitize(vim.fn.fnamemodify(file, ":t:r")))
end

local skip_dirs = { [".git"] = true, build = true, target = true, node_modules = true, CMakeFiles = true }

-- Source files with one of `exts` under `dir` (a few levels deep).
local function sources(dir, exts, depth)
  local found = {}
  for name, kind in
    vim.fs.dir(dir, {
      depth = depth or 4,
      skip = function(d)
        return not skip_dirs[vim.fs.basename(d)]
      end,
    })
  do
    local ext = name:match("%.([%w]+)$")
    if kind == "file" and ext and exts[ext] then
      table.insert(found, name)
    end
  end
  return found
end

-- Where a project file would go: the git root (not $HOME, which may be a
-- dotfiles repo), else the file's folder if it holds several sources.
-- nil means a lone file: build it on its own, create nothing.
local function project_dir(file, exts)
  local git = vim.fs.root(file, ".git")
  if git and git ~= vim.fs.normalize(vim.env.HOME) then
    return git
  end
  local dir = vim.fs.dirname(file)
  if #sources(dir, exts, 1) >= 2 then
    return dir
  end
end

-- Asks once: on "Yes" calls yes(), on "No" remembers it and calls no();
-- Esc cancels the action.
local function offer(key, question, yes, no)
  if state.declined[key] then
    return no()
  end
  vim.ui.select({ "Yes", "No" }, { prompt = question }, function(choice)
    if choice == "Yes" then
      yes()
    elseif choice == "No" then
      state.declined[key] = true
      no()
    end
  end)
end

local function run_sync(cmd, cwd)
  local res = vim.system(cmd, { cwd = cwd, text = true }):wait()
  if res.code ~= 0 then
    notify(table.concat(cmd, " ") .. " failed:\n" .. vim.trim((res.stderr or "") .. (res.stdout or "")), levels.ERROR)
    return nil
  end
  return res.stdout
end

-- ---------------------------------------------------------------------------
-- Running steps, the quickfix list and the terminal

-- Runs `steps` ({ cmd, cwd } each) one after another; the output goes to the
-- quickfix list through `compiler`'s errorformat. Calls on_success() when
-- every step passed.
local function build(ctx, on_success)
  if state.build then
    notify("A build is already running (<leader>bs stops it)", levels.WARN)
    return
  end
  local steps = ctx.build_steps()
  local items, raw = {}, {}
  local started = uv.hrtime()
  notify(ctx.title .. "…")

  local function finish(ok)
    state.build = nil
    local valid = vim.tbl_filter(function(i)
      return i.valid == 1
    end, items)
    if #valid > 0 then
      vim.fn.setqflist({}, " ", { title = ctx.title, items = items })
    else
      -- nothing parsed (e.g. a CMake configure error): show the raw output
      vim.fn.setqflist({}, " ", { title = ctx.title, lines = raw, efm = "%+G%.%#" })
    end
    local secs = string.format("%.1f s", (uv.hrtime() - started) / 1e9)
    if ok then
      local warnings = #valid > 0 and string.format(" (%d warnings, :copen)", #valid) or ""
      notify("✓ " .. ctx.title .. " " .. secs .. warnings)
      if on_success then
        on_success()
      end
    else
      notify(
        "✗ " .. ctx.title .. " failed" .. (#valid > 0 and string.format(" (%d errors)", #valid) or ""),
        levels.ERROR
      )
      local has_trouble, trouble = pcall(require, "trouble")
      if #valid > 0 and has_trouble then
        trouble.open("quickfix")
      else
        vim.cmd("botright copen")
      end
    end
  end

  local function step(i)
    local s = steps[i]
    if not s then
      return finish(true)
    end
    state.build = vim.system(s.cmd, { cwd = s.cwd, text = true }, function(res)
      vim.schedule(function()
        local lines = vim.split((res.stdout or "") .. (res.stderr or ""), "\n", { trimempty = true })
        vim.list_extend(raw, lines)
        vim.list_extend(items, parse(lines, ctx.compiler, s.cwd))
        if res.code ~= 0 then
          finish(false)
        else
          step(i + 1)
        end
      end)
    end)
  end
  step(1)
end

-- Runs `cmd` in the bottom terminal split, reusing it from the last run.
local function run_in_term(cmd, cwd)
  local t = state.term
  if t.job then
    pcall(vim.fn.jobstop, t.job)
  end
  if t.win and vim.api.nvim_win_is_valid(t.win) then
    vim.api.nvim_set_current_win(t.win)
  else
    vim.cmd("botright 15split")
    t.win = vim.api.nvim_get_current_win()
  end
  local old = t.buf
  vim.cmd.enew()
  t.buf = vim.api.nvim_get_current_buf()
  if old and old ~= t.buf and vim.api.nvim_buf_is_valid(old) then
    pcall(vim.api.nvim_buf_delete, old, { force = true })
  end
  t.job = vim.fn.jobstart(cmd, {
    term = true,
    cwd = cwd,
    on_exit = function()
      t.job = nil
    end,
  })
  vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = t.buf, desc = "Close the run split" })
  vim.cmd.startinsert()
end

local function ask_args(cb)
  vim.ui.input({ prompt = "Arguments: " }, function(input)
    if input then
      cb(input == "" and {} or require("dap.utils").splitstr(input))
    end
  end)
end

-- Calls cb(target): the only one, the one chosen before, or asks.
local function select_target(ctx, force, cb)
  local list = ctx.targets()
  if #list == 0 then
    notify("Nothing to run in " .. ctx.root .. " yet (build first: <leader>bb)", levels.WARN)
    return
  end
  local saved = state.targets[ctx.root]
  if not force then
    if #list == 1 then
      return cb(list[1])
    end
    if saved and vim.tbl_contains(list, saved) then
      return cb(saved)
    end
  end
  vim.ui.select(list, {
    prompt = "Program to run:",
    format_item = function(t)
      return ctx.format_target and ctx.format_target(t) or (vim.fs.relpath(ctx.root, t) or t)
    end,
  }, function(choice)
    if choice then
      state.targets[ctx.root] = choice
      cb(choice)
    end
  end)
end

-- ---------------------------------------------------------------------------
-- C / C++

local c_exts = { c = true, cc = true, cpp = true, cxx = true, ["c++"] = true }

-- The top-level CMakeLists.txt (a subdirectory's belongs to its parent's).
local function cmake_root(file)
  local root = vim.fs.root(file, "CMakeLists.txt")
  while root do
    local parent = vim.fs.dirname(root)
    if parent == root or not exists(vim.fs.joinpath(parent, "CMakeLists.txt")) then
      break
    end
    root = parent
  end
  return root
end

local function write_cmakelists(dir)
  local has_c, has_cpp = false, false
  for _, f in ipairs(sources(dir, c_exts)) do
    if f:match("%.c$") then
      has_c = true
    else
      has_cpp = true
    end
  end
  if not has_c and not has_cpp then
    has_cpp = true
  end
  local name = sanitize(vim.fs.basename(dir))
  local langs = (has_c and "C " or "") .. (has_cpp and "CXX" or "")
  local lines = {
    "# Created by Neovim's build/run (<leader>bb). Edit freely: list the sources",
    "# explicitly or add targets as the project grows.",
    "cmake_minimum_required(VERSION 3.20)",
    ("project(%s LANGUAGES %s)"):format(name, vim.trim(langs)),
    "",
  }
  if has_c then
    vim.list_extend(lines, { "set(CMAKE_C_STANDARD 17)", "set(CMAKE_C_STANDARD_REQUIRED ON)" })
  end
  if has_cpp then
    vim.list_extend(lines, { "set(CMAKE_CXX_STANDARD 23)", "set(CMAKE_CXX_STANDARD_REQUIRED ON)" })
  end
  vim.list_extend(lines, {
    "# compile_commands.json tells clangd the flags",
    "set(CMAKE_EXPORT_COMPILE_COMMANDS ON)",
    "",
    "# Debug unless asked otherwise, so the debugger works",
    "if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)",
    "  set(CMAKE_BUILD_TYPE Debug)",
    "endif()",
    "",
    "# Every source in the project, new files included, except the build output.",
    "# One executable: if several files have their own main(), list the sources",
    "# per add_executable instead.",
    "file(GLOB_RECURSE SOURCES CONFIGURE_DEPENDS *.c *.cc *.cpp *.cxx)",
    'list(FILTER SOURCES EXCLUDE REGEX "/(build|CMakeFiles)/")',
    ("add_executable(%s ${SOURCES})"):format(name),
    ("target_compile_options(%s PRIVATE -Wall -Wextra -Wpedantic)"):format(name),
  })
  vim.fn.writefile(lines, vim.fs.joinpath(dir, "CMakeLists.txt"))
  notify("Created " .. vim.fs.joinpath(dir, "CMakeLists.txt"))
end

local function lldb_config(program, cwd, args)
  return {
    type = "lldb-dap",
    request = "launch",
    name = "Debug " .. vim.fs.basename(program),
    program = program,
    cwd = cwd,
    args = args or {},
  }
end

local function cmake_ctx(root)
  local build_dir = vim.fs.joinpath(root, "build")
  return {
    root = root,
    title = "cmake build",
    compiler = "gcc",
    build_steps = function()
      local steps = {}
      if not exists(vim.fs.joinpath(build_dir, "CMakeCache.txt")) then
        table.insert(steps, {
          cwd = root,
          cmd = {
            "cmake",
            "-S",
            root,
            "-B",
            build_dir,
            "-DCMAKE_BUILD_TYPE=Debug",
            "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
          },
        })
      end
      table.insert(steps, { cwd = root, cmd = { "cmake", "--build", build_dir, "-j" } })
      return steps
    end,
    after_build = function()
      -- clangd looks for compile_commands.json in the root
      local link = vim.fs.joinpath(root, "compile_commands.json")
      if not uv.fs_lstat(link) and exists(vim.fs.joinpath(build_dir, "compile_commands.json")) then
        uv.fs_symlink("build/compile_commands.json", link)
      end
    end,
    targets = function()
      return require("executables").find(build_dir)
    end,
    run_cmd = function(exe, args)
      return vim.list_extend({ exe }, args), root
    end,
    debug_config = function(exe, args)
      return lldb_config(exe, root, args)
    end,
    clean_steps = { { cwd = root, cmd = { "cmake", "--build", build_dir, "--target", "clean" } } },
  }
end

local function make_ctx(root)
  return {
    root = root,
    title = "make",
    compiler = "gcc",
    build_steps = function()
      local first = not exists(vim.fs.joinpath(root, "compile_commands.json")) and vim.fn.executable("bear") == 1
      return { { cwd = root, cmd = first and { "bear", "--", "make" } or { "make" } } }
    end,
    targets = function()
      return require("executables").find(root)
    end,
    run_cmd = function(exe, args)
      return vim.list_extend({ exe }, args), root
    end,
    debug_config = function(exe, args)
      return lldb_config(exe, root, args)
    end,
    clean_steps = { { cwd = root, cmd = { "make", "clean" } } },
  }
end

local function lone_c_ctx(file)
  local out = lone_output(file)
  local is_c = file:match("%.c$") ~= nil
  local dir = vim.fs.dirname(file)
  return {
    root = dir,
    title = (is_c and "cc " or "c++ ") .. vim.fs.basename(file),
    compiler = "gcc",
    build_steps = function()
      local cc = is_c and { "cc", "-std=c17" } or { "c++", "-std=c++23" }
      return { { cwd = dir, cmd = vim.list_extend(cc, { "-g", "-Wall", "-Wextra", "-o", out, file }) } }
    end,
    targets = function()
      return exists(out) and { out } or {}
    end,
    run_cmd = function(exe, args)
      return vim.list_extend({ exe }, args), dir
    end,
    debug_config = function(exe, args)
      return lldb_config(exe, dir, args)
    end,
    clean_files = { out },
  }
end

local function resolve_c(file, cb)
  local root = cmake_root(file)
  if root then
    return cb(cmake_ctx(root))
  end
  root = vim.fs.root(file, { "Makefile", "makefile", "GNUmakefile" })
  if root then
    return cb(make_ctx(root))
  end
  local dir = project_dir(file, c_exts)
  if not dir then
    return cb(lone_c_ctx(file))
  end
  offer("cmake:" .. dir, "No CMakeLists.txt in " .. vim.fn.fnamemodify(dir, ":~") .. ". Create one?", function()
    write_cmakelists(dir)
    cb(cmake_ctx(dir))
  end, function()
    cb(lone_c_ctx(file))
  end)
end

-- ---------------------------------------------------------------------------
-- Rust

local function cargo_ctx(root)
  local meta
  local function metadata()
    if not meta then
      local out = run_sync({ "cargo", "metadata", "--no-deps", "--format-version", "1" }, root)
      meta = out and vim.json.decode(out) or { packages = {}, target_directory = root .. "/target" }
    end
    return meta
  end
  -- targets are "package::bin"
  local function split(t)
    return t:match("^(.-)::(.*)$")
  end
  return {
    root = root,
    title = "cargo build",
    compiler = "cargo",
    build_steps = function()
      return { { cwd = root, cmd = { "cargo", "build", "--message-format=short" } } }
    end,
    targets = function()
      local list = {}
      for _, pkg in ipairs(metadata().packages) do
        for _, t in ipairs(pkg.targets) do
          if vim.tbl_contains(t.kind, "bin") then
            table.insert(list, pkg.name .. "::" .. t.name)
          end
        end
      end
      return list
    end,
    format_target = function(t)
      local pkg, bin = split(t)
      -- the package name only helps in a workspace with several packages
      return #metadata().packages > 1 and (pkg .. ": " .. bin) or bin
    end,
    run_cmd = function(t, args)
      local pkg, bin = split(t)
      return vim.list_extend({ "cargo", "run", "-q", "--package", pkg, "--bin", bin, "--" }, args), root
    end,
    debug_config = function(t, args)
      local _, bin = split(t)
      return lldb_config(vim.fs.joinpath(metadata().target_directory, "debug", bin), root, args)
    end,
    clean_steps = { { cwd = root, cmd = { "cargo", "clean" } } },
  }
end

local function lone_rust_ctx(file)
  local out = lone_output(file)
  local dir = vim.fs.dirname(file)
  return {
    root = dir,
    title = "rustc " .. vim.fs.basename(file),
    compiler = "cargo",
    build_steps = function()
      return {
        { cwd = dir, cmd = { "rustc", "--edition=2024", "-g", "--error-format=short", "-o", out, file } },
      }
    end,
    targets = function()
      return exists(out) and { out } or {}
    end,
    run_cmd = function(exe, args)
      return vim.list_extend({ exe }, args), dir
    end,
    debug_config = function(exe, args)
      return lldb_config(exe, dir, args)
    end,
    clean_files = { out },
  }
end

local function resolve_rust(file, cb)
  local root = vim.fs.root(file, "Cargo.toml")
  if root then
    return cb(cargo_ctx(root))
  end
  local dir = project_dir(file, { rs = true })
  if not dir then
    return cb(lone_rust_ctx(file))
  end
  offer(
    "cargo:" .. dir,
    "No Cargo.toml in " .. vim.fn.fnamemodify(dir, ":~") .. ". Create one (cargo init)?",
    function()
      -- --vcs none: no git repo and no .gitignore
      if run_sync({ "cargo", "init", "--vcs", "none" }, dir) then
        notify("Created " .. vim.fs.joinpath(dir, "Cargo.toml"))
        cb(cargo_ctx(dir))
      end
    end,
    function()
      cb(lone_rust_ctx(file))
    end
  )
end

-- ---------------------------------------------------------------------------
-- Go

local function go_ctx(root)
  return {
    root = root,
    title = "go build",
    compiler = "go",
    build_steps = function()
      return { { cwd = root, cmd = { "go", "build", "./..." } } }
    end,
    -- directories of the main packages
    targets = function()
      local out = run_sync({ "go", "list", "-f", '{{if eq .Name "main"}}{{.Dir}}{{end}}', "./..." }, root)
      return vim.split(out or "", "\n", { trimempty = true })
    end,
    format_target = function(dir)
      local rel = vim.fs.relpath(root, dir)
      return (rel == nil or rel == ".") and "." or ("./" .. rel)
    end,
    run_cmd = function(dir, args)
      local rel = vim.fs.relpath(root, dir) or "."
      return vim.list_extend({ "go", "run", rel == "." and "." or ("./" .. rel) }, args), root
    end,
    debug_config = function(dir, args)
      -- dlvCwd: Delve builds from its own cwd (where Neovim started), which
      -- may be outside the module ("go.mod file not found")
      return {
        type = "go",
        request = "launch",
        name = "Debug " .. dir,
        program = dir,
        cwd = root,
        dlvCwd = root,
        args = args or {},
      }
    end,
    clean_steps = { { cwd = root, cmd = { "go", "clean" } } },
  }
end

local function lone_go_ctx(file)
  local out = lone_output(file)
  local dir = vim.fs.dirname(file)
  return {
    root = dir,
    title = "go build " .. vim.fs.basename(file),
    compiler = "go",
    build_steps = function()
      return { { cwd = dir, cmd = { "go", "build", "-o", out, file } } }
    end,
    targets = function()
      return exists(out) and { out } or {}
    end,
    run_cmd = function(exe, args)
      return vim.list_extend({ exe }, args), dir
    end,
    debug_config = function(_, args)
      return {
        type = "go",
        request = "launch",
        name = "Debug " .. file,
        program = file,
        cwd = dir,
        dlvCwd = dir,
        args = args or {},
      }
    end,
    clean_files = { out },
  }
end

local function resolve_go(file, cb)
  local root = vim.fs.root(file, { "go.work", "go.mod" })
  if root then
    return cb(go_ctx(root))
  end
  local dir = project_dir(file, { go = true })
  if not dir then
    return cb(lone_go_ctx(file))
  end
  local module = sanitize(vim.fs.basename(dir)):lower()
  offer(
    "go:" .. dir,
    "No go.mod in " .. vim.fn.fnamemodify(dir, ":~") .. ". Create one (go mod init " .. module .. ")?",
    function()
      if run_sync({ "go", "mod", "init", module }, dir) then
        notify("Created " .. vim.fs.joinpath(dir, "go.mod"))
        cb(go_ctx(dir))
      end
    end,
    function()
      cb(lone_go_ctx(file))
    end
  )
end

-- ---------------------------------------------------------------------------
-- Actions

local resolvers = {
  c = resolve_c,
  cpp = resolve_c,
  objc = resolve_c,
  objcpp = resolve_c,
  cuda = resolve_c,
  rust = resolve_rust,
  go = resolve_go,
}

local function with_ctx(cb)
  local resolve = resolvers[vim.bo.filetype]
  local file = vim.api.nvim_buf_get_name(0)
  if not resolve or file == "" then
    notify("Build/run works in C, C++, Rust and Go files", levels.WARN)
    return
  end
  vim.cmd("silent! wall")
  resolve(vim.fs.normalize(file), cb)
end

local function build_then(ctx, after)
  build(ctx, function()
    if ctx.after_build then
      ctx.after_build()
    end
    if after then
      after()
    end
  end)
end

local function remember(action)
  state.last = action
  action()
end

function M.build()
  with_ctx(function(ctx)
    remember(function()
      build_then(ctx)
    end)
  end)
end

local function run_with(args_cb)
  with_ctx(function(ctx)
    args_cb(function(args)
      remember(function()
        build_then(ctx, function()
          select_target(ctx, false, function(t)
            local cmd, cwd = ctx.run_cmd(t, args)
            run_in_term(cmd, cwd)
          end)
        end)
      end)
    end)
  end)
end

function M.run()
  run_with(function(cb)
    cb({})
  end)
end

function M.run_args()
  run_with(ask_args)
end

function M.debug()
  with_ctx(function(ctx)
    remember(function()
      build_then(ctx, function()
        select_target(ctx, false, function(t)
          require("dap").run(ctx.debug_config(t, {}))
        end)
      end)
    end)
  end)
end

function M.choose_target()
  with_ctx(function(ctx)
    select_target(ctx, true, function(t)
      notify("Program: " .. (ctx.format_target and ctx.format_target(t) or vim.fs.basename(t)))
    end)
  end)
end

function M.clean()
  with_ctx(function(ctx)
    for _, f in ipairs(ctx.clean_files or {}) do
      os.remove(f)
    end
    if ctx.clean_steps then
      build({
        title = "clean",
        compiler = ctx.compiler,
        build_steps = function()
          return ctx.clean_steps
        end,
      }, nil)
    else
      notify("✓ cleaned")
    end
  end)
end

function M.repeat_last()
  if state.last then
    state.last()
  else
    notify("Nothing built or run yet", levels.WARN)
  end
end

function M.stop()
  local stopped = false
  if state.build then
    state.build:kill(15)
    state.build = nil
    stopped = true
  end
  if state.term.job then
    vim.fn.jobstop(state.term.job)
    stopped = true
  end
  notify(stopped and "Stopped" or "Nothing running")
end

-- ---------------------------------------------------------------------------
-- Keys and commands

local keys = {
  { "<leader>bb", M.build, "Build" },
  { "<leader>br", M.run, "Build and run" },
  { "<leader>bR", M.run_args, "Build and run with arguments" },
  { "<leader>bl", M.repeat_last, "Repeat last build / run" },
  { "<leader>bs", M.stop, "Stop build / program" },
  { "<leader>bt", M.choose_target, "Choose program to run" },
  { "<leader>bc", M.clean, "Clean build output" },
  { "<leader>bd", M.debug, "Build and debug" },
}

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("build_run", { clear = true }),
  pattern = vim.tbl_keys(resolvers),
  callback = function(args)
    for _, k in ipairs(keys) do
      vim.keymap.set("n", k[1], k[2], { buffer = args.buf, desc = k[3] })
    end
  end,
})

vim.api.nvim_create_user_command("Build", M.build, { desc = "Build the project / file" })
vim.api.nvim_create_user_command("Run", function(o)
  if o.args == "" then
    return M.run()
  end
  run_with(function(cb)
    cb(require("dap.utils").splitstr(o.args))
  end)
end, { nargs = "*", desc = "Build and run the project / file" })
vim.api.nvim_create_user_command("BuildStop", M.stop, { desc = "Stop the build / program" })

return M
