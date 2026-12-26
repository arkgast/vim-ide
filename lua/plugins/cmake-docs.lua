-- Offline CMake reference from Homebrew's cmake-docs (brew install
-- cmake-docs): one HTML page per command, variable, property, module and
-- policy under <prefix>/share/doc/cmake/html, opened in the browser.
--   :CMakeDoc [name]   the page for `name` (Tab completes); no name: a
--                      fuzzy picker over every page
--   <leader>cD         (CMake buffers) the page for the word under the cursor,
--                      like crates.nvim's <leader>cD in Cargo.toml
-- The same pages as man pages: :Man cmake-commands, :Man cmake-variables, ...
-- Hover (<leader>i) in CMake buffers comes from neocmakelsp instead.
local M = {}

-- Lookup order for a name: a command first (case-insensitive in CMake),
-- then variables and target properties, which share names the most.
local sections = {
  "command",
  "variable",
  "prop_tgt",
  "module",
  "policy",
  "envvar",
  "prop_dir",
  "prop_sf",
  "prop_test",
  "prop_gbl",
  "prop_cache",
  "prop_inst",
  "prop_fs",
  "prop_rule",
  "generator",
  "cpack_gen",
  "manual",
}

-- Language-specific names are documented once with LANG in place of the
-- language: CMAKE_CXX_FLAGS -> CMAKE_LANG_FLAGS.
local langs = { "OBJCXX", "OBJC", "CXX", "CUDA", "HIP", "ISPC", "ASM", "Fortran", "Swift", "C" }

local html_dir
local function docs_dir()
  if html_dir == nil then
    html_dir = false
    -- $HOMEBREW_PREFIX first when set (a nil first entry would end ipairs)
    local prefixes = { "/opt/homebrew", "/usr/local" }
    if vim.env.HOMEBREW_PREFIX then
      table.insert(prefixes, 1, vim.env.HOMEBREW_PREFIX)
    end
    for _, prefix in ipairs(prefixes) do
      local dir = vim.fs.joinpath(prefix, "share/doc/cmake/html")
      if vim.fn.isdirectory(vim.fs.joinpath(dir, "command")) == 1 then
        html_dir = dir
        break
      end
    end
  end
  return html_dir or nil
end

local function exists(path)
  return vim.uv.fs_stat(path) ~= nil
end

local function candidates(name)
  local names = { name }
  for _, lang in ipairs(langs) do
    local generic, n = name:gsub("_" .. lang .. "_", "_LANG_", 1)
    if n == 0 then
      generic, n = name:gsub("_" .. lang .. "$", "_LANG")
    end
    if n > 0 then
      table.insert(names, generic)
      break
    end
  end
  return names
end

-- Path of the page documenting `name`, or nil.
function M.find(name)
  local dir = docs_dir()
  if not dir or name == "" then
    return nil
  end
  -- "command/add_executable" as offered by completion / the picker
  if name:find("/", 1, true) then
    local path = vim.fs.joinpath(dir, name .. ".html")
    return exists(path) and path or nil
  end
  for _, section in ipairs(sections) do
    -- command pages are lowercase; the others keep their case
    for _, n in ipairs(section == "command" and { name:lower() } or candidates(name)) do
      local path = vim.fs.joinpath(dir, section, n .. ".html")
      if exists(path) then
        return path
      end
    end
  end
end

-- Every page as "section/name".
local all
local function all_pages()
  if not all then
    all = {}
    local dir = docs_dir()
    for _, section in ipairs(dir and sections or {}) do
      for file, kind in vim.fs.dir(vim.fs.joinpath(dir, section)) do
        if kind == "file" and file:match("%.html$") then
          table.insert(all, section .. "/" .. file:sub(1, -6)) -- strip ".html"
        end
      end
    end
    table.sort(all)
  end
  return all
end

local function missing_docs()
  vim.notify("CMake docs not found: brew install cmake-docs", vim.log.levels.WARN)
end

function M.open(name)
  if not docs_dir() then
    return missing_docs()
  end
  if not name or name == "" then
    vim.ui.select(all_pages(), { prompt = "CMake docs:" }, function(choice)
      if choice then
        vim.ui.open(M.find(choice))
      end
    end)
    return
  end
  local path = M.find(name)
  if not path then
    vim.notify("No CMake page for " .. name .. " (:CMakeDoc lists them all)", vim.log.levels.WARN)
    return
  end
  vim.ui.open(path)
end

vim.api.nvim_create_user_command("CMakeDoc", function(opts)
  M.open(opts.args)
end, {
  nargs = "?",
  desc = "Open the offline CMake reference (cmake-docs) for a name",
  complete = function(lead)
    local lead_lower = lead:lower()
    return vim.tbl_filter(function(page)
      local name = page:match("[^/]+$")
      return vim.startswith(page:lower(), lead_lower) or vim.startswith(name:lower(), lead_lower)
    end, all_pages())
  end,
})

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("cmake_docs", { clear = true }),
  pattern = "cmake",
  callback = function(args)
    vim.keymap.set("n", "<leader>cD", function()
      -- <cword> stops at "$"/"{": ${CMAKE_CXX_FLAGS} gives the variable name.
      M.open(vim.fn.expand("<cword>"))
    end, { buffer = args.buf, desc = "CMake docs for word under cursor" })
  end,
})

return M
