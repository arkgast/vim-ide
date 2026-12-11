require("nvim-highlight-colors").setup({
  render = "background",
  enable_named_colors = true,
  enable_tailwind = true,
  exclude_filetypes = { "lazy", "TelescopePrompt", "alpha" },
  virtual_symbol = "■",
})

vim.keymap.set("n", "<leader>Tc", "<cmd>HighlightColors Toggle<cr>", { desc = "Toggle color preview" })
