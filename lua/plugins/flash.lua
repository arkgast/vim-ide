require("flash").setup({
  modes = {
    -- f/F/t/T/;/, stay native Vim. Flash's char mode made `df{` wait for a
    -- jump label whenever several `{` were on screen (jump_labels), let f/t
    -- cross lines (multi_line), and after a dot-repeated `df{.` a later `dt{`
    -- acted like `df{`. Label jumps remain on `s`/`S`/`r`.
    char = {
      enabled = false,
    },
    search = {
      enabled = false,
    },
  },
})

local flash = require("flash")
vim.keymap.set({ "n", "x", "o" }, "s", flash.jump, { desc = "Flash jump" })
vim.keymap.set({ "n", "x", "o" }, "S", flash.treesitter, { desc = "Flash treesitter" })
vim.keymap.set("o", "r", flash.remote, { desc = "Remote flash" })
