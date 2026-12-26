-- nvim-treesitter `main` only installs parsers and queries. Highlighting and
-- folds are Neovim's own, indent comes from nvim-treesitter, and each is
-- enabled per buffer in the FileType autocmd below, together with the
-- buffer-local text-object, selection and peek keys.
local ts = require("nvim-treesitter")

-- Shared by highlighting and the fold fallback below.
local max_filesize = 100 * 1024 -- 100 KB
local function is_large_file(buf)
  local ok, stats = pcall(vim.uv.fs_stat, vim.api.nvim_buf_get_name(buf))
  return ok and stats ~= nil and stats.size > max_filesize
end

-- Parsers (async; a no-op for the ones already installed).
ts.install({
  "rust",
  "lua",
  "solidity",
  "javascript",
  "typescript",
  "tsx",
  "go",
  "gomod",
  "gowork",
  "gosum",
  "gotmpl",
  "python",
  "htmldjango",
  "c",
  "cpp",
  "cmake",
  "make",
  "c_sharp",
  "html",
  "css",
  "scss",
  "json",
  "yaml",
  "toml",
  "markdown",
  "markdown_inline",
  "vim",
  "vimdoc",
  "query",
  "bash",
  "regex",
  "gitignore",
  "diff",
})

-- Python indentation is better with Vim's built-in (black style, settings.lua).
local no_ts_indent = { python = true }

require("nvim-treesitter-textobjects").setup({
  select = {
    lookahead = true, -- Automatically jump forward to textobj
    selection_modes = {
      ["@parameter.outer"] = "v", -- charwise
      ["@function.outer"] = "V", -- linewise
      ["@class.outer"] = "V", -- linewise
    },
  },
  move = {
    set_jumps = true, -- Track movements in jumplist
  },
})

local select_objects = {
  { "af", "@function.outer", "Select outer function" },
  { "if", "@function.inner", "Select inner function" },
  { "ac", "@class.outer", "Select outer class" },
  { "ic", "@class.inner", "Select inner class" },
  { "ai", "@conditional.outer", "Select outer conditional" },
  { "ii", "@conditional.inner", "Select inner conditional" },
  { "al", "@loop.outer", "Select outer loop" },
  { "il", "@loop.inner", "Select inner loop" },
  { "aa", "@parameter.outer", "Select outer parameter" },
  { "ia", "@parameter.inner", "Select inner parameter" },
  { "a/", "@comment.outer", "Select outer comment" },
  { "i/", "@comment.inner", "Select inner comment" },
  { "ab", "@block.outer", "Select outer block" },
  { "ib", "@block.inner", "Select inner block" },
  { "aF", "@call.outer", "Select outer call" },
  { "iF", "@call.inner", "Select inner call" },
}

local swaps = {
  { "<leader>sp", "swap_next", "@parameter.inner", "Swap next @parameter.inner" },
  { "<leader>sf", "swap_next", "@function.outer", "Swap next @function.outer" },
  { "<leader>sP", "swap_previous", "@parameter.inner", "Swap previous @parameter.inner" },
  { "<leader>sF", "swap_previous", "@function.outer", "Swap previous @function.outer" },
}

-- { lhs, move function, capture, query group, desc }. `]c`/`[c` are global
-- (diff-mode fallback) and set at the end of this file.
local moves = {
  { "]f", "goto_next_start", "@function.outer", "textobjects", "Next function start" },
  { "]a", "goto_next_start", "@parameter.inner", "textobjects", "Next parameter start" },
  { "]i", "goto_next_start", "@conditional.outer", "textobjects", "Next conditional start" },
  { "]l", "goto_next_start", "@loop.outer", "textobjects", "Next loop start" },
  { "]F", "goto_next_end", "@function.outer", "textobjects", "Next function end" },
  { "]C", "goto_next_end", "@class.outer", "textobjects", "Next class end" },
  { "]A", "goto_next_end", "@parameter.inner", "textobjects", "Next parameter end" },
  { "]I", "goto_next_end", "@conditional.outer", "textobjects", "Next conditional end" },
  { "]L", "goto_next_end", "@loop.outer", "textobjects", "Next loop end" },
  { "[f", "goto_previous_start", "@function.outer", "textobjects", "Previous function start" },
  { "[a", "goto_previous_start", "@parameter.inner", "textobjects", "Previous parameter start" },
  { "[i", "goto_previous_start", "@conditional.outer", "textobjects", "Previous conditional start" },
  { "[l", "goto_previous_start", "@loop.outer", "textobjects", "Previous loop start" },
  { "[F", "goto_previous_end", "@function.outer", "textobjects", "Previous function end" },
  { "[C", "goto_previous_end", "@class.outer", "textobjects", "Previous class end" },
  { "[A", "goto_previous_end", "@parameter.inner", "textobjects", "Previous parameter end" },
  { "[I", "goto_previous_end", "@conditional.outer", "textobjects", "Previous conditional end" },
  { "[L", "goto_previous_end", "@loop.outer", "textobjects", "Previous loop end" },
  { "]s", "goto_next", "@local.scope", "locals", "Next scope" },
  { "[s", "goto_previous", "@local.scope", "locals", "Previous scope" },
}

