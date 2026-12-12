-- Incremental selection on Neovim's builtin treesitter selection
-- (`vim.treesitter.select()`, the engine behind visual `an`/`in`), which
-- replaced nvim-treesitter's `incremental_selection` module (dropped on its
-- `main` branch). Keys are set per buffer in plugins/treesitter.lua.
local M = {}

-- Visual-select a 0-based, end-exclusive range (charwise).
local function select_range(srow, scol, erow, ecol)
  if ecol == 0 and erow > srow then
    erow = erow - 1
    ecol = #vim.fn.getline(erow + 1) + 1
  end
  if vim.fn.mode():match("^[vV\22]") then
    vim.cmd.normal({ "\27", bang = true })
  end
  vim.api.nvim_win_set_cursor(0, { srow + 1, scol })
  vim.cmd.normal({ "v", bang = true })
  vim.api.nvim_win_set_cursor(0, { erow + 1, math.max(ecol - 1, 0) })
end

-- Current visual selection as a 0-based, end-exclusive range.
local function selection_range()
  local a, b = vim.fn.getpos("v"), vim.fn.getpos(".")
  if a[2] > b[2] or (a[2] == b[2] and a[3] > b[3]) then
    a, b = b, a
  end
  -- end column: past the last byte of the (possibly multibyte) last char
  local line = vim.fn.getline(b[2])
  local char = vim.fn.strcharpart(line:sub(b[3]), 0, 1)
  return a[2] - 1, a[3] - 1, b[2] - 1, b[3] - 1 + math.max(#char, 1)
end

-- Normal mode: select the node under the cursor (the first step of the old
-- `init_selection`; `select("parent")` would skip straight to its parent).
function M.init()
  local node = vim.treesitter.get_node()
  if not node then
    return
  end
  local srow, scol, erow, ecol = node:range()
  select_range(srow, scol, erow, ecol)
end

-- Visual mode: grow to the parent node / shrink back to the child.
function M.grow()
  vim.treesitter.select("parent", vim.v.count1)
end

function M.shrink()
  vim.treesitter.select("child", vim.v.count1)
end

-- Visual mode: grow to the nearest enclosing scope (`@local.scope` from the
-- language's `locals` query), like the old `scope_incremental`.
function M.grow_scope()
  local parser = vim.treesitter.get_parser(0, nil, { error = false })
  if not parser then
    return
  end
  local srow, scol, erow, ecol = selection_range()
  local tree = parser:language_for_range({ srow, scol, erow, ecol })
  local query = vim.treesitter.query.get(tree:lang(), "locals")
  if not query then
    return
  end
  local node = tree:named_node_for_range({ srow, scol, erow, ecol })
  local root = node and node:tree():root()
  if not node or not root then
    return
  end

  local scopes = {}
  for id, n in query:iter_captures(root, 0) do
    if query.captures[id] == "local.scope" then
      scopes[n:id()] = true
    end
  end

  while node do
    local nsr, nsc, ner, nec = node:range()
    local larger = nsr < srow or (nsr == srow and nsc < scol) or ner > erow or (ner == erow and nec > ecol)
    if scopes[node:id()] and larger then
      select_range(nsr, nsc, ner, nec)
      return
    end
    node = node:parent()
  end
end

return M
