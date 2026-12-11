local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.loop.fs_stat(lazypath) then
  vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable", -- latest stable release
    lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
  -- theme
  {
    "gruvbox-community/gruvbox",
    config = function()
      vim.cmd([[colorscheme gruvbox]])
    end,
  },
  {
    "nvim-tree/nvim-web-devicons",
    config = function()
      require("nvim-web-devicons").setup({
        default = true,
      })
    end,
  },
  {
    "nvim-lualine/lualine.nvim",
    config = function()
      require("plugins.lualine")
    end,
  },

  -- code completion
  {
    "L3MON4D3/LuaSnip",
    version = "2.*",
    build = "make install_jsregexp",
  },
  {
    "neovim/nvim-lspconfig",
    dependencies = {
      -- rename/move files in nvim-tree -> servers update imports
      -- (workspace/willRenameFiles); loaded first so its capabilities are merged
      {
        "antosha417/nvim-lsp-file-operations",
        dependencies = { "nvim-lua/plenary.nvim", "kyazdani42/nvim-tree.lua" },
        config = function()
          require("lsp-file-operations").setup()
        end,
      },
    },
    config = function()
      require("plugins.nvim-lspconfig")
    end,
  },
  {
    "hrsh7th/nvim-cmp",
    dependencies = {
      "hrsh7th/cmp-nvim-lsp",
      "hrsh7th/cmp-buffer",
      "hrsh7th/cmp-path",
      "hrsh7th/cmp-cmdline",
      "saadparwaiz1/cmp_luasnip",
      "rafamadriz/friendly-snippets",
      "onsails/lspkind.nvim",
      "L3MON4D3/LuaSnip",
    },
    config = function()
      require("plugins.nvim-cmp")
    end,
  },

  -- c/c++
  {
    "p00f/clangd_extensions.nvim",
    config = function()
      require("clangd_extensions").setup({
        inline = true,
        only_current_line = true,
      })
    end,
  },

  {
    "mrcjkb/rustaceanvim",
    version = "^9",
    lazy = false, -- Load at startup for Rust files
    ft = { "rust" },
    config = function()
      require("plugins.rustaceanvim")
    end,
  },

  {
    "saecki/crates.nvim",
    event = { "BufRead Cargo.toml" },
    dependencies = {
      "nvim-lua/plenary.nvim",
    },
    config = function()
      require("plugins.crates")
    end,
  },

  -- autoformat
  {
    "stevearc/conform.nvim",
    config = function()
      require("plugins.conform")
    end,
  },

  -- diagnostics
  {
    "mfussenegger/nvim-lint",
    config = function()
      require("plugins.nvim-lint")
    end,
  },

  {
    "folke/trouble.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      require("plugins.trouble")
    end,
  },

  -- debug
  {
    -- Microsoft's JS debugger, built as a standalone DAP server
    -- (dist/src/dapDebugServer.js) that nvim-dap starts directly.
    -- Releases only: main can break the build.
    "microsoft/vscode-js-debug",
    version = "^1",
    dependencies = { "mfussenegger/nvim-dap" },
    ft = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
    -- A function, not a string: string builds are killed after 120 s.
    -- npm ci keeps package-lock.json untouched (a modified lockfile blocks
    -- updates); Playwright's browsers are only for js-debug's own tests.
    build = function(plugin)
      local opts = { cwd = plugin.dir, env = { PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = "1" } }
      for _, cmd in ipairs({
        { "npm", "ci", "--legacy-peer-deps" },
        { "npx", "gulp", "dapDebugServer" },
      }) do
        local res = vim.system(cmd, opts):wait()
        if res.code ~= 0 then
          error(table.concat(cmd, " ") .. " failed:\n" .. (res.stderr or ""))
        end
      end
    end,
    config = function()
      require("plugins.js-debug")
    end,
  },
  {
    "leoluz/nvim-dap-go",
    dependencies = { "mfussenegger/nvim-dap" },
    ft = "go",
    config = function()
      require("plugins.dap-go")
    end,
  },
  {
    "rcarriga/nvim-dap-ui",
    dependencies = { "mfussenegger/nvim-dap", "nvim-neotest/nvim-nio" },
    config = function()
      require("plugins.nvim-dap-ui")
    end,
  },

  -- emmet
  "mattn/emmet-vim",

  -- treesitter
  {
    "nvim-treesitter/nvim-treesitter",
    -- nvim-treesitter's master branch is frozen and does not support Neovim
    -- 0.12: its predicate/directive handlers were written for the legacy
    -- `all = false` calling convention, where a capture mapped to a single
    -- node. Neovim 0.12 dropped that option, so handlers now receive a list
    -- of nodes per capture and crash on `node:range()` (nil value).
    --
    -- Restore the old semantics for registrations that ask for `all = false`
    -- (core used the last captured node). Runs in `init` so the wrapper is in
    -- place before nvim-treesitter registers its handlers.
    init = function()
      local query = require("vim.treesitter.query")

      -- Core used to hand back the last captured node when `all = false`.
      local function collapse(match)
        local single = {}
        for capture_id, nodes in pairs(match) do
          single[capture_id] = type(nodes) == "table" and nodes[#nodes] or nodes
        end
        return single
      end

      -- Predicate/directive handlers (query_predicates.lua).
      for _, fn_name in ipairs({ "add_predicate", "add_directive" }) do
        local original = query[fn_name]
        query[fn_name] = function(name, handler, opts)
          if type(opts) == "table" and opts.all == false then
            local stripped = {}
            for key, value in pairs(opts) do
              if key ~= "all" then
                stripped[key] = value
              end
            end
            opts = stripped

            local legacy_handler = handler
            handler = function(match, ...)
              return legacy_handler(collapse(match), ...)
            end
          end
          return original(name, handler, opts)
        end
      end

      -- Match iteration (nvim-treesitter/query.lua passes `all = false` too,
      -- which breaks textobjects via tsrange.TSRange.from_nodes). Query is a
      -- local class in Neovim's runtime, so reach it through a parsed query.
      local ok, probe = pcall(query.parse, "lua", "(comment) @comment")
      local Query = ok and probe and getmetatable(probe) or nil
      if Query and Query.iter_matches then
        local original_iter_matches = Query.iter_matches
        Query.iter_matches = function(self, node, source, start, stop, opts)
          local iter = original_iter_matches(self, node, source, start, stop, opts)
          if type(opts) ~= "table" or opts.all ~= false then
            return iter
          end
          return function()
            local pattern, match, metadata, tree = iter()
            if not match then
              return pattern, match, metadata, tree
            end
            return pattern, collapse(match), metadata, tree
          end
        end
      end
    end,
    build = function()
      require("nvim-treesitter.install").update({ with_sync = true })
    end,
    dependencies = {
      "nvim-treesitter/nvim-treesitter-textobjects",
      "nvim-treesitter/nvim-treesitter-context",
      {
        "HiPhish/rainbow-delimiters.nvim",
        config = function()
          require("plugins.rainbow-delimiters")
        end,
      },
      "windwp/nvim-ts-autotag",
    },
    config = function()
      require("plugins.treesitter")
    end,
  },

  -- fuzzy finder
  {
    "nvim-telescope/telescope.nvim",
    tag = "0.1.8",
    dependencies = {
      "nvim-lua/plenary.nvim",
      -- vim.ui.select as a Telescope picker (dap configs, code actions, ...)
      "nvim-telescope/telescope-ui-select.nvim",
    },
    config = function()
      require("plugins.telescope")
    end,
  },
  {
    "nvim-telescope/telescope-fzf-native.nvim",
    build = "make",
  },

  -- nvim-tree
  {
    "kyazdani42/nvim-tree.lua",
    dependencies = {
      "nvim-tree/nvim-web-devicons",
    },
    config = function()
      require("plugins.nvim-tree")
    end,
  },

  -- startup screen
  {
    "goolord/alpha-nvim",
    config = function()
      require("plugins.alpha")
    end,
  },

  -- git
  "tpope/vim-fugitive",

  {
    "lewis6991/gitsigns.nvim",
    config = function()
      require("plugins.gitsigns")
    end,
  },

  -- utils
  {
    "folke/zen-mode.nvim",
    cmd = "ZenMode",
    keys = { { "<leader>m", ":ZenMode<CR>", desc = "Zen Mode" } },
    config = function()
      require("zen-mode").setup({
        plugins = {
          -- `enabled = true` means zen-mode hides gitsigns while active
          gitsigns = { enabled = true },
        },
      })
    end,
  },

  {
    "lewis6991/impatient.nvim",
    config = function()
      require("impatient").enable_profile()
    end,
  },

  -- ai
  {
    "yetone/avante.nvim",
    build = "make",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "MunifTanjim/nui.nvim",
    },
    config = function()
      require("plugins.avante")
    end,
  },

  -- editing
  {
    "numToStr/Comment.nvim",
    dependencies = { "JoosepAlviste/nvim-ts-context-commentstring" },
    config = function()
      require("Comment").setup({
        pre_hook = require("ts_context_commentstring.integrations.comment_nvim").create_pre_hook(),
      })
    end,
  },

  "simnalamburt/vim-mundo",

  "chaoren/vim-wordmotion",

  {
    "tpope/vim-surround",
    dependencies = {
      "tpope/vim-repeat",
    },
  },

  {
    "windwp/nvim-autopairs",
    config = function()
      require("plugins.nvim-autopairs")
    end,
  },

  -- tmux
  {
    "christoomey/vim-tmux-navigator",
    init = function()
      -- mappings live in keybindings.lua (zen-mode aware); the plugin's
      -- defaults would load later and overwrite them
      vim.g.tmux_navigator_no_mappings = 1
    end,
  },

  -- discoverability
  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    config = function()
      require("plugins.which-key")
    end,
  },

  -- motion
  {
    "folke/flash.nvim",
    event = "VeryLazy",
    config = function()
      require("plugins.flash")
    end,
    keys = {
      {
        "s",
        mode = { "n", "x", "o" },
        function()
          require("flash").jump()
        end,
        desc = "Flash jump",
      },
      {
        "S",
        mode = { "n", "x", "o" },
        function()
          require("flash").treesitter()
        end,
        desc = "Flash treesitter",
      },
      {
        "r",
        mode = "o",
        function()
          require("flash").remote()
        end,
        desc = "Remote flash",
      },
    },
  },

  -- file pinning
  {
    "ThePrimeagen/harpoon",
    branch = "harpoon2",
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      require("plugins.harpoon")
    end,
  },

  -- todos
  {
    "folke/todo-comments.nvim",
    event = { "BufReadPost", "BufNewFile" },
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      require("plugins.todo-comments")
    end,
  },

  -- ui: cmdline / notifications
  {
    "folke/noice.nvim",
    event = "VeryLazy",
    dependencies = {
      "MunifTanjim/nui.nvim",
      "rcarriga/nvim-notify",
    },
    config = function()
      require("plugins.noice")
    end,
  },

  -- indent guides
  {
    "lukas-reineke/indent-blankline.nvim",
    main = "ibl",
    event = { "BufReadPost", "BufNewFile" },
    config = function()
      require("plugins.indent-blankline")
    end,
  },

  -- buffer-as-directory file editing
  {
    "stevearc/oil.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    cmd = "Oil",
    keys = { { "<leader>-", desc = "Open parent dir (oil)" } },
    config = function()
      require("plugins.oil")
    end,
  },

  -- testing
  {
    "nvim-neotest/neotest",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-treesitter/nvim-treesitter",
      "nvim-neotest/nvim-nio",
      "nvim-neotest/neotest-jest",
      "marilari88/neotest-vitest",
      "nvim-neotest/neotest-plenary",
      -- Go: runs tests through gotestsum (also installed by setup.sh; the
      -- build hook keeps it current on plugin updates); DAP strategy uses
      -- nvim-dap-go.
      -- Pinned to v1: v2 needs the Go parser from nvim-treesitter's `main`
      -- branch and its queries fail to parse against our frozen `master`
      -- parser (no tests discovered). Lift the pin after moving to `main`.
      {
        "fredrikaverpil/neotest-golang",
        version = "^1",
        dependencies = { "leoluz/nvim-dap-go" },
        build = function()
          vim.system({ "go", "install", "gotest.tools/gotestsum@latest" }):wait()
        end,
      },
    },
    keys = { { "<leader>t", desc = "Test" } },
    config = function()
      require("plugins.neotest")
    end,
  },

  -- git UX
  {
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory" },
    keys = {
      { "<leader>gd", desc = "Diffview open" },
      { "<leader>gD", desc = "Diffview close" },
      { "<leader>gh", desc = "File history" },
      { "<leader>gH", desc = "Repo history" },
    },
    config = function()
      require("plugins.diffview")
    end,
  },
  {
    "NeogitOrg/neogit",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "sindrets/diffview.nvim",
      "nvim-telescope/telescope.nvim",
    },
    cmd = "Neogit",
    keys = { { "<leader>gg", desc = "Neogit" } },
    config = function()
      require("plugins.neogit")
    end,
  },

  -- refactoring
  {
    "ThePrimeagen/refactoring.nvim",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-treesitter/nvim-treesitter",
      "lewis6991/async.nvim",
    },
    keys = { { "<leader>R", desc = "Refactor", mode = { "n", "x" } } },
    config = function()
      require("plugins.refactoring")
    end,
  },

  -- color preview
  {
    "brenoprata10/nvim-highlight-colors",
    event = { "BufReadPost", "BufNewFile" },
    config = function()
      require("plugins.colors")
    end,
  },

  -- jsx/js QoL
  {
    "JoosepAlviste/nvim-ts-context-commentstring",
    lazy = true,
  },
  {
    "axelvc/template-string.nvim",
    ft = { "javascript", "typescript", "javascriptreact", "typescriptreact", "vue", "svelte" },
    config = function()
      require("plugins.jsx-tools")
    end,
  },

  -- project find/replace
  {
    "MagicDuck/grug-far.nvim",
    cmd = "GrugFar",
    keys = {
      { "<leader>fR", desc = "Find/replace (grug-far)" },
      { "<leader>fr", desc = "Find/replace word", mode = { "n", "v" } },
    },
    config = function()
      require("plugins.grug-far")
    end,
  },

  -- markdown
  {
    "dhruvasagar/vim-table-mode",
    ft = "markdown",
    -- before the plugin loads, or its global <leader>t* maps (tt = Tableize,
    -- tm = toggle) win over the test keys; ours are in vim-table-mode.lua
    init = function()
      vim.g.table_mode_corner = "|"
      vim.g.table_mode_disable_mappings = 1
      vim.g.table_mode_disable_tableize_mappings = 1
    end,
    cmd = { "TableModeToggle", "TableModeRealign", "Tableize" },
    config = function()
      require("plugins.vim-table-mode")
    end,
  },
  {
    "MeanderingProgrammer/render-markdown.nvim",
    ft = { "markdown", "Avante" },
    dependencies = {
      "nvim-treesitter/nvim-treesitter",
      "nvim-tree/nvim-web-devicons",
    },
    config = function()
      require("plugins.render-markdown")
    end,
  },

  -- symbol outline
  {
    "stevearc/aerial.nvim",
    cmd = { "AerialToggle", "AerialOpen", "AerialNext", "AerialPrev" },
    keys = { { "<leader>To", desc = "Toggle outline (aerial)" } },
    dependencies = {
      "nvim-treesitter/nvim-treesitter",
      "nvim-tree/nvim-web-devicons",
    },
    config = function()
      require("plugins.aerial")
    end,
  },
})
