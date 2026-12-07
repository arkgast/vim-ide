require("notify").setup({
  timeout = 2500,
  max_width = 80,
  render = "compact",
  stages = "fade",
})
vim.notify = require("notify")

require("noice").setup({
  lsp = {
    override = {
      ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
      ["vim.lsp.util.stylize_markdown"] = true,
      ["cmp.entry.get_documentation"] = true,
    },
    progress = { enabled = true },
    signature = { enabled = false },
    hover = { enabled = true },
  },
  presets = {
    bottom_search = true,
    command_palette = true,
    long_message_to_split = true,
    inc_rename = false,
    lsp_doc_border = true,
  },
  routes = {
    -- pyright reports "Analyzing…" progress after nearly every keystroke;
    -- keep progress for slower, rarer work (rust-analyzer indexing, etc.).
    {
      filter = {
        event = "lsp",
        kind = "progress",
        cond = function(message)
          return vim.tbl_get(message.opts, "progress", "client") == "pyright"
        end,
      },
      opts = { skip = true },
    },
    {
      filter = { event = "msg_show", kind = "", find = "written" },
      opts = { skip = true },
    },
  },
})
