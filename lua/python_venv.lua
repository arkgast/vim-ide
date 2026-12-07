-- Python virtualenv lookup shared by pyright, ruff and black.
--
-- A project's own tools win over global ones, so the editor runs the same
-- versions as the project's CI: `<project>/.venv` (uv, poetry) or `venv`,
-- searched upward from the given path.
local M = {}

local function venv_dir(path)
  if not path or path == "" then
    return nil
  end
  return vim.fs.find({ ".venv", "venv" }, { path = path, upward = true, type = "directory" })[1]
end

-- Path to executable `name` in the nearest project virtualenv, or nil.
function M.bin(path, name)
  local venv = venv_dir(path)
  local exe = venv and vim.fs.joinpath(venv, "bin", name)
  if exe and vim.fn.executable(exe) == 1 then
    return exe
  end
end

-- Like M.bin, falling back to the global `name` on PATH.
function M.bin_or_global(path, name)
  return M.bin(path, name) or name
end

-- Interpreter for import resolution: the project's virtualenv, else an
-- activated $VIRTUAL_ENV, else nil (pyright then uses `python` on PATH).
function M.python(path)
  local py = M.bin(path, "python")
  if py then
    return py
  end
  local active = vim.env.VIRTUAL_ENV
  if active and vim.fn.executable(active .. "/bin/python") == 1 then
    return active .. "/bin/python"
  end
end

return M
