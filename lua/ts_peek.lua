-- Peek a definition in a float: ask the LSP for the definition, widen it to
-- the enclosing treesitter textobject (`@function.outer`, `@class.outer`) and
-- show that code. Replaces nvim-treesitter-textobjects' `lsp_interop`, which
-- its `main` branch removed. Pressing the key again focuses the float.
local M = {}

local float_win ---@type integer?

-- Buffer holding the definition, loaded and with a parser for its language
-- (a hidden buffer has no filetype yet, so pick the language ourselves).
---@return integer bufnr, string filetype
local function load_target(uri)
  local buf = vim.uri_to_bufnr(uri)
  vim.fn.bufload(buf)
  local ft = vim.bo[buf].filetype
  if ft == "" then
    ft = vim.filetype.match({ buf = buf }) or ""
  end
  local lang = vim.treesitter.language.get_lang(ft)
  if lang then
    vim.treesitter.get_parser(buf, lang, { error = false })
  end
  return buf, ft
end

---@param query_string string textobject capture, e.g. "@function.outer"
function M.peek(query_string)
  if float_win and vim.api.nvim_win_is_valid(float_win) then
    vim.api.nvim_set_current_win(float_win)
    return
  end
  local client = vim.lsp.get_clients({ bufnr = 0, method = "textDocument/definition" })[1]
  if not client then
    vim.notify("Peek: no LSP client provides definitions", vim.log.levels.WARN)
    return
  end
  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
  client:request("textDocument/definition", params, function(err, result)
    if err then
      vim.notify("Peek: " .. err.message, vim.log.levels.ERROR)
      return
    end
    if result and vim.islist(result) then
      result = result[1]
    end
    if not result or vim.tbl_isempty(result) then
      vim.notify("Peek: no definition found", vim.log.levels.INFO)
      return
    end
    local uri = result.targetUri or result.uri
    local range = result.targetRange or result.range
    local buf, ft = load_target(uri)

    -- LSP range, widened to the textobject around the definition.
    local first, last = range.start.line, range["end"].line
    if range["end"].character == 0 and last > first then
      last = last - 1 -- exclusive end at column 0 adds no line
    end
    local ok, obj = pcall(
      require("nvim-treesitter-textobjects.shared").textobject_at_point,
      query_string,
      "textobjects",
      buf,
      { range.start.line + 1, range.start.character }
    )
    if ok and obj then
      first = math.min(first, obj[1])
      last = math.max(last, obj[5] == 0 and obj[4] - 1 or obj[4])
    end

    local lines = vim.api.nvim_buf_get_lines(buf, first, last + 1, false)
    local preview_buf, win = vim.lsp.util.open_floating_preview(lines, ft, { border = "rounded" })
    float_win = win
    -- Highlight with treesitter without setting 'filetype' (FileType would
    -- run LSP and plugin autocmds on the scratch buffer).
    local lang = vim.treesitter.language.get_lang(ft)
    if lang then
      pcall(vim.treesitter.start, preview_buf, lang)
    end
  end)
end

return M
