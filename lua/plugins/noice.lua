require("notify").setup({
  timeout = 2500,
  max_width = 80,
  -- wrap long messages (e.g. DAP launch errors) instead of cutting them at max_width
  render = "wrapped-compact",
  stages = "fade",
  -- The fade needs the colour behind the window. Its default, the
  -- NotifyBackground group (linked to Normal), can lack a background, e.g.
  -- while the colorscheme is (re)loading; notify then shows a "has no
  -- background highlight" warning. Use Normal's background, else gruvbox's.
  background_colour = function()
    local bg = vim.api.nvim_get_hl(0, { name = "Normal", link = false }).bg
    return bg and string.format("#%06x", bg) or "#282828"
  end,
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
    -- Errors stay 10 s instead of 2: vim.notify goes through noice, not
    -- :messages, so a fast fade makes a failure (e.g. "DAP: Error on launch")
    -- look like nothing happened. Older ones: :Noice history / :Noice errors.
    {
      filter = { event = "notify", kind = "error" },
      view = "notify",
      opts = { timeout = 10000 },
    },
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