-- Buffer-local keys, as the old per-buffer modules set them: the selection
-- and peek keys need a parser, the text objects a `textobjects` query.
local function set_keys(buf, lang)
  local function map(mode, lhs, rhs, desc)
    vim.keymap.set(mode, lhs, rhs, { buffer = buf, desc = desc })
  end

  local sel = require("ts_select")
  map("n", "<CR>", sel.init, "Start selecting nodes with treesitter")
  map("x", "<CR>", sel.grow, "Increment selection to named node")
  map("x", "<S-CR>", sel.grow_scope, "Increment selection to surrounding scope")
  map("x", "<BS>", sel.shrink, "Shrink selection to previous named node")

  if not vim.treesitter.query.get(lang, "textobjects") then
    return
  end
  -- Only the objects the language defines (Lua has no `@class`), so `ic`
  -- etc. are not shadowed by a mapping that can never select anything.
  local defined = {}
  for _, capture in ipairs(require("nvim-treesitter-textobjects.shared").available_textobjects(lang, "textobjects")) do
    defined["@" .. capture] = true
  end
  for _, o in ipairs(select_objects) do
    if defined[o[2]] then
      map({ "x", "o" }, o[1], function()
        require("nvim-treesitter-textobjects.select").select_textobject(o[2], "textobjects")
      end, o[3])
    end
  end
  for _, s in ipairs(swaps) do
    map("n", s[1], function()
      require("nvim-treesitter-textobjects.swap")[s[2]](s[3])
    end, s[4])
  end
  for _, m in ipairs(moves) do
    map({ "n", "x", "o" }, m[1], function()
      require("nvim-treesitter-textobjects.move")[m[2]](m[3], m[4])
    end, m[5])
  end
  for _, p in ipairs({
    { "<leader>pf", "@function.outer", "Peek function definition" },
    { "<leader>pc", "@class.outer", "Peek class definition" },
  }) do
    map({ "n", "x" }, p[1], function()
      require("ts_peek").peek(p[2])
    end, p[3])
  end
end

local available ---@type table<string, true>?
local function is_available(lang)
  if not available then
    available = {}
    for _, l in ipairs(ts.get_available()) do
      available[l] = true
    end
  end
  return available[lang] == true
end

-- Start treesitter features in a buffer whose parser is installed.
local function attach(buf, lang)
  if not vim.api.nvim_buf_is_loaded(buf) or not vim.treesitter.language.add(lang) then
    return
  end
  if is_large_file(buf) then
    -- Some of Neovim's own ftplugins (lua, markdown, help, query) start
    -- highlighting themselves; stop it for large files.
    pcall(vim.treesitter.stop, buf)
  else
    pcall(vim.treesitter.start, buf, lang)
  end
  if not no_ts_indent[lang] and vim.treesitter.query.get(lang, "indents") then
    vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
  end
  set_keys(buf, lang)
end

local installing = {} ---@type table<string, integer[]> lang -> waiting buffers

local function on_filetype(buf, ft)
  local lang = vim.treesitter.language.get_lang(ft)
  if not lang then
    return
  end
  if vim.treesitter.language.add(lang) then
    attach(buf, lang)
  elseif installing[lang] then
    table.insert(installing[lang], buf)
  elseif is_available(lang) then
    -- Install missing parsers on first use, then attach to the buffers
    -- that were waiting for it.
    installing[lang] = { buf }
    ts.install(lang):await(function(err)
      vim.schedule(function()
        local waiting = installing[lang]
        installing[lang] = nil
        if err then
          return
        end
        for _, b in ipairs(waiting) do
          if vim.api.nvim_buf_is_valid(b) and vim.treesitter.language.get_lang(vim.bo[b].filetype) == lang then
            attach(b, lang)
            -- the fold fallback chose indent folding while there was no parser
            for _, win in ipairs(vim.fn.win_findbuf(b)) do
              if not is_large_file(b) then
                vim.wo[win][0].foldmethod = "expr"
              end
            end
          end
        end
      end)
    end)
  end
