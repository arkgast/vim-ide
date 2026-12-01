local npairs = require("nvim-autopairs")
local Rule = require("nvim-autopairs.rule")
local cond = require("nvim-autopairs.conds")

-- ts_config lists replace the plugin defaults (not merged). The node under
-- the cursor inside a string is the child (`string_fragment` for ecma,
-- `string_content` for lua), so list those too.
local ecma_nodes = { "string", "string_fragment", "template_string", "comment" }
npairs.setup({
  check_ts = true,
  -- Default `true` makes `"|"` pair brackets via a cond that short-circuits
  -- before the treesitter string/comment check, so ts_config would be ignored.
  enable_bracket_in_quote = false,
  ts_config = {
    lua = { "string", "source", "string_content" },
    javascript = ecma_nodes,
    typescript = ecma_nodes,
    javascriptreact = ecma_nodes,
    typescriptreact = ecma_nodes,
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

-- rust: <> generics (Vec<T>, Context<'info>, Vec::<u8>, impl<T>, fn f<T>)
-- Pair only when the char *immediately* before `<` is an identifier char or
-- `:` (turbofish). `if a < b` has a space before `<`, so it stays a plain
-- comparison. Skip strings/comments. Typing `>` before an auto-inserted `>`
-- moves over it instead of inserting a second one.
-- NOTE: autopairs stops at the first with_pair cond that returns non-nil, so
-- both checks live in a single function.
local after_ident = cond.before_regex("[%w_:]", 1)
local skip_nodes = {
  string_literal = true, raw_string_literal = true,
  line_comment = true, block_comment = true,
}
-- Look at the char *before* the cursor: at end of line the node under the
-- cursor is the parent block, not the comment/string we are typing in.
local function in_str_or_comment()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  if col == 0 then return false end
  local ok, node = pcall(vim.treesitter.get_node, { pos = { row - 1, col - 1 } })
  while ok and node do
    if skip_nodes[node:type()] then return true end
    node = node:parent()
  end
  return false
end
npairs.add_rules({
  Rule("<", ">", { "rust" })
    :with_pair(function(opts)
      return after_ident(opts) and not in_str_or_comment()
    end)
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
  local import_context = require("import_context")
  local add_parens = cmp_autopairs.on_confirm_done()
  cmp.event:on("confirm_done", function(evt)
    -- `import { fn }` / `export { fn }` take names, not calls
    if not import_context.in_import() then
      add_parens(evt)
    end
  end)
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

-- Typing the closing bracket in front of ` )`, ` ]`, ` }` moves past the
-- space and bracket instead of inserting another one. Covers both the space
-- pair above and LSP edits like ts_ls's `import { name| } from "./mod"`,
-- which would otherwise become `import { name } }`.
-- (nvim-autopairs wiki: "Add spaces between parentheses")
for _, bracket in ipairs({ { "(", ")" }, { "[", "]" }, { "{", "}" } }) do
  npairs.add_rule(
    Rule(bracket[1] .. " ", " " .. bracket[2])
      :with_pair(cond.none())
      :with_move(function(opts)
        return opts.char == bracket[2]
      end)
      :with_del(cond.none())
      :use_key(bracket[2])
  )
end
