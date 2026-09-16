local npairs = require("nvim-autopairs")
local Rule = require("nvim-autopairs.rule")
local cond = require("nvim-autopairs.conds")

npairs.setup({
  check_ts = true,
  ts_config = {
    lua = { "string" },
    javascript = { "template_string" },
    typescript = { "template_string" },
  },
  disable_filetype = { "TelescopePrompt", "alpha", "vim" },
  fast_wrap = {
    map = "<M-e>",
    chars = { "{", "[", "(", '"', "'", "`" },
    pattern = [=[[%'%"%>%]%)%}%,]]=],
    end_key = "$",
    keys = "qwertyuiopzxcvbnmasdfghjkl",
    manual_position = true,
    highlight = "Search",
  },
})

-- rust: <> generics
npairs.add_rules({
  Rule("<", ">", { "rust" })
    :with_pair(cond.before_regex("[%w_:]", 3))
    :with_move(function(opts) return opts.char == ">" end),
})

-- rust: don't pair single quote (lifetimes 'a, 'static, 'info)
local single_quote = npairs.get_rules("'")
if single_quote and single_quote[1] then
  single_quote[1].not_filetypes = single_quote[1].not_filetypes or {}
  table.insert(single_quote[1].not_filetypes, "rust")
end

-- lua: [[ ]] multi-line strings
npairs.add_rule(Rule("[[", "]]", "lua"))

-- ts/js: ${ } in template literals
npairs.add_rule(
  Rule("${", "}", { "typescript", "typescriptreact", "javascript", "javascriptreact" })
    :with_pair(cond.is_inside_quote())
)

-- cmp integration: auto-add () after function/method completions
local ok, cmp = pcall(require, "cmp")
if ok then
  local cmp_autopairs = require("nvim-autopairs.completion.cmp")
  cmp.event:on("confirm_done", cmp_autopairs.on_confirm_done())
end

-- space-in-brackets: ( | ) on <space>, backspace removes both
npairs.add_rules({
  Rule(" ", " ")
    :with_pair(function(opts)
      local pair = opts.line:sub(opts.col - 1, opts.col)
      return vim.tbl_contains({ "()", "[]", "{}", "<>" }, pair)
    end)
    :with_move(cond.none())
    :with_cr(cond.none())
    :with_del(function(opts)
      local col = vim.api.nvim_win_get_cursor(0)[2]
      local context = opts.line:sub(col - 1, col + 2)
      return vim.tbl_contains({ "(  )", "[  ]", "{  }", "<  >" }, context)
    end),
})
