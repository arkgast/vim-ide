require("ibl").setup({
  indent = { char = "│" },
  scope = {
    enabled = true,
    show_start = false,
    show_end = false,
  },
  exclude = {
    filetypes = {
      "help",
      "alpha",
      "dashboard",
      "neo-tree",
      "nvim-tree",
      "Trouble",
      "lazy",
      "notify",
      "toggleterm",
      "lspinfo",
    },
  },
})
