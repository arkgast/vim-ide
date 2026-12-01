local luasnip = require("luasnip")
local cmp = require("cmp")
local lspkind = require("lspkind")

-- Leave a snippet once the cursor moves outside it; otherwise an unfinished
-- snippet (e.g. ts_ls function-call placeholders) stays active and <Tab>
-- anywhere in the buffer jumps back into it instead of indenting.
luasnip.config.setup({
  region_check_events = "CursorMoved,CursorHold,InsertEnter",
  delete_check_events = "TextChanged,InsertLeave",
})

require("luasnip.loaders.from_vscode").lazy_load()

local function next_item(fallback)
  if cmp.visible() then
    cmp.select_next_item()
  elseif luasnip.expand_or_locally_jumpable() then
    luasnip.expand_or_jump()
  else
    fallback()
  end
end

local function prev_item(fallback)
  if cmp.visible() then
    cmp.select_prev_item()
  elseif luasnip.locally_jumpable(-1) then
    luasnip.jump(-1)
  else
    fallback()
  end
end

-- <CR> only confirms an item you explicitly selected (<Tab>/<C-j>); with
-- nothing selected it closes the menu and falls through to a normal newline
-- (via nvim-autopairs' <CR> handling).
local function confirm_option(fallback)
  local selected_entry = cmp.visible() and cmp.get_selected_entry()
  if not selected_entry then
    return fallback()
  end
  if selected_entry.source.name == "luasnip" then
    luasnip.expand_or_jump()
  else
    cmp.confirm({ select = false })
  end
end

cmp.setup({
  -- Don't auto-select LSP "preselect" items, so <CR> never confirms
  -- something you didn't pick.
  preselect = cmp.PreselectMode.None,
  mapping = cmp.mapping.preset.insert({
    ["<Tab>"] = cmp.mapping(next_item, { "i", "s" }),
    ["<C-j>"] = cmp.mapping(next_item, { "i", "s" }),
    ["<S-Tab>"] = cmp.mapping(prev_item, { "i", "s" }),
    ["<C-k>"] = cmp.mapping(prev_item, { "i", "s" }),
    ["<CR>"] = cmp.mapping(confirm_option, { "i", "s" }),
    ["<C-b>"] = cmp.mapping.scroll_docs(-4),
    ["<C-f>"] = cmp.mapping.scroll_docs(4),
    ["<C-Space>"] = cmp.mapping.complete(),
    ["<C-e>"] = cmp.mapping.abort(),
  }),
  formatting = {
    format = lspkind.cmp_format({
      mode = "symbol_text",
      maxwidth = 50,
      ellipsis_char = "...",
    }),
  },
  snippet = {
    expand = function(args)
      luasnip.lsp_expand(args.body)
    end,
  },
  sources = cmp.config.sources({
    { name = "nvim_lsp", max_item_count = 10 },
    { name = "luasnip", max_item_count = 10 },
    { name = "buffer", max_item_count = 5 },
    { name = "path", max_item_count = 5 },
  }),
  window = {
    completion = cmp.config.window.bordered(),
    documentation = cmp.config.window.bordered(),
  },
  experimental = {
    ghost_text = true,
  },
})

-- ts_ls decides whether to turn a function completion into a call snippet
-- (completeFunctionCalls) via quickinfo on the half-typed word, which returns
-- nothing inside `import { fo| }`, so it inserts `import { foo(a, b) }`.
-- Undo the call part right after confirming inside an import/export list.
local import_context = require("import_context")
local Kind = cmp.lsp.CompletionItemKind
cmp.event:on("confirm_done", function(evt)
  local item = evt.entry:get_completion_item()
  if evt.entry.source.name ~= "nvim_lsp" or (item.kind ~= Kind.Function and item.kind ~= Kind.Method) then
    return
  end
  if not import_context.in_import() then
    return
  end
  vim.schedule(function()
    local row, col = unpack(vim.api.nvim_win_get_cursor(0))
    local line = vim.api.nvim_get_current_line()
    -- Find the `(...)` that contains or ends at the cursor.
    local init = 1
    while true do
      local s, e = line:find("%b()", init)
      if not s then
        return
      end
      if s <= col + 1 and e >= col then
        pcall(luasnip.unlink_current)
        vim.api.nvim_buf_set_text(0, row - 1, s - 1, row - 1, e, {})
        local mode = vim.api.nvim_get_mode().mode
        if mode ~= "i" then
          -- a placeholder was selected (select mode): back to insert mode
          vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
          vim.api.nvim_win_set_cursor(0, { row, s - 1 })
          vim.cmd("startinsert")
        else
          vim.api.nvim_win_set_cursor(0, { row, s - 1 })
        end
        return
      end
      init = e + 1
    end
  end)
end)

cmp.setup.cmdline(":", {
  mapping = cmp.mapping.preset.cmdline(),
  sources = cmp.config.sources({
    { name = "path" },
    { name = "cmdline" },
  }),
})

cmp.setup.cmdline("/", {
  mapping = cmp.mapping.preset.cmdline(),
  sources = cmp.config.sources({
    { name = "buffer" },
  }),
})
