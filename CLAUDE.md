# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

This is a personal Neovim configuration written in Lua, using lazy.nvim as the plugin manager. The setup is designed as a full-featured IDE with support for multiple programming languages including TypeScript/JavaScript, Rust, Go, Python, Solidity, C/C++, C#, and Lua.

**Note**: This configuration needs Neovim 0.12+ (nvim-treesitter's `main` branch requires it) and uses the `vim.lsp.config` API instead of the deprecated `require('lspconfig')` framework.

## Architecture

The configuration follows a modular structure:

- **init.lua**: Entry point that requires settings, keybindings, and plugins
- **lua/settings.lua**: Editor options, autocmds, and global settings
- **lua/keybindings.lua**: All keybindings and mappings
- **lua/plugins.lua**: Plugin declarations using lazy.nvim
- **lua/plugins/**: Individual plugin configurations, plus helper modules loaded from `init.lua`: `anchor.lua`, `foundry.lua`, `cmake-docs.lua`, `build.lua` (build/run)
- **lua/executables.lua**: finds built Mach-O/ELF executables under a project (used by `dap-cpp.lua` and `build.lua`)

### Plugin Management

The codebase uses lazy.nvim for plugin management. Plugins are declared in `lua/plugins.lua` with their configurations in `lua/plugins/*.lua` files. lazy.nvim automatically bootstraps itself on first run.

`lua/plugins.lua` holds only the spec: the plugin, its dependencies, version pins, lazy-loading triggers (`ft`, `event`, `cmd`, `keys` with a `desc`) and one-liners. `setup()` calls, keymaps and longer build or `init` code go in `lua/plugins/<name>.lua`, which the spec requires (e.g. `build` → `plugins/js-debug-build.lua`). A Vim plugin's `vim.g` options go in the spec's `init`: `config` runs after the plugin has loaded, too late for options read at load time (vim-table-mode's map-disabling options are an example).

### Language Server Configuration

LSP setup is centralized in `lua/plugins/nvim-lspconfig.lua` using the new Neovim 0.11+ `vim.lsp.config` API. Key patterns:

- **New API**: Uses `vim.lsp.config.server_name = {}` instead of `require('lspconfig').server_name.setup({})`
- **Root markers**: Uses `root_markers` array with `.git` as fallback for better project detection. No dependency on `lspconfig.util` — root resolution uses built-in `vim.fs.root` when a function form is required.
- **Workspace required**: Most servers set `workspace_required = true` so they don't attach to single files outside a project root.
- **Multi-runtime JavaScript/TypeScript**: Disambiguates via root detection:
  - `ts_ls` / `tsgo`: share a `root_dir` (`ts_root_dir(server)`) that resolves `package.json` / `tsconfig.json` / `jsconfig.json` / `.git`, then claims the project only if it is assigned to that server. One TS server per project:
    - `vim.g.ts_server = "auto"` (default): `tsgo` when the project's own `node_modules/typescript` is v7+ (TS 7 ships no tsserver) or it has a local `tsgo`; otherwise `ts_ls`. Falls back to `ts_ls` with a warning if no tsgo binary is found.
    - `:TsServer [auto|ts_ls|tsgo]` switches and restarts the servers.
    - tsgo cmd: project `node_modules/.bin/tsgo`, else the project's TS 7 `tsc --lsp --stdio`, else global `tsgo` (`@typescript/native-preview`).
  - `eslint`: vscode-eslint-language-server; defaults (cmd, root detection on eslint config files, `:LspEslintFixAll`) come from nvim-lspconfig's `lsp/eslint.lua`. `format = false` so it never formats.
- **Custom commands**: a single global `:OrganizeImports` command dispatches on filetype for TypeScript, Go, Python and C/C++ (TS: ts_ls private command; tsgo/gopls via `source.organizeImports` code action; Python: ruff CLI via conform; C/C++: clangd's include quick fixes; see Organize Imports). Server configs carry no `commands` table: in `vim.lsp.config` that field only handles server-issued commands
- **File renames update imports**: nvim-lsp-file-operations (a dependency of nvim-lspconfig) sends `workspace/willRenameFiles` when renaming in nvim-tree; its capabilities are merged into `capabilities`
- **Python**: Pyright roots on `manage.py`/`pyproject.toml`/etc.; `before_init` points `python.pythonPath` at the project's `.venv`/`venv` (else `$VIRTUAL_ENV`) so Django and other deps resolve without activating the venv. `ruff` LSP adds lint diagnostics and fixes. `lua/python_venv.lua` is the shared lookup: the project venv's copy of python/ruff/black wins over the global one (pyright, ruff LSP, conform black and `ruff_imports`)
- **Rust**: rust-analyzer is configured by rustaceanvim, not here (see Rust Development)
- **Go**: Extended filetypes to include `gomod`, `gowork`, `gotmpl`; `gofumpt = true` and staticcheck enabled (see Go Development)
- **Solidity**: Configured for both Hardhat and Foundry projects
- **C/C++**: clangd roots on `compile_commands.json`, `compile_flags.txt`, `.clangd`, `.git`, then `CMakeLists.txt` / `Makefile` / `meson.build` (priority order, so a project without git still gets clangd; see C / C++ Development). clangd takes no LSP `settings`: its options live in the project's `.clangd`
- **CMake**: `neocmake` (neocmakelsp) for `CMakeLists.txt` / `*.cmake`; offline reference from cmake-docs in `lua/plugins/cmake-docs.lua` (see C / C++ Development)
- **Server activation**: All servers are enabled via `vim.lsp.enable()` call at the end of the file
- **Inlay Hints**: Configured for all supported language servers (TypeScript, Go, Python, C/C++, Lua) with automatic enabling on LspAttach
- **Codelens**: Configured for Go and Lua language servers enabled via `vim.lsp.codelens.enable()` (auto-refreshed by Neovim)

### Formatting & Linting

- **Formatting**: Handled by conform.nvim (`lua/plugins/conform.lua`) with format-on-save and format-after-save for slow formatters. Python uses `black` (the project venv's black if present, else the global one; see `lua/python_venv.lua`), Django templates (`htmldjango`) use `djlint`, TypeScript/TSX uses `prettierd` (falling back to `prettier`), Go runs `goimports` then `gofumpt` (same style as gopls' `gofumpt = true`), C/C++/Objective-C/CUDA use `clang-format` (project `.clang-format`, sorts includes), Solidity uses `forge fmt`, Nginx uses `nginxfmt` (installed via `pip3 install nginxfmt` in setup.sh).
- **Linting**: JS/TS linting comes from language servers — ESLint via the `eslint` LSP. Python linting comes from the `ruff` LSP (`ruff server`, hover disabled so pyright owns it). nvim-lint (`lua/plugins/nvim-lint.lua`) holds no JS/TS or Python linters. Rust's clippy runs inside rust-analyzer and clang-tidy inside clangd, so neither is in nvim-lint. nvim-lint runs `luacheck` (Lua), `golangcilint` (Go) and `solhint` (Solidity; only projects with a `.solhint.json`, run from the project root via `cwd_markers`) on BufReadPost/BufWritePost/InsertLeave, and only linters whose executable is installed. `.luacheckrc` sets `std = "luajit"` and the `vim` global for this repo. luacheck comes from Homebrew (`brew install luacheck`); a `luarocks install` builds it for brew's Lua 5.5, where luacheck 1.2.0 crashes.
- **Completion (nvim-cmp)**: `<CR>` only confirms an explicitly selected item (`select = false`, `preselect = None`); Tab/S-Tab jump only within the current snippet (`locally_jumpable`). ts_ls/tsgo use `completeFunctionCalls`. `lua/import_context.lua` detects import/export specifier lists: there, cmp_autopairs adds no `()` and a call snippet inserted by the server is stripped back to the bare name.

### Key Features

- **Treesitter**: nvim-treesitter on its `main` branch (`lua/plugins/treesitter.lua`), which only installs parsers and queries (into `~/.local/share/nvim/site`; needs `tree-sitter-cli` from Homebrew, see setup.sh). A `FileType` autocmd turns the features on per buffer: Neovim's highlighting (`vim.treesitter.start`), nvim-treesitter's `indentexpr` (not for Python), and the buffer-local keys below. Parsers in the list are installed at startup; any other language nvim-treesitter supports is installed the first time a file of that type is opened (the old `auto_install`). `jsonc` uses the `json` parser; `tmux` has no parser on `main` and uses Vim syntax.
  - Advanced text objects (select, swap, move functions/classes/parameters/etc.) via nvim-treesitter-textobjects `main`; keys are mapped by hand per buffer, select keys only for the objects the language's `textobjects` query defines
  - Incremental selection on Neovim's builtin `vim.treesitter.select()` (`lua/ts_select.lua`; `main` dropped the module)
  - Peek definition in a float (`lua/ts_peek.lua`): LSP definition widened to the enclosing textobject (textobjects `main` removed `lsp_interop`)
  - Context awareness (shows current function/class at top of window)
  - Rainbow delimiters for nested code visualization
  - Auto-tagging for HTML/JSX files
  - Treesitter-based folding (files >100 KB skip highlighting, which is also stopped where Neovim's own ftplugin started it (lua, markdown, help, query), and use `indent` folding instead of the treesitter foldexpr)
  - nvim-autopairs (`check_ts`): brackets/quotes are not auto-paired inside strings, template literals (outside `${}`) or comments; `enable_bracket_in_quote = false` is required for this, otherwise the plugin pairs brackets inside `"|"` before the treesitter check runs
- **Debugging**: DAP setup with vscode-js-debug for JavaScript/TypeScript, nvim-dap-go (Delve) for Go, lldb-dap for C/C++ (`lua/plugins/dap-cpp.lua`), nvim-dap-python (debugpy) for Python, osv for Lua (`lua/plugins/dap-lua.lua`) and rustaceanvim (lldb-dap) for Rust. Solidity has no DAP adapter: `<leader>dt` opens Foundry's own debugger (`lua/plugins/foundry.lua`)
- **Git**: Integration via vim-fugitive and gitsigns with extensive keybindings for staging, diffing, and hunk navigation
- **File Navigation**: Telescope with fzf-native extension, nvim-tree for file explorer. Telescope maps `<CR>` to `select_tab` in every picker; telescope-ui-select (which backs `vim.ui.select`, e.g. the `<leader>dc` launch-config list) rebinds `<CR>` to `select_default` for its own picker, because the builtin `vim.ui.select` uses `inputlist()`, which noice draws without echoing input
- **Tmux Integration**: vim-tmux-navigator for seamless pane navigation

## Common Development Tasks

### Testing Neovim Configuration

```bash
nvim --headless -c "Lazy! sync" -c "qa"  # Install/update plugins
nvim +checkhealth                         # Verify installation and dependencies
```

### Updating Neovim

Neovim is installed with Homebrew (`brew install neovim`, stable releases; the config needs 0.12+).

```bash
brew upgrade neovim                            # new Neovim release
nvim --headless -c "Lazy! sync" -c "qa"        # update plugins (rewrites lazy-lock.json; commit it); nvim-treesitter's build runs :TSUpdate
nvim --headless -c "lua require('nvim-treesitter').update():wait(300000)" -c "qa"  # update parsers synchronously
nvim +checkhealth                              # check providers, LSPs and tools
```

If an update breaks a plugin, restore the previous plugin versions from the committed `lazy-lock.json` with `nvim --headless -c "Lazy! restore" -c "qa"`.

### Modifying LSP Configuration

When adding/modifying language servers in `lua/plugins/nvim-lspconfig.lua`:
1. Define configuration using `vim.lsp.config.server_name = {}` syntax
2. Include required fields: `cmd`, `capabilities`, and `filetypes`
3. Use `root_markers` array (not `root_dir` function) to detect project root
4. Set appropriate filetypes to avoid conflicts (especially for JS/TS)
5. Add the server name to the `vim.lsp.enable()` call at the end of the file

### Adding Formatters/Linters

- Add formatter to `formatters_by_ft` in conform.lua
- Add linter to `linters_by_ft` in nvim-lint.lua (use nvim-lint's linter name, e.g. `golangcilint`, not the binary name)
- For custom formatters, define them in the `formatters` table (see forge, black examples)

## Important Configuration Details

- **Leader key**: Space (`<Space>`)
- **Keymaps**: the user-facing keybinding reference for debugging, git, Go and the rest lives in `README.md`; keep it in sync when changing mappings. Never map a key that is also the start of longer mappings (e.g. `<leader>g` and `<leader>gd`): Neovim waits `timeoutlen`, then runs the short one. `<leader>d` (debug), `<leader>g` (git) and `<leader>x` (Trouble) are prefixes only, and `<C-r>` stays Vim's redo. Check with a headless dump of `nvim_get_keymap` that no `<leader>` lhs is a prefix of another. Give every mapping a `desc`: which-key shows it, and a mapping without one shows up blank.
- **Diagnostic displays**: Virtual text is disabled; diagnostics appear in floating windows on CursorHold
- **Undo persistence**: Stored in `~/.config/nvim/undodir`
- **Tab width**: Default 2 spaces (4 for Solidity, C#, Java, Python, Rust, PHP). Nginx and Make use literal tabs (`noexpandtab`) with width 4. Python uses Vim's built-in indent (treesitter indent is disabled for it) with `g.python_indent` set to black style: one shiftwidth inside brackets, closing bracket aligned with the line that opened it.
- **Tooling**: every external tool the config calls is installed by `setup.sh` (Python CLIs via `uv tool install`, pyright and JS tools via npm)

## Treesitter Keybindings

### Text Object Selection (Visual/Operator-pending mode)
- `af`/`if`: Select outer/inner function
- `ac`/`ic`: Select outer/inner class
- `ai`/`ii`: Select outer/inner conditional
- `al`/`il`: Select outer/inner loop
- `aa`/`ia`: Select outer/inner parameter
- `ab`/`ib`: Select outer/inner block
- `aF`/`iF`: Select outer/inner call
- `a/`/`i/`: Select outer/inner comment

### Text Object Movement
- `]f`/`[f`: Next/previous function start
- `]c`/`[c`: Next/previous class start (in diff mode (`vim.wo.diff`) falls back to Vim's builtin diff-hunk jump)
- `]a`/`[a`: Next/previous parameter
- `]i`/`[i`: Next/previous conditional
- `]l`/`[l`: Next/previous loop
- `]s`/`[s`: Next/previous scope (`@local.scope` from the locals queries; shadows Vim's spell `]s`/`[s`)
- Capital letters (e.g., `]F`, `[F`) jump to end instead of start

### Text Object Swapping
- `<leader>sp`: Swap parameter with next
- `<leader>sP`: Swap parameter with previous
- `<leader>sf`: Swap function with next
- `<leader>sF`: Swap function with previous

### Peeking Definitions (normal/visual mode)
- `<leader>pf`: Peek function definition
- `<leader>pc`: Peek class definition
- Pressing the key again focuses the float

### Incremental Selection
- `<CR>` (normal): Select the node under the cursor
- `<CR>` (visual): Expand to the parent node
- `<S-CR>` (visual): Expand to the enclosing scope (`@local.scope`)
- `<BS>` (visual): Shrink back to the child node
- Neovim's builtin visual `an`/`in` (parent/child), `]n`/`[n` (next/previous node) and `]N`/`[N` (extend to sibling) also work

All of these, except the global `]c`/`[c`, are buffer-local and only exist in buffers with a treesitter parser, so `<CR>` keeps its usual meaning in quickfix and other buffers.

Note: with the Go grammar on `main` (a maintained fork of tree-sitter-go), statements sit in a `statement_list` node that ends at the start of the closing `}` line, so `if` in Go also takes the newline after the last statement.

## LSP Keybindings

### Core LSP Actions
- `gD`: Go to declaration
- `gd`: Go to definition
- `gi`: Go to implementation
- `gr`: Show references
- `gt`: Go to type definition
- `ga`: Show code actions
- `<leader>oi`: Organize imports (TypeScript/JavaScript/Go/Python/C/C++)
- `<leader>rn`: Rename symbol
- `<leader>i`: Show hover information
- `<C-s>` (insert mode, Neovim default): Show signature help
- `<leader>=`: Format buffer (async)
- `<leader>e`: Open diagnostic float
- `<leader>l`: Set diagnostic loclist
- `[d`: Go to previous diagnostic
- `]d`: Go to next diagnostic

### Inlay Hints
- `<leader>Th`: Toggle inlay hints for current buffer

**Note**: Inlay hints are initialized but disabled by default when an LSP server attaches. Use `<leader>Th` to toggle them on/off. Supported servers include:
- **TypeScript/JavaScript (ts_ls)**: Parameter names, types, return types, enum values, property types, variable types
- **Go (gopls)**: Variable types, literal field names, literal types, constant values, type parameters, parameter names, range variable types
- **Python (pyright)**: Variable types, return types, call argument names, parameter types
- **C/C++ (clangd)**: Designators, parameter names, deduced types
- **Lua (lua_ls)**: Parameter names, parameter types, variable types, semicolons, array indices

### Codelens
- `<leader>cl`: Run codelens action under cursor
- `<leader>cL`: Toggle codelens for current buffer

**Note**: Codelens are enabled on LspAttach via `vim.lsp.codelens.enable()` and Neovim refreshes them automatically. Supported servers:
- **Go (gopls)**: Generate, regenerate cgo, tidy, upgrade dependency, vendor, gc details
- **Lua (lua_ls)**: Various Lua-specific code lenses

### Organize Imports
- `<leader>oi`: Organize imports (keybinding)
- `:OrganizeImports`: Organize imports (command)

**Supported Languages**:
- **TypeScript/JavaScript (ts_ls)**: Uses `_typescript.organizeImports` command to sort and remove unused imports
- **Go (gopls)**: Uses `source.organizeImports` code action to organize imports with goimports logic
- **Python (ruff)**: Removes unused imports (F401) and sorts them (I) via the conform formatter `ruff_imports` (`ruff check --fix-only --select F401,I`), honoring the project's ruff config; falls back to pyright's `pyright.organizeimports` (sort only) when ruff isn't installed
- **C/C++ (clangd)**: clangd has no `source.organizeImports`; applies its `unused-includes` quick fix (the fix-all "remove all unused includes" when two or more are unused) and `missing-includes` when the project's `.clangd` sets `Diagnostics: MissingIncludes: Strict`. clang-format sorts includes on save

The organize imports function automatically detects the current buffer's filetype and calls the appropriate language server command.

## Session Manager Keybindings

Capital `S` prefix is used to avoid clash with treesitter swap mappings on `<leader>s{p,P,f,F}`.

- `<leader>Sl`: Load last session
- `<leader>Ss`: Save current session
- `<leader>Sd`: Delete session

## Rust Cargo.toml Keybindings (crates.nvim)

**Note**: crates.nvim now uses an in-process LSP server for all functionality (completion, hover, code actions). The deprecated null_ls and cmp source integrations have been removed.

When editing `Cargo.toml` files, the following keybindings are available:

### Show Information
- `K`: Show crate popup with info
- `gd`: Show versions popup
- `<leader>ct`: Toggle crates.nvim
- `<leader>cr`: Reload crates information

### Version Popups
- `<leader>cv`: Show versions popup
- `<leader>cf`: Show features popup
- `<leader>cd`: Show dependencies popup

### Update Crates
- `<leader>cu`: Update crate under cursor (normal) / selected crates (visual)
- `<leader>ca`: Update all crates
- `<leader>cU`: Upgrade crate under cursor (normal) / selected crates (visual)
- `<leader>cA`: Upgrade all crates

### External Links
- `<leader>cH`: Open homepage
- `<leader>cR`: Open repository
- `<leader>cD`: Open documentation
- `<leader>cC`: Open crates.io

### Crate Manipulation
- `<leader>ce`: Expand plain crate to inline table
- `<leader>cE`: Extract crate into table

**Note**: Update keeps version requirements (e.g., `^1.0` → `^1.2`), while upgrade changes to latest version (e.g., `^1.0` → `^2.0`).

## Rust Development (rustaceanvim)

rustaceanvim is the modern successor to rust-tools.nvim with enhanced rust-analyzer integration.

### Rust-Specific Actions
- `<leader>ra`: Show code actions (grouped intelligently)
- `<leader>rd`: Show debuggables (debug targets)
- `<leader>rr`: Show runnables (run targets)
- `<leader>rt`: Show testables (test targets)
- `<leader>re`: Explain error under cursor
- `<leader>rc`: Open Cargo.toml
- `<leader>rp`: Go to parent module
- `<leader>rm`: Expand macro under cursor
- `<leader>rh`: Hover actions
- `J`: Join lines (Rust-aware)

### Features
- **Inlay Hints**: Shows type hints, parameter names, and chaining hints inline
- **Clippy Integration**: Runs clippy with `--all` and `-W clippy::all` flags
- **Proc Macros**: Full procedural macro support
- **Experimental Diagnostics**: Enhanced error detection
- **DAP Integration**: No adapter is configured, so rustaceanvim uses `codelldb` from PATH, else `lldb-dap` (setup.sh symlinks Xcode's into `~/.local/bin`). `dap.configuration` is set to rustaceanvim's default minus `console = "integratedTerminal"`: with it lldb-dap launches through a runInTerminal launcher whose attach times out on macOS ("Timed out trying to get messages from the runInTerminal launcher"); output goes to the dap console instead
- **Grouped Code Actions**: Intelligent grouping of rust-analyzer actions
- **Macro Expansion**: View expanded macros in popup
- **Error Explanations**: Detailed rustc error explanations

### Configuration
rust-analyzer is configured via rustaceanvim (not nvim-lspconfig):
- Clippy as default checker
- Cargo `allFeatures` disabled — Anchor's `idl-build` feature would pull in IDL codegen that references bare `solana_program`, causing `cargo check` to fail with E0433 inside rust-analyzer (Anchor itself warns against adding `solana-program` as a direct dep)
- Proc macro support enabled (required for Anchor's `#[program]`, `#[derive(Accounts)]`, `declare_id!`)
- Inlay hints customized for readability
- Code lenses disabled (`lens.enable = false`) — Neovim draws them as a virtual line above the item, splitting attributes like `#[derive(Accounts)]` from the struct
- Experimental diagnostics disabled (rust-analyzer's experimental type checker false-positives on Anchor macro expansion; real errors still come from cargo check via checkOnSave)
- `diagnostics.disabled` includes `unresolved-extern-crate` and `unresolved-macro-call` — Anchor's `#[program]` macro emits paths through `anchor_lang::solana_program` re-export which RA's name resolver can't follow; cargo check resolves them correctly
- Separate target dir (`cargo.targetDir = true`) so rust-analyzer doesn't clobber `anchor build` / `cargo build-sbf` cache
- `files.excludeDirs` skips `.anchor`, `target`, `test-ledger`, `node_modules`, `dist`

## Anchor / Solana Development

Helper module at `lua/plugins/anchor.lua` (loaded from `init.lua`). Activates keymaps in any buffer whose path is inside an `Anchor.toml` workspace. Commands run in a horizontal terminal split (cwd switched to the Anchor root).

### Keymaps (`<leader>A` prefix)

Anchor lifecycle:
- `<leader>Ab`: `anchor build`
- `<leader>AB`: `anchor build --no-idl`
- `<leader>At`: `anchor test`
- `<leader>AT`: `anchor test --skip-local-validator`
- `<leader>Ad`: `anchor deploy` (localnet)
- `<leader>AD`: `anchor deploy --provider.cluster devnet`
- `<leader>Ac`: `anchor clean`
- `<leader>Ak`: `anchor keys list`
- `<leader>As`: `anchor keys sync`
- `<leader>Ai`: Pick an IDL JSON from `target/idl/` and open it

Solana CLI:
- `<leader>Av`: Start `solana-test-validator --reset` in a terminal
- `<leader>Al`: Tail `solana logs`
- `<leader>Aa`: Show wallet address
- `<leader>Ax`: Show balance

### User Commands
- `:AnchorBuild`, `:AnchorTest`, `:AnchorIdl`
- `:AnchorDeploy [localnet|devnet|testnet|mainnet]`
- `:SolanaValidator`, `:SolanaLogs`

### Toolchain
Installed via `setup.sh`:
- Solana CLI from `release.anza.xyz` (Anza fork — current upstream)
- Anchor via `avm` (Anchor Version Manager); `avm install latest && avm use latest`

## JavaScript / TypeScript Debugging

`lua/plugins/js-debug.lua`, loaded on the first JS/TS buffer. Microsoft's js-debug (`microsoft/vscode-js-debug`, releases only via `version = "^1"`) is built by lazy as a standalone DAP server, `dist/src/dapDebugServer.js` (`npx gulp dapDebugServer`). nvim-dap starts it as a `server` adapter on a free port (`port = "${port}"`) and handles the child session js-debug opens for each Node process; no bridge plugin (the old nvim-dap-vscode-js is unmaintained and broke with current nvim-dap: "adapter.port is required").

- Configs: **Launch file** (`${file}`, cwd `${workspaceFolder}`) and **Attach to process** (pick a process started with `node --inspect`).
- TypeScript: Node 22.18+ strips types natively, so **Launch file** runs `.ts` files with line numbers intact; enums/namespaces need `--experimental-transform-types`.
- The build is a Lua function, not a string: string builds are killed after 120 s and this one takes about 4 min. It uses `npm ci` (a build that rewrites `package-lock.json` blocks later plugin updates) and sets `PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1` (the browsers are only for js-debug's own tests). If the build ever fails, delete `~/.local/share/nvim/lazy/vscode-js-debug` and run `:Lazy install`.
- neotest's Jest/Vitest adapters debug tests (`<leader>td`) through the same `pwa-node` adapter.

## Go Development

Tooling: gopls (LSP, staticcheck, inlay hints, codelenses), golangci-lint (nvim-lint), goimports + gofumpt (conform, on save), Delve via nvim-dap-go (debugging), neotest-golang + gotestsum (tests), treesitter `go`, `gomod`, `gowork`, `gosum`, `gotmpl` parsers.

### Machine setup

Go comes from Homebrew only (`brew install go`; oh-my-posh depends on it, so it can't be uninstalled anyway). Do not also install the go.dev `.pkg`: it goes to `/usr/local/go`, comes first on PATH and shadows the newer Homebrew Go. `which -a go` should list only `/opt/homebrew/bin/go`.

Tools are installed with `go install` (see setup.sh) into `$(go env GOPATH)/bin` (`~/go/bin`), which must be on PATH:

```bash
go install golang.org/x/tools/gopls@latest
go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@latest
go install golang.org/x/tools/cmd/goimports@latest
go install mvdan.cc/gofumpt@latest
go install github.com/go-delve/delve/cmd/dlv@latest
go install gotest.tools/gotestsum@latest   # also run by neotest-golang's lazy build hook
```

To update a tool, re-run its line. To remove one, delete the binary (`rm ~/go/bin/<tool>`); there is no uninstall command. After a Go upgrade, re-run all of them so they are built with the new Go.

### Behavior

- gopls attaches inside a `go.work` / `go.mod` / `.git` root (`workspace_required`), not to loose `.go` files.
- Save runs goimports (adds/removes imports) then gofumpt. The first save in a session can exceed the 200 ms sync budget while goimports warms up; conform then switches Go to format-after-save for the rest of the session.
- `<leader>oi` organizes imports through gopls.

### Debugging (nvim-dap-go)

`lua/plugins/dap-go.lua`, loaded on the first Go buffer. Registers the `go` adapter (Delve from PATH) and its launch configs; adds buffer-local `<leader>dt`/`<leader>dT` (debug nearest/last test). Keys: see `README.md`.

It also puts a **Debug main package** config first: dap-go's own "Debug" builds the *current file* and fails ("Failed to launch") from any file outside `package main`; this one finds the module's main packages with `go list` (asking which when there are several, e.g. `cmd/api`, `cmd/worker`), so it works from any file. Launch errors are notifications, not `:messages`: a noice route keeps errors 10 s and wraps them; older ones are in `:Noice history`.

### Tests (neotest-golang)

Tests run through `gotestsum` (`runner = "gotestsum"`), which writes JSON results to a file instead of stdout, avoiding the flaky parsing of `go test -json`.

neotest-golang tracks v2 releases (`version = "*"`). v2 needs the Go parser from nvim-treesitter's `main` branch, which this config uses; with the `master` parser its queries fail to parse and no tests are discovered. Table tests (`t.Run` over a slice of cases) show up as separate positions.

### Verifying

- `:checkhealth vim.lsp`: `gopls` attached to a `.go` buffer.
- Saving a file with a missing import adds it.
- `:lua print(require("dap").adapters.go ~= nil)` prints `true` in a Go buffer.
- `<leader>tf` in a `_test.go` file marks each test passed/failed.

## Solidity Development

Tooling: nomicfoundation solidity-language-server (LSP; Hardhat and Foundry), `forge fmt` (format on save), solhint (nvim-lint), neotest-foundry (tests), Foundry's debugger (`lua/plugins/foundry.lua`, loaded from `init.lua` like `anchor.lua`), treesitter `solidity` parser.

- **Lint**: solhint reads `.solhint.json` from the project root (e.g. `{"extends": "solhint:recommended"}`); without one it reports nothing.
- **Tests**: neotest-foundry runs `forge test` for test functions (`test*`) in contracts that inherit `...Test`; `<leader>tt` / `<leader>tf` / `<leader>ts` as everywhere.
- **Debugging**: the EVM has no DAP adapter, so `<leader>dc` and breakpoints don't apply. Foundry's debugger is a terminal UI that needs exactly one matching test: buffer-local `<leader>dt` takes the `test*`/`invariant*` function and contract under the cursor and runs `forge test --debug --match-path <file> --match-contract ^<C>$ --match-test ^<name>\(` in a new terminal tab at the `foundry.toml` root (forge matches the signature `name()`, hence `\(` rather than `$`). `<leader>dT` repeats the last one; neotest's `<leader>td` does the same in Solidity buffers. Buffer-local `<leader>dc` replaces nvim-dap's "No configuration found for `solidity`" (no adapter exists, so no `dap.configurations.solidity` could work) with a `vim.ui.select` list like the other languages' launch configs: test at cursor, a test in this file (treesitter lists the `test*`/`invariant*` functions), last test; with a DAP session running it just continues. Quitting the debugger (`q`) closes the tab. Hardhat projects have no debugger.

## Build and Run (`lua/plugins/build.lua`)

Buffer-local `<leader>b…` keys in C/C++, Rust and Go buffers (keys and user docs: README "Build and run"). Each action resolves a context for the current file: CMake (top-most `CMakeLists.txt`), Makefile, Cargo, Go module, or a lone file built into `stdpath("cache")/build-run/<hash>/`.

- **Scaffolding**: `project_dir()` treats a file as part of a project when it is inside a git repo (not `$HOME`, which may be a dotfiles repo) or its folder holds 2+ sources. Then a missing `CMakeLists.txt` / `Cargo.toml` / `go.mod` gets a `vim.ui.select` Yes/No; "No" is remembered per root for the session (`state.declined`) and falls back to the lone-file build. `cargo init --vcs none` so no git repo or `.gitignore` is created; `.gitignore` is never edited.
- **Errors**: steps run with `vim.system`; output is parsed with the errorformat of Neovim's own `:compiler` plugins (`gcc` for CMake/make/cc, `cargo` for cargo and `rustc --error-format=short`, `go`), read from a scratch buffer, with a temporary `chdir` to the step's cwd so relative paths resolve. Unparsed failures (CMake configure errors) show raw output in `:copen`. Trouble's quickfix view jumps straight to a single error because of `auto_jump` in `trouble.lua`.
- **Run**: one reused bottom terminal split (`jobstart(..., { term = true })`), so programs can read stdin. Targets: CMake/make/lone use `executables.find()`, Cargo `cargo metadata` bin targets (`pkg::bin`), Go `go list` main packages; the choice is remembered per root.
- **Debug** (`<leader>bd`): C/C++ and Rust use the `lldb-dap` adapter from `dap-cpp.lua` directly (no runInTerminal), Go the dap-go `go` adapter with `dlvCwd` set to the module root (Delve builds from its own cwd otherwise).

## Lua Development

Tooling: lua_ls (LSP, inlay hints, codelens), stylua (format on save), luacheck (nvim-lint), neotest-plenary (tests), osv / one-small-step-for-vimkind (debugging).

### Debugging (osv)

`lua/plugins/dap-lua.lua`, loaded on the first Lua buffer or on `<leader>dL`. osv is a DAP server that runs inside the Neovim being debugged; osv only answers DAP `attach`, so both configs attach:

- **Launch file**: the adapter starts `nvim --headless --clean` with osv and the project root on the runtimepath (so `require` finds the project's `lua/` modules), the server blocking until nvim-dap attaches, then `:luafile` on the current file. Plain Lua scripts work too (they run on Neovim's LuaJIT). The adapter waits for osv's "Server started on port" line on the child's output; probing the port instead would not work, because osv takes the first connection as its client. Ending the session kills the child.
- **Attach to Neovim (port 8086)**: for this config or a plugin, live. In the Neovim to debug, press `<leader>dL` (global; starts osv on port 8086); in a second Neovim open the file, set breakpoints, `<leader>dc` → this config, then trigger the code in the first one.

Breakpoints are path-sensitive: set them in the file Neovim actually runs (for a plugin, the copy under `~/.local/share/nvim/lazy/`).

## C / C++ Development

Tooling: clangd (LSP, clang-tidy, include diagnostics, inlay hints), clang-format (conform, on save), lldb-dap (debugging, `lua/plugins/dap-cpp.lua`), clangd_extensions.nvim (`lua/plugins/clangd-extensions.lua`, loaded on C/C++ buffers), neocmakelsp (CMake), treesitter `c`, `cpp`, `cmake`, `make` parsers. Filetypes: `c`, `cpp`, `objc`, `objcpp`, `cuda`.

### Machine setup

`brew install llvm cmake neocmakelsp cmake-docs bear` (llvm is keg-only: put `$(brew --prefix llvm)/bin` on PATH, so `clangd` and `clang-format` are Homebrew's, not Xcode's). lldb-dap comes with Xcode; setup.sh links it into `~/.local/bin` (Rust uses the same one).

### Per project

clangd needs the compile flags: `compile_commands.json` in the root (CMake: `-DCMAKE_EXPORT_COMPILE_COMMANDS=ON`, then `ln -s build/compile_commands.json .`; Make: `bear -- make`), or a `compile_flags.txt`. Optional: `.clang-format`, `.clang-tidy`, and `.clangd` (e.g. `Diagnostics: MissingIncludes: Strict`).

### Keymaps (buffer-local, C/C++ buffers)

- `<leader>ch`: Switch source / header
- `<leader>ci`: Symbol info
- `<leader>cy`: Type hierarchy
- `<leader>cx`: Show AST

### CMake reference (cmake-docs)

`lua/plugins/cmake-docs.lua` (loaded from `init.lua`) opens Homebrew's cmake-docs HTML pages (`<prefix>/share/doc/cmake/html`, one per command, variable, property, module and policy) in the browser:

- `:CMakeDoc <name>`: Tab completes over all pages; without a name, a fuzzy picker (telescope-ui-select) over all of them
- `<leader>cD` (buffer-local, CMake buffers): the page for the word under the cursor, like crates.nvim's `<leader>cD` in Cargo.toml
- Lookup order: command (lowercased: commands are case-insensitive), variable, target property, module, policy, env var, other properties, generators, manuals. Language-specific names fall back to the generic page (`CMAKE_CXX_FLAGS` → `CMAKE_LANG_FLAGS`)
- The same reference as man pages: `:Man cmake-commands`, `:Man cmake-variables`, ... Hover (`<leader>i`) in CMake buffers comes from neocmakelsp

### Debugging

The `lldb-dap` adapter has three configs: **Launch program** and **Launch program with arguments** look for the built executables (Mach-O/ELF) under the project root, newest first, and ask which when there are several (like Go's "Debug main package"); **Attach to process** picks a running process. Build with `-g` (CMake `Debug`).

## Python / Django Development

Tooling: pyright (types, completion, go-to-definition), ruff LSP (lint diagnostics and quick fixes), black (format on save), djlint (format Django templates), debugpy via nvim-dap-python (debugging, `lua/plugins/dap-python.lua`), neotest-python (tests), treesitter `python` + `htmldjango` parsers.

### One-time machine setup

```bash
npm i -g pyright          # re-run after switching the default nvm Node version
uv tool install ruff
uv tool install black
uv tool install djlint
uv tool install debugpy   # provides debugpy-adapter, which nvim-dap runs
```

Then `:TSUpdate htmldjango` in Neovim (it also auto-installs the first time a template is opened).

### Per Django project

1. Create the virtualenv **in the project root** as `.venv` (or `venv`), the directory that holds `manage.py`/`pyproject.toml`. Pyright resolves imports against `<root>/.venv/bin/python` automatically, so there is no need to activate it before launching nvim:
   ```bash
   uv init && uv add django         # or: python -m venv .venv && .venv/bin/pip install django
   ```
2. Add Django type stubs so pyright understands models, managers and querysets:
   ```bash
   uv add --dev django-types        # or: .venv/bin/pip install django-types
   ```
3. Optional: pin the formatter per project. If `.venv/bin/black` exists it is used instead of the global one (so it matches CI):
   ```bash
   uv add --dev black
   ```
4. Optional: configure ruff in `pyproject.toml` (without config ruff uses its defaults, rules `E` + `F`):
   ```toml
   [tool.ruff]
   line-length = 88
   [tool.ruff.lint]
   select = ["E", "F", "I", "DJ"]   # DJ = flake8-django rules
   ```
5. Optional: djlint config for templates in `pyproject.toml`:
   ```toml
   [tool.djlint]
   profile = "django"
   indent = 2
   ```

### How the project is detected

- Root markers: `pyrightconfig.json`, `pyproject.toml`, `setup.py`, `setup.cfg`, `requirements.txt`, `Pipfile`, `manage.py`, `.git` (nearest wins). Servers do not attach to Python files outside a project (`workspace_required`).
- Interpreter: `<root>/.venv/bin/python`, then `<root>/venv/bin/python`, then `$VIRTUAL_ENV`. After creating the venv in an already-open session, run `:lsp restart` (or reopen nvim).
- Templates: `.html` files whose first lines contain `{% extends/block/load %}` or `{# ` get filetype `htmldjango` (Neovim's built-in detection). For other templates, set it manually: `:set ft=htmldjango`.

### Verifying

- `:checkhealth vim.lsp`: `pyright` and `ruff` should be attached to a `.py` buffer.
- `import django` shows no "unresolved import" diagnostic. If it does, the venv is not in the detected root.
- `<leader>oi` removes unused imports and sorts them (ruff); `ga` shows ruff fixes.
- `<leader>tf` in a test file marks each test passed/failed (pytest if the venv has it, else unittest).

### Debugging (nvim-dap-python)

`lua/plugins/dap-python.lua`, loaded on the first Python buffer. The adapter is the global `debugpy-adapter`; the program runs with the project venv's python (`lua/python_venv.lua`, the same lookup as pyright), so projects don't need debugpy installed. dap-python's own configs are off (`include_configs = false`); ours use the names the other languages use:

- **Launch file** / **Launch file with arguments**: the current file, cwd at the project root, output in the DAP terminal
- **Django: runserver**: `manage.py runserver --noreload` (the autoreloader's child process would miss breakpoints), Django template debugging on
- **Attach to debugpy (port 5678)**: for an app started with `python -m debugpy --listen 5678 --wait-for-client app.py` (that needs `uv add --dev debugpy` in the project)

Buffer-local `<leader>dt` debugs the nearest test (dap-python detects pytest, Django or unittest) and `<leader>dT` re-runs the last one, like Go's. neotest's `<leader>td` debugs through the same adapter.
