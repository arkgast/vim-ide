-- Rustacean.nvim - Modern Rust development plugin
-- Successor to rust-tools.nvim with better rust-analyzer integration

local function rustacean_setup()
  vim.g.rustaceanvim = {
    -- LSP configuration
    server = {
      on_attach = function(client, bufnr)
        local opts = { buffer = bufnr, silent = true }

        -- Rustacean-specific keybindings
        vim.keymap.set("n", "<leader>ra", function()
          vim.cmd.RustLsp("codeAction")
        end, { buffer = bufnr, desc = "Rust code action" })

        vim.keymap.set("n", "<leader>rd", function()
          vim.cmd.RustLsp("debuggables")
        end, { buffer = bufnr, desc = "Rust debuggables" })

        vim.keymap.set("n", "<leader>rr", function()
          vim.cmd.RustLsp("runnables")
        end, { buffer = bufnr, desc = "Rust runnables" })

        vim.keymap.set("n", "<leader>rt", function()
          vim.cmd.RustLsp("testables")
        end, { buffer = bufnr, desc = "Rust testables" })

        vim.keymap.set("n", "<leader>re", function()
          vim.cmd.RustLsp("explainError")
        end, { buffer = bufnr, desc = "Rust explain error" })

        vim.keymap.set("n", "<leader>rc", function()
          vim.cmd.RustLsp("openCargo")
        end, { buffer = bufnr, desc = "Open Cargo.toml" })

        vim.keymap.set("n", "<leader>rp", function()
          vim.cmd.RustLsp("parentModule")
        end, { buffer = bufnr, desc = "Go to parent module" })

        vim.keymap.set("n", "J", function()
          vim.cmd.RustLsp("joinLines")
        end, { buffer = bufnr, desc = "Join lines" })

        vim.keymap.set("n", "<leader>rm", function()
          vim.cmd.RustLsp("expandMacro")
        end, { buffer = bufnr, desc = "Expand macro" })

        vim.keymap.set("n", "<leader>rh", function()
          vim.cmd.RustLsp({ "hover", "actions" })
        end, { buffer = bufnr, desc = "Hover actions" })
      end,

      default_settings = {
        ["rust-analyzer"] = {
          check = {
            command = "clippy",
            extraArgs = { "--all", "--", "-W", "clippy::all" },
          },
          cargo = {
            -- Don't enable all features. Anchor's `idl-build` feature
            -- pulls in IDL-generation code that references bare
            -- `solana_program`; without it as a direct dep (Anchor warns
            -- against adding it) `cargo check --all-features` fails
            -- with E0433. Use defaults instead.
            allFeatures = false,
            loadOutDirsFromCheck = true,
            -- Use a separate target dir so rust-analyzer doesn't fight
            -- `anchor build` / `cargo build-sbf` for cargo's lock.
            targetDir = true,
            buildScripts = {
              enable = true,
            },
          },
          procMacro = {
            enable = true,
            -- Anchor relies on heavy proc-macros (`#[program]`,
            -- `#[derive(Accounts)]`, `declare_id!`); keep enabled.
          },
          files = {
            excludeDirs = {
              ".anchor",
              "target",
              "test-ledger",
              "node_modules",
              "dist",
            },
          },
          diagnostics = {
            enable = true,
            -- Keep experimental off: it false-positives heavily on
            -- macro-expanded code (Anchor's #[derive(Accounts)] /
            -- #[program] produce bogus type-mismatch errors). Real
            -- errors still surface via checkOnSave (clippy).
            experimental = {
              enable = false,
            },
            -- Anchor's #[program] macro expands to paths that reference
            -- `solana_program` via anchor_lang's re-export. RA's name
            -- resolver can't follow the re-export and falsely reports
            -- E0433. cargo check is fine, so silence these IDs.
            disabled = {
              "unresolved-extern-crate",
              "unresolved-macro-call",
            },
          },
          -- Neovim renders code lenses as a virtual line above the item,
          -- which lands between `#[derive(...)]` / `#[test]` and the item.
          -- Use `gi` for implementations and <leader>rr/rt/rd instead.
          lens = {
            enable = false,
          },
          inlayHints = {
            bindingModeHints = {
              enable = false,
            },
            chainingHints = {
              enable = true,
            },
            closingBraceHints = {
              enable = true,
              minLines = 25,
            },
            closureReturnTypeHints = {
              enable = "never",
            },
            lifetimeElisionHints = {
              enable = "never",
              useParameterNames = false,
            },
            maxLength = 25,
            parameterHints = {
              enable = true,
            },
            reborrowHints = {
              enable = "never",
            },
            renderColons = true,
            typeHints = {
              enable = true,
              hideClosureInitialization = false,
              hideNamedConstructor = false,
            },
          },
        },
      },
    },

    -- DAP: no adapter set, so rustaceanvim picks `codelldb` from PATH, else
    -- `lldb-dap` (setup.sh links Xcode's into ~/.local/bin).
    -- The client config is the default minus `console = "integratedTerminal"`,
    -- which rustaceanvim sets for lldb-dap: lldb-dap then starts the program
    -- through a runInTerminal launcher and attaches to it, and that attach
    -- times out here ("Failed to attach to the target process. Timed out
    -- trying to get messages from the runInTerminal launcher"). Launched by
    -- lldb-dap itself, the program's output goes to the dap console instead.
    dap = {
      configuration = function()
        local codelldb = vim.fn.executable("codelldb") == 1
        return {
          name = "Rust debug client",
          type = codelldb and "codelldb" or "lldb",
          request = "launch",
          stopOnEntry = false,
          sourceLanguages = codelldb and { "rust" } or nil,
        }
      end,
    },

    -- Tools configuration
    tools = {
      executor = require("rustaceanvim.executors").termopen, -- Use termopen executor
      reload_workspace_from_cargo_toml = true,
      -- `tools.inlay_hints` and `tools.hover_actions` were dropped in
      -- rustaceanvim v6+; both are silently ignored now. Inlay hints are
      -- native since Neovim 0.10 (rendered from the `inlayHints` settings
      -- above, toggled per-buffer with <leader>Th), and hover actions are
      -- reached through <leader>rh / `:RustLsp hover actions`.
      crate_graph = {
        backend = "x11",
        output = nil,
        full = true,
        enabled_graphviz_backends = {
          "bmp",
          "cgimage",
          "canon",
          "dot",
          "gv",
          "xdot",
          "xdot1.2",
          "xdot1.4",
          "eps",
          "exr",
          "fig",
          "gd",
          "gd2",
          "gif",
          "gtk",
          "ico",
          "cmap",
          "ismap",
          "imap",
          "cmapx",
          "imap_np",
          "cmapx_np",
          "jpg",
          "jpeg",
          "jpe",
          "jp2",
          "json",
          "json0",
          "dot_json",
          "xdot_json",
          "pdf",
          "pic",
          "pct",
          "pict",
          "plain",
          "plain-ext",
          "png",
          "pov",
          "ps",
          "ps2",
          "psd",
          "sgi",
          "svg",
          "svgz",
          "tga",
          "tiff",
          "tif",
          "tk",
          "vml",
          "vmlz",
          "wbmp",
          "webp",
          "xlib",
          "x11",
        },
      },
    },
  }
end

rustacean_setup()
