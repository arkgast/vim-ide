# vim-ide

Personal Neovim (0.12+) configuration in Lua, managed with lazy.nvim. Tools are installed by `setup.sh`; architecture notes are in `CLAUDE.md`.

## Keybindings

Leader is `Space`. Groups like `<leader>d` or `<leader>g` are prefixes only: nothing runs on the prefix itself, so the next key never waits on a timeout. Press the prefix and pause to see the group in which-key.

### Debugging (`<leader>d`)

The debugger UI opens when a session starts and closes when it ends.

| Keys | Action |
|---|---|
| `<leader>db` | Toggle breakpoint |
| `<leader>dB` | Conditional breakpoint |
| `<leader>dc` | Start (pick a launch config in a Telescope list: type to filter, Enter to run) / continue |
| `<leader>dn` | Step over (next) |
| `<leader>di` | Step into |
| `<leader>do` | Step out |
| `<leader>dq` | Stop debugging |
| `<leader>dr` | Open the REPL |
| `<leader>dl` | Run the last configuration again |
| `<leader>de` | Evaluate the expression under the cursor / selection |
| `<leader>du` | Toggle the debugger UI |
| `<leader>dX` | Clear all breakpoints |
| `<leader>dt` / `<leader>dT` | Debug nearest / last Go test (Go buffers) |

### Tests (`<leader>t`, neotest)

| Keys | Action |
|---|---|
| `<leader>tt` | Run nearest test |
| `<leader>tf` | Run the file's tests |
| `<leader>td` | Debug nearest test |
| `<leader>ts` | Toggle test summary |
| `<leader>to` / `<leader>tO` | Test output / toggle output panel |
| `<leader>tw` | Re-run the file's tests on save |
| `<leader>tx` | Stop running tests |

Adapters: Jest, Vitest, Rust, plenary and Go (gotestsum).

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
| `<leader>oi` | Organize imports |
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
| `<leader>To` | Toggle symbol outline (aerial) |
| `<leader>a…` | Avante (AI) |
| `<leader>u` | Undo tree (Mundo) |
| `<leader>m` | Zen mode |
| `<leader>S…` | Sessions: `Sl` load last, `Ss` save, `Sd` delete |

`<C-r>` is Vim's redo (not remapped).

Treesitter text objects, Rust, crates.nvim and Anchor keys are listed in `CLAUDE.md`.

## JavaScript / TypeScript debugging

- Debug a file: `<leader>db` on a line, then `<leader>dc` → **Launch file** (works for `.js` and `.ts`)
- Debug a running app: start it with `node --inspect app.js`, then `<leader>dc` → **Attach to process**
- Debug a Jest/Vitest test: cursor in the test, `<leader>td`

## Go quick start

```bash
mkdir hello && cd hello && go mod init example.com/hello
nvim main.go
```

- Run: `:!go run .`
- Test: open a `_test.go` file, `<leader>tf`
- Debug: `<leader>db` on a line, then `<leader>dc` → **Debug main package** (works from any file; asks which when there are several); step with `<leader>dn` / `<leader>di` / `<leader>do`
- Nothing happens? Read the error with `:Noice history` (errors stay on screen 10 s)
- Debug a test: cursor in the test, `<leader>dt`