end

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("TSAttach", { clear = true }),
  callback = function(args)
    on_filetype(args.buf, args.match)
  end,
})
-- Buffers opened before this file ran.
for _, buf in ipairs(vim.api.nvim_list_bufs()) do
  if vim.bo[buf].filetype ~= "" then
    on_filetype(buf, vim.bo[buf].filetype)
  end
end

-- Treesitter Context (shows function/class context at top)
require("treesitter-context").setup({
  enable = true,
  max_lines = 3, -- Maximum number of lines to show
  min_window_height = 20,
  line_numbers = true,
  multiline_threshold = 1,
  trim_scope = "outer",
  mode = "cursor",
  separator = nil,
  zindex = 20,
})

-- Auto-tag for HTML/JSX
require("nvim-ts-autotag").setup({
  opts = {
    enable_close = true, -- Auto close tags
    enable_rename = true, -- Auto rename pairs of tags
    enable_close_on_slash = false, -- Auto close on trailing </
  },
  per_filetype = {
    ["html"] = {
      enable_close = true,
    },
    -- autotag ships a rust config (Leptos/Yew `view!`/`html!` macros) that
    -- installs a buffer-local insert `>` map. It always inserts `>`, which
    -- overrides nvim-autopairs' "move past `>`" for generics (`Context<'info>`
    -- would become `Context<'info>>`). Disable it for rust.
    ["rust"] = {
      enable_close = false,
      enable_rename = false,
      enable_close_on_slash = false,
    },
  },
})

-- Folding with Treesitter (built-in foldexpr — Neovim 0.10+)
vim.opt.foldmethod = "expr"
vim.opt.foldexpr = "v:lua.vim.treesitter.foldexpr()"
vim.opt.foldenable = true
vim.opt.foldcolumn = "0"
vim.opt.fillchars:append({ fold = " " })

-- Custom single-cell fold marker for the statuscolumn. Avoids Neovim's
-- depth-digit behavior in `foldcolumn` when nesting exceeds column width.
_G.fold_mark = function()
  local lnum = vim.v.lnum
  if vim.fn.foldclosed(lnum) ~= -1 then
    return "▶"
  end
  if vim.fn.foldlevel(lnum) > vim.fn.foldlevel(lnum - 1) then
    return "▽"
  end
  return " "
end
vim.opt.statuscolumn = "%s%{%v:lua.fold_mark()%}%=%{v:relnum?v:relnum:v:lnum} "

-- Highlight groups that combine semantic fg with Folded bg so the entire
-- folded line shares a uniform background regardless of colorscheme.
local function refresh_fold_hl()
  local folded = vim.api.nvim_get_hl(0, { name = "Folded", link = false })
  local bg = folded.bg
  local map = {
    FoldHeader = "Function",
    FoldDots = "Comment",
    FoldCount = "Number",
  }
  for name, link in pairs(map) do
    local src = vim.api.nvim_get_hl(0, { name = link, link = false })
    vim.api.nvim_set_hl(0, name, { fg = src.fg, bg = bg, bold = src.bold })
  end
end
refresh_fold_hl()
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("FoldHighlights", { clear = true }),
  callback = refresh_fold_hl,
})

-- Custom foldtext: meaningful header (climbs treesitter when foldstart is a
-- bare brace), dot-filled ruler, right-aligned line count. Returns highlight
-- chunks so the header/dots/count get distinct colors.
local fold_anchor_nodes = {
  function_declaration = true,
  function_definition = true,
  function_item = true,
  method_definition = true,
  method_declaration = true,
  class_declaration = true,
  class_definition = true,
  struct_item = true,
  enum_item = true,
  trait_item = true,
  impl_item = true,
  mod_item = true,
  try_statement = true,
  catch_clause = true,
  finally_clause = true,
  if_statement = true,
  for_statement = true,
  while_statement = true,
  do_statement = true,
  match_expression = true,
  match_arm = true,
  arrow_function = true,
  lambda_expression = true,
  interface_declaration = true,
  type_alias_declaration = true,
  variable_declaration = true,
  lexical_declaration = true,
  object = true,
  table_constructor = true,
}

local function is_meaningless(line)
  local s = line:gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then
    return true
  end
  -- bare braces / parens / arrows: `{`, `}`, `})`, `} {`, `} else {`,
  -- `} catch (e) {`, `) {`, `=> {`, etc.
  if s:match("^[%){}%]]+$") then
    return true
  end
  if s:match("^[%){}%]=>%s]*{$") then
    return true
  end
  return false
end

