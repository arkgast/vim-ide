local wk = require("which-key")

wk.setup({
  preset = "modern",
  delay = 300,
  icons = {
    mappings = true,
  },
})

wk.add({
  { "<leader>A", group = "anchor/solana" },
  { "<leader>c", group = "code / c++ / crates" },
  { "<leader>r", group = "rust" },
  { "<leader>s", group = "swap" },
  { "<leader>S", group = "session" },
  { "<leader>p", group = "peek" },
  { "<leader>o", group = "organize" },
  { "<leader>T", group = "toggle" },
  { "<leader>H", group = "harpoon" },
  { "<leader>M", group = "markdown" },
  { "<leader>t", group = "test" },
  { "<leader>R", group = "refactor" },
  { "<leader>g", group = "git" },
  { "<leader>f", group = "find" },
  { "<leader>h", group = "hunks (gitsigns)" },
  { "<leader>x", group = "trouble" },
  { "<leader>d", group = "debug" },
  { "<leader>b", group = "build / run" },
  { "g", group = "goto" },
  { "]", group = "next" },
  { "[", group = "prev" },
})
