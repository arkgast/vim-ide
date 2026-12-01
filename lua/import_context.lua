-- Detect whether the cursor is inside an import/export specifier list, where a
-- completed function name must stay a bare identifier (`import { fn }`), never
-- a call (`import { fn() }`).
local M = {}

-- Treesitter node types (JS/TS, Python, Rust, Go) that only hold names.
local import_nodes = {
  import_statement = true, -- js/ts, python
  import_clause = true,
  named_imports = true,
  import_specifier = true,
  namespace_import = true,
  export_clause = true, -- `export { a, b }`
  export_specifier = true,
  import_from_statement = true, -- python
  use_declaration = true, -- rust
  import_spec = true, -- go
}

local js_filetypes = {
  javascript = true,
  javascriptreact = true,
  typescript = true,
  typescriptreact = true,
}

function M.in_import()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  -- The tree can lag behind the buffer right after a completion edit; reparse
  -- (incrementally) so we don't read a node from the previous text.
  local has_parser, parser = pcall(vim.treesitter.get_parser, 0)
  if has_parser and parser then
    parser:parse({ row - 1, row })
  end
  local ok, node = pcall(vim.treesitter.get_node, { pos = { row - 1, math.max(col - 1, 0) } })
  while ok and node do
    if import_nodes[node:type()] then
      return true
    end
    node = node:parent()
  end
  -- A half-typed `import { fo` (no `from` yet) parses as an ERROR node, so
  -- fall back to the text before the cursor for single-line JS/TS imports.
  if js_filetypes[vim.bo.filetype] then
    local before = vim.api.nvim_get_current_line():sub(1, col)
    return before:match("^%s*import[%s{]") ~= nil
      or before:match("^%s*export%s*{") ~= nil
      or before:match("^%s*export%s+type%s*{") ~= nil
  end
  return false
end

return M