local function resolve_header(foldstart, foldend)
  local raw = vim.fn.getline(foldstart)
  if not is_meaningless(raw) then
    return raw
  end

  -- Try treesitter: find ancestor whose first line is meaningful.
  local ok, node = pcall(vim.treesitter.get_node, {
    pos = { foldstart - 1, 0 },
    ignore_injections = false,
  })
  if ok and node then
    local cur = node
    while cur do
      local srow = cur:start()
      local candidate = vim.fn.getline(srow + 1)
      if fold_anchor_nodes[cur:type()] and not is_meaningless(candidate) then
        return candidate
      end
      cur = cur:parent()
    end
  end

  -- Fallback: scan forward inside the fold for the first meaningful line,
  -- then backward above the fold.
  for lnum = foldstart + 1, foldend do
    local l = vim.fn.getline(lnum)
    if not is_meaningless(l) then
      return l
    end
  end
  for lnum = foldstart - 1, math.max(foldstart - 5, 1), -1 do
    local l = vim.fn.getline(lnum)
    if not is_meaningless(l) then
      return l
    end
  end
  return raw, foldstart
end

local function leading_indent_width(line)
  return vim.fn.strdisplaywidth(line:match("^%s*") or "")
end

local function clean_header(line)
  local s = line:gsub("^%s+", ""):gsub("%s+$", "")
  -- strip trailing open-brace / arrow so the dot ruler starts cleanly
  s = s:gsub("%s*=>%s*{?$", "")
  s = s:gsub("%s*{$", "")
  return s
end

_G.custom_foldtext = function()
  local foldstart = vim.v.foldstart
  local foldend = vim.v.foldend
  local count = foldend - foldstart + 1

  local raw_header = resolve_header(foldstart, foldend)
  local indent_w = leading_indent_width(raw_header)
  local header = clean_header(raw_header)
  if header == "" then
    header = vim.fn.getline(foldstart):gsub("^%s+", "")
    indent_w = 0
  end

  local winid = vim.api.nvim_get_current_win()
  local width = vim.api.nvim_win_get_width(winid)
  local textoff = (vim.fn.getwininfo(winid)[1] or {}).textoff or 0
  local budget = math.max(width - textoff, 20)

  local compact = budget < 60
  local right = compact and string.format(" 󰁂 %d ", count) or string.format(" 󰁂 %d lines ", count)

  local header_w = vim.fn.strdisplaywidth(header)
  local right_w = vim.fn.strdisplaywidth(right)

  -- If indent alone would crowd the budget, drop it.
  if indent_w + header_w + right_w + 4 > budget then
    indent_w = 0
  end

  -- Header truncation if it eats the whole budget
  if indent_w + header_w + right_w + 4 > budget then
    local max_header = budget - indent_w - right_w - 4
    if max_header < 6 then
      header = ""
      header_w = 0
    else
      local truncated = vim.fn.strcharpart(header, 0, max_header - 1)
      header = truncated .. "…"
      header_w = vim.fn.strdisplaywidth(header)
    end
  end

  local fill_w = budget - indent_w - header_w - right_w - 2
  if fill_w < 1 then
    fill_w = 1
  end
  local indent = string.rep(" ", indent_w)
  local dots = " " .. string.rep("·", fill_w) .. " "

  return {
    { indent, "Folded" },
    { header, "FoldHeader" },
    { dots, "FoldDots" },
    { right, "FoldCount" },
  }
end
vim.opt.foldtext = "v:lua.custom_foldtext()"
vim.opt.foldlevel = 99
vim.opt.foldlevelstart = 99
vim.opt.foldnestmax = 10

-- Fallback to indent folding when no treesitter parser is attached,
-- so buffers without a parser still get sensible folds.
vim.api.nvim_create_autocmd({ "FileType" }, {
  group = vim.api.nvim_create_augroup("TSFoldFallback", { clear = true }),
  callback = function(args)
    local ok, parser = pcall(vim.treesitter.get_parser, args.buf)
    if not ok or not parser or is_large_file(args.buf) then
      vim.api.nvim_set_option_value("foldmethod", "indent", { scope = "local" })
    end
  end,
})

-- Class motions `]c`/`[c`: keep Vim's diff-hunk jumps in diff mode.
for _, m in ipairs({
  { "]c", "goto_next_start", "Next class start" },
  { "[c", "goto_previous_start", "Previous class start" },
}) do
  vim.keymap.set({ "n", "x", "o" }, m[1], function()
    if vim.wo.diff then
      vim.cmd.normal({ m[1], bang = true })
    else
      require("nvim-treesitter-textobjects.move")[m[2]]("@class.outer", "textobjects")
    end
  end, { desc = m[3] .. " (diff hunk in diff mode)" })
end
