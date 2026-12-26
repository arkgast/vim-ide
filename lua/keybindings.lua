local map = vim.keymap.set
local dgs = vim.diagnostic

local opts = { noremap = true, silent = true }

-- opts plus a description, which which-key shows
local function o(desc)
  return vim.tbl_extend("force", opts, { desc = desc })
end

map("i", "jk", "<ESC>", { noremap = true })
map("n", ";", ":", { noremap = true })
map("v", ";", ":", { noremap = true })

map("n", "<Leader>w", ":write<CR>", { noremap = true, desc = "Write" })
map("n", "<Leader>q", ":quit<CR>", { noremap = true, desc = "Quit" })

map("n", "<C-s>", "<C-w>vnew", opts)
map("n", "<C-t>", ":tabnew<CR>", opts)
map("n", "tt", ":tabnext<CR>", opts)
map("n", "tT", ":tabprevious<CR>", opts)

-- move between buffers
-- In zen mode, `wincmd` (run by TmuxNavigate*) would leave the zen float and
-- zen-mode closes on WinEnter, so jump straight to the tmux pane instead.
local function navigate(cmd, tmux_dir)
  return function()
    local ok, zen = pcall(require, "zen-mode.view")
    if ok and zen.is_open() then
      if vim.env.TMUX then
        vim.fn.system({ "tmux", "select-pane", tmux_dir })
      end
      return
    end
    vim.cmd(cmd)
  end
end
map("n", "<C-h>", navigate("TmuxNavigateLeft", "-L"), opts)
map("n", "<C-j>", navigate("TmuxNavigateDown", "-D"), opts)
map("n", "<C-k>", navigate("TmuxNavigateUp", "-U"), opts)
map("n", "<C-l>", navigate("TmuxNavigateRight", "-R"), opts)
map("n", "<C-\\>", navigate("TmuxNavigatePrevious", "-l"), opts)

-- git (<leader>g is a prefix only; <leader>d belongs to the debugger).
-- In diff windows use the builtins: dp (put), do (get); in a 3-way
-- :Gvdiffsplit! merge, fugitive's d2o / d3o take ours / theirs.
map("n", "<leader>gs", ":Git<CR>", { noremap = true, silent = true, desc = "Git status (fugitive)" })
map("n", "<leader>gv", ":Gvdiffsplit<CR>", { noremap = true, silent = true, desc = "Git diff split (fugitive)" })

-- diagnostics
map("n", "<leader>e", dgs.open_float, o("Diagnostic float"))
map("n", "<leader>l", dgs.setloclist, o("Diagnostics to loclist"))
map("n", "[d", dgs.goto_prev, o("Previous diagnostic"))
map("n", "]d", dgs.goto_next, o("Next diagnostic"))

-- mundo
map("n", "<leader>u", ":MundoToggle<CR>", o("Undo tree (Mundo)"))

-- zen-mode
map("n", "<leader>m", ":ZenMode<CR>", o("Zen mode"))

-- telescope
map("n", "<C-p>", ":Telescope fd<CR>", o("Find file"))
map("n", "<C-f>", ":Telescope live_grep<CR>", o("Live grep"))
-- No <C-r> mapping: that is Vim's redo. References: gr (LSP), gR (Trouble).

-- session manager (uppercase S to avoid clash with treesitter swap mappings on <leader>s)
map("n", "<leader>Sl", ":SessionManager load_last_session<CR>", o("Load last session"))
map("n", "<leader>Ss", ":SessionManager save_current_session<CR>", o("Save session"))
map("n", "<leader>Sd", ":SessionManager delete_session<CR>", o("Delete session"))

-- nvim-tree
map("n", "<C-n>", ":NvimTreeToggle<CR>", o("Toggle file tree"))
map("n", "<leader>n", ":NvimTreeFindFile<CR>", o("Reveal file in tree"))

-- gitsigns
map("n", "<leader>hs", ":Gitsigns stage_hunk<CR>", o("Stage hunk"))
map("n", "<leader>hS", ":Gitsigns stage_buffer<CR>", o("Stage buffer"))
map("n", "<leader>hu", ":Gitsigns undo_stage_hunk<CR>", o("Undo stage hunk"))
map("n", "<leader>hR", ":Gitsigns reset_hunk<CR>", o("Reset hunk"))
map("n", "<leader>hn", ":Gitsigns next_hunk<CR>", o("Next hunk"))
map("n", "<leader>hN", ":Gitsigns prev_hunk<CR>", o("Previous hunk"))
map("n", "<leader>hp", ":Gitsigns preview_hunk<CR>", o("Preview hunk"))
map("n", "<leader>hi", ":Gitsigns preview_hunk_inline<CR>", o("Preview hunk inline"))
map("n", "<leader>hr", ":Gitsigns refresh<CR>", o("Refresh gitsigns"))
