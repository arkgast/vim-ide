# vim-ide

Personal Neovim (0.12+) configuration in Lua, managed with lazy.nvim. Tools are installed by `setup.sh`; architecture notes are in `CLAUDE.md`.

## Languages at a glance

What each language gets. Formatting runs on save (`<leader>=` formats on demand); "LSP" in the format column means no formatter is configured, so saving uses the language server's formatting, if it has any. Keys are explained under [Keybindings](#keybindings); each language's section below has the details.

| Language | Language server | Format on save | Lint | `<leader>oi` | Tests (`<leader>t…`) | Debug (`<leader>dc`) | Debug a test | Build & run (`<leader>b…`) |
|---|---|---|---|---|---|---|---|---|
| [JS / TS](#javascript--typescript-debugging) | ts_ls or tsgo, eslint, tailwind | prettierd / prettier | ESLint (LSP) | ✅ | Jest, Vitest | Launch file, Attach to process (Node) | `<leader>td` | — |
| [Go](#go-quick-start) | gopls | goimports + gofumpt | golangci-lint, staticcheck | ✅ | gotestsum | Debug main package, … (Delve) | `<leader>dt` / `<leader>dT`, `<leader>td` | ✅ |
| [Rust](#rust-debugging) | rust-analyzer (rustaceanvim) | rustfmt | clippy (in rust-analyzer) | — | cargo test | Cargo build/test targets, `<leader>rd` (lldb-dap) | `<leader>td` | ✅ |
| [Python](#python-debugging) | pyright, ruff | black (`djlint` for Django templates) | ruff (LSP) | ✅ ruff | pytest, else unittest | Launch file, Django: runserver, Attach to debugpy | `<leader>dt` / `<leader>dT`, `<leader>td` | — |
| [Lua](#lua-debugging) | lua_ls | stylua | luacheck | — | plenary | Launch file, Attach to Neovim (osv) | — (plenary has no debugger support) | — |
| [C / C++](#c--c-quick-start) | clangd | clang-format | clang-tidy (in clangd) | ✅ includes | — | Launch program, Attach to process (lldb-dap) | — | ✅ (creates `CMakeLists.txt` if missing) |
| CMake | neocmakelsp | LSP | — | — | — | — | — | — |
| [Solidity](#solidity-foundry-debugging) | solidity-language-server | `forge fmt` | solhint (with a `.solhint.json`) | — | Foundry (`forge test`) | Foundry debugger choices | `<leader>dt` / `<leader>dT`, `<leader>td` | — |
| C# | csharp-ls | LSP | LSP | — | — | — | — | — |

All of them: go to definition / references, rename, code actions, hover, diagnostics, inlay hints (`<leader>Th`), treesitter highlighting and text objects. The external tools are installed by `setup.sh`.

## Keybindings

Leader is `Space`. Groups like `<leader>d` or `<leader>g` are prefixes only: nothing runs on the prefix itself, so the next key never waits on a timeout. Press the prefix and pause to see the group in which-key.

### Debugging (`<leader>d`)

The debugger UI opens when a session starts and closes when it ends.

| Keys | Action |
|---|---|
| `<leader>db` | Toggle breakpoint |
| `<leader>dB` | Conditional breakpoint |
| `<leader>dc` | Start (pick a launch config in a Telescope list: type to filter, Enter to run) / continue. Pressed in the file tree, quickfix or another non-code window, it starts from the code window. In Solidity, Foundry's debugger choices |
| `<leader>dn` | Step over (next) |
| `<leader>di` | Step into |
| `<leader>do` | Step out |
| `<leader>dq` | Stop debugging |
| `<leader>dr` | Open the REPL |
| `<leader>dl` | Run the last configuration again |
| `<leader>de` | Evaluate the expression under the cursor / selection |
| `<leader>du` | Toggle the debugger UI |
| `<leader>dX` | Clear all breakpoints |
| `<leader>dL` | Start the Lua debug server (osv) in this Neovim, to attach from another one |
| `<leader>dt` / `<leader>dT` | Debug nearest / last test (Go, Python and Solidity buffers) |

### Tests (`<leader>t`, neotest)

| Keys | Action |
|---|---|
| `<leader>tt` | Run nearest test |
| `<leader>tf` | Run the file's tests |
| `<leader>td` | Debug nearest test (not Lua: plenary has no debugger support) |
| `<leader>ts` | Toggle test summary |
| `<leader>to` / `<leader>tO` | Test output / toggle output panel |
| `<leader>tw` | Re-run the file's tests on save |
| `<leader>tx` | Stop running tests |

Adapters: Jest, Vitest, Rust, plenary, Go (gotestsum), Python (pytest, else unittest) and Foundry (`forge test`).

### Build and run (`<leader>b`, C / C++, Rust and Go files)

| Keys | Action |
|---|---|
| `<leader>bb` | Build. Errors go to the quickfix list; on failure you jump to the error (one) or get the Trouble list (several) |
| `<leader>br` | Build, then run the program in a terminal split at the bottom (it can read your input; `q` closes the split) |
| `<leader>bR` | The same, asking for arguments |
| `<leader>bl` | Repeat the last build / run / debug |
| `<leader>bs` | Stop the running build or program |
| `<leader>bt` | Choose which program to run when there are several (remembered for the session) |
| `<leader>bc` | Clean the build output |
| `<leader>bd` | Build, then debug the program directly (no launch-config list) |

Also `:Build`, `:Run [args]` and `:BuildStop`. Details in [Build and run](#build-and-run).

### Git (`<leader>g`, `<leader>h`)

| Keys | Action |
|---|---|
| `<leader>gs` | Git status (fugitive `:Git`) |
| `<leader>gv` | Vertical diff of the current file (`:Gvdiffsplit`) |
| `<leader>gg` | Neogit |
| `<leader>gd` / `<leader>gD` | Diffview open / close |
| `<leader>gh` / `<leader>gH` | File / repo history |
| `<leader>hs` / `<leader>hu` | Stage hunk / undo stage |
| `<leader>hS` | Stage buffer |
| `<leader>hR` | Reset hunk |
| `<leader>hn` / `<leader>hN` | Next / previous hunk |
| `<leader>hp` / `<leader>hi` | Preview hunk / inline |
| `<leader>hr` | Refresh gitsigns |

In diff windows use Vim's `dp` (put) and `do` (get); in a 3-way `:Gvdiffsplit!` merge, `d2o` / `d3o` take ours / theirs.

### LSP

| Keys | Action |
|---|---|
| `gd` / `gD` | Definition / declaration |
| `gi` / `gt` | Implementation / type definition |
| `gr` / `gR` | References (list) / references (Trouble) |
| `ga` | Code actions |
| `<leader>i` | Hover |
| `<leader>rn` | Rename |
| `<leader>oi` | Organize imports (TS/JS, Go, Python, C/C++) |
| `<leader>=` | Format buffer |
| `<leader>Th` | Toggle inlay hints |
| `<leader>cl` / `<leader>cL` | Run codelens / toggle codelens |
| `<leader>e` / `<leader>l` | Diagnostic float / loclist |
| `[d` / `]d` | Previous / next diagnostic |

### Diagnostics (`<leader>x`, Trouble)

| Keys | Action |
|---|---|
| `<leader>xx` | Open Trouble |
| `<leader>xw` / `<leader>xd` | Workspace / buffer diagnostics |
| `<leader>xq` / `<leader>xl` | Quickfix / location list |

### Other

| Keys | Action |
|---|---|
| `<leader>w` / `<leader>q` | Write / quit (save and quit: `ZZ`) |
| `<C-p>` / `<C-f>` | Find file / live grep (Telescope) |
| `<C-n>` / `<leader>n` | Toggle file tree / reveal current file |
| `<leader>-` | Open the file's folder as a buffer (oil) |
| `<leader>1` … `<leader>5` | Jump to harpoon file 1–5 |
| `<leader>Ha` / `<leader>HH` | Harpoon: add file / menu |
| `<leader>Hn` / `<leader>Hp` | Harpoon: next / previous file |
| `<leader>fr` / `<leader>fR` | Find and replace the word or selection / open grug-far |
| `<leader>ft` | Find TODO comments (Telescope) |
| `<leader>Re` / `<leader>Rf` | Refactor: extract function / to a file (normal or visual) |
| `<leader>Rv` / `<leader>Ri` | Refactor: extract / inline variable |
| `<leader>Rb` / `<leader>RB` | Refactor: extract block / to a file |
| `<leader>RR` | Refactor menu |
| `<leader>To` | Toggle symbol outline (aerial) |
| `<leader>Tc` | Toggle color previews |
| `<leader>Mt` / `<leader>Mr` / `<leader>MT` | Markdown: toggle table mode / realign / tableize selection |
| `<leader>u` | Undo tree (Mundo) |
| `<leader>m` | Zen mode |
| `<leader>S…` | Sessions: `Sl` load last, `Ss` save, `Sd` delete |

`<C-r>` is Vim's redo (not remapped).

### C / C++ and CMake (buffer-local)

| Keys | Action |
|---|---|
| `<leader>ch` | Switch between source and header |
| `<leader>ci` | Symbol info |
| `<leader>cy` | Type hierarchy |
| `<leader>cx` | Show the AST |
| `<leader>cD` | CMake docs for the word under the cursor (CMake buffers) |

Treesitter text objects, Rust, crates.nvim and Anchor keys are listed in `CLAUDE.md`.

## Build and run

Open a C, C++, Rust or Go file and press `<leader>br`: it builds and runs, whatever the project looks like.

| Project | Build | Run |
|---|---|---|
| CMake (`CMakeLists.txt`) | configured once into `build/` (Debug, with `compile_commands.json` linked into the root for clangd), then `cmake --build build -j` | the built executable |
| Makefile | `make` (the first time `bear -- make`, so clangd gets `compile_commands.json`) | the built executable |
| Cargo (`Cargo.toml`) | `cargo build` | `cargo run --bin …` |
| Go module (`go.mod` / `go.work`) | `go build ./...` | `go run` on the main package |
| A lone file | compiled on its own (`cc`/`c++` with `-g`, `rustc`, `go build`) into a cache folder; nothing is written next to it | the result |

**Missing project file:** when the file is in a git repository, or its folder holds several sources, but there is no `CMakeLists.txt` / `Cargo.toml` / `go.mod`, you get a Yes/No prompt to create it:

- C / C++: a `CMakeLists.txt` with one executable from every source in the project, C17 / C++23, Debug build, warnings on, `compile_commands.json` for clangd. Edit it freely: if several files have their own `main()`, list the sources per `add_executable`.
- Rust: `cargo init` (it creates no git repository or `.gitignore`).
- Go: `go mod init <folder>`.

Answering No is remembered until you restart Neovim; meanwhile the file is built on its own. Nothing ever touches `.gitignore`: add `build/` (CMake) yourself if you want it ignored.

**Several programs** (CMake executables, Cargo binaries, Go `cmd/…` packages): the first run asks which one, and later runs reuse it. `<leader>bt` changes it.

**Debugging:** `<leader>bd` builds and starts the debugger on that program (lldb-dap for C / C++ and Rust, Delve for Go). `<leader>dc` keeps working as before.

## JavaScript / TypeScript debugging

- Debug a file: `<leader>db` on a line, then `<leader>dc` → **Launch file** (works for `.js` and `.ts`)
- Debug a running app: start it with `node --inspect app.js`, then `<leader>dc` → **Attach to process**
- Debug a Jest/Vitest test: cursor in the test, `<leader>td`

## Rust debugging

rustaceanvim sets up debugging with lldb-dap (Xcode's, linked into `~/.local/bin` by `setup.sh`). The program's output shows in the debugger console (dap UI), not a terminal, so it can't read keyboard input while debugged.

- Debug a binary or test: `<leader>db` on a line, then `<leader>dc` → pick a Cargo target (it builds it, then debugs the result), or `<leader>rd` for rust-analyzer's list of debuggables
- Debug a test: cursor in the test, `<leader>td`
- Run without debugging: `<leader>rr` (runnables), `<leader>rt` (testables)
- Other Rust keys (`<leader>r…`) and `Cargo.toml` keys (`<leader>c…`, crates.nvim) are listed in `CLAUDE.md`

## Python debugging

- Debug a file: `<leader>db` on a line, then `<leader>dc` → **Launch file** (runs with the project's `.venv` python)
- Django: `<leader>dc` → **Django: runserver**, breakpoints in views and templates
- Debug a test: cursor in the test, `<leader>dt` (`<leader>dT` repeats the last one)
- Attach: start the app with `python -m debugpy --listen 5678 --wait-for-client app.py`, then `<leader>dc` → **Attach to debugpy (port 5678)**

## Lua debugging

- Debug a file: `<leader>db` on a line, then `<leader>dc` → **Launch file** (runs it in a fresh headless Neovim; the project's `lua/` modules resolve)
- Debug this config or a plugin: in the Neovim to debug press `<leader>dL`; in a second Neovim set breakpoints, `<leader>dc` → **Attach to Neovim (port 8086)**, then trigger the code in the first one

## Solidity (Foundry) debugging

There is no DAP debugger for the EVM; Foundry's own debugger opens instead:

- `<leader>dc` lists the choices, as in other languages: **Debug test at cursor**, **Debug a test in this file…**, **Debug last test**. No per-project setup: nvim-dap's "No configuration found for `solidity`" can't be fixed with a config, as no DAP debugger exists for the EVM
- Debug a test: cursor in a `test…` function, `<leader>dt` (or `<leader>td`); it opens `forge test --debug` for that one test in a new tab, `q` quits and closes it. `<leader>dT` repeats the last one
- Lint with solhint: add a `.solhint.json` to the project (e.g. `{"extends": "solhint:recommended"}`)

## Go quick start

```bash
mkdir hello && cd hello && go mod init example.com/hello
nvim main.go
```

- Run: `<leader>br` (builds, then runs the main package; asks which when there are several)
- Test: open a `_test.go` file, `<leader>tf`
- Debug: `<leader>db` on a line, then `<leader>dc` → **Debug main package** (works from any file; asks which when there are several); step with `<leader>dn` / `<leader>di` / `<leader>do`
- Nothing happens? Read the error with `:Noice history` (errors stay on screen 10 s)
- Debug a test: cursor in the test, `<leader>dt`

## C / C++ quick start

Quickest: open a `.c` / `.cpp` file and press `<leader>br`. Without a `CMakeLists.txt` it offers to create one, then configures, builds and runs ([Build and run](#build-and-run)); `<leader>bd` debugs.

To set up a CMake project by hand instead, note that clangd needs `compile_commands.json` in the project root to know the include paths and flags:

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
ln -s build/compile_commands.json .
cmake --build build
```

For a plain Makefile project use `bear -- make`; for a few files, a `compile_flags.txt` with one flag per line (e.g. `-std=c++20`, `-Iinclude`). Without any of them clangd still works with default flags (standard headers resolve), as long as the project has a `.git`, `CMakeLists.txt`, `Makefile` or `meson.build`; the file only tells the editor your include paths and flags, the build itself never needs it.

- Format: on save with clang-format (the project's `.clang-format`; it also sorts includes)
- `<leader>oi`: remove unused includes (and add missing ones when `.clangd` sets `Diagnostics: MissingIncludes: Strict`)
- Lint: clang-tidy runs inside clangd, with the checks in the project's `.clang-tidy`
- Debug: build with debug info (`-g`, CMake `Debug`), `<leader>db` on a line, then `<leader>dc` → **Launch program** (finds the built executables under the project, newest first; asks which when there are several), **Launch program with arguments**, or **Attach to process**
- `CMakeLists.txt` gets completion and hover from neocmakelsp; offline reference (`brew install cmake-docs`): `<leader>cD` on a command or variable opens its page in the browser, `:CMakeDoc <name>` (Tab completes, no name: fuzzy picker), or `:Man cmake-commands`
