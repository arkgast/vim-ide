-- clangd extras: header/source switch, symbol info, type hierarchy, AST.
-- Inlay hints are Neovim's own (<leader>Th); this plugin no longer draws them.
require("clangd_extensions").setup({})

local filetypes = { "c", "cpp", "objc", "objcpp", "cuda" }

local function set_keymaps(bufnr)
  local function map(lhs, rhs, desc)
    vim.keymap.set("n", lhs, rhs, { buffer = bufnr, desc = desc })
  end
  map("<leader>ch", "<cmd>ClangdSwitchSourceHeader<cr>", "Switch source / header")
  map("<leader>ci", "<cmd>ClangdSymbolInfo<cr>", "Symbol info")
  map("<leader>cy", "<cmd>ClangdTypeHierarchy<cr>", "Type hierarchy")
  map("<leader>cx", "<cmd>ClangdAST<cr>", "Show AST")
end

-- The plugin loads on the first C/C++ buffer (ft), so map that one too.
if vim.tbl_contains(filetypes, vim.bo.filetype) then
  set_keymaps(vim.api.nvim_get_current_buf())
end
vim.api.nvim_create_autocmd("FileType", {
  pattern = filetypes,
  callback = function(args)
    set_keymaps(args.buf)
  end,
})
