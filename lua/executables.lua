-- Built executables under a project, shared by the C/C++ debugger
-- (plugins/dap-cpp.lua) and build/run (plugins/build.lua).
local M = {}

-- Build machinery that holds executables nobody wants to run or debug
-- (CMake's compiler checks leave an a.out under CMakeFiles).
local skip_dirs = { [".git"] = true, ["node_modules"] = true, ["CMakeFiles"] = true, [".cache"] = true }

-- Mach-O (64-bit, either byte order, or universal) or ELF.
function M.is_binary(path)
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

-- Executables built under `root`, newest first (the last build wins).
function M.find(root)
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
      if stat and bit.band(stat.mode, 64) ~= 0 and M.is_binary(path) then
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

return M
