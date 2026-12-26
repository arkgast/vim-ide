# Plugins: lazy.nvim bootstraps itself on first start (see init.lua), then
#   nvim --headless -c "Lazy! sync" -c "qa"

# mongo tools - https://www.mongodb.com/docs/database-tools/installation/installation-macos/
brew tap mongodb/brew
brew install mongodb-database-tools
brew upgrade mongodb-database-tools

# Toolchains installed manually:
#   Node via nvm (https://github.com/nvm-sh/nvm),
#   .NET SDK for csharp-ls (https://dotnet.microsoft.com/download)
# Rust
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh

# install ohmyposh
brew install jandedobbeleer/oh-my-posh/oh-my-posh

# install zoxide -> cd
cargo install zoxide --locked

# Neovim (Homebrew stable, 0.12+ required). To update, see "Updating Neovim"
# in CLAUDE.md: brew upgrade neovim, then sync plugins and parsers.
brew install neovim
brew install lua

# install dependency tools
brew install ripgrep
brew install fd
brew install fzf
brew install eza # ls
brew install bat # cat
brew install uv  # Python tools (ruff, black, djlint, ...) and the pynvim host

# languages support
# npm -g installs are per Node version under nvm: run these with the Node that
# Neovim will see (`nvm alias default <version>` first), or ts_ls etc. won't be on PATH.
# When upgrading Node, carry the global packages (pyright, ts_ls, eslint, tailwind,
# solidity LS, prettierd, ...) over to the new version:
#   nvm install <new> --reinstall-packages-from=<old> && nvm alias default <new>

## Typescript
# Pin TypeScript 6: typescript@latest is TS 7, which ships no tsserver, and
# typescript-language-server (ts_ls) needs tsserver.
npm i -g typescript@6 typescript-language-server
# tsgo (TypeScript 7 native language server). Projects on TS 7 use their own
# node_modules copy automatically; this global one backs `:TsServer tsgo`.
npm i -g @typescript/native-preview
# ESLint language server (vscode-eslint-language-server). ESLint itself and its
# config come from each project.
npm i -g vscode-langservers-extracted
# JS/TS debugger: nothing to install here. lazy.nvim builds Microsoft's
# js-debug (lua/plugins.lua) with npm on first install (~4 min); it then runs
# on the default Node. Node 22.18+ is needed to debug .ts files directly.
npm install -g @fsouza/prettierd prettier

## Deno (denols, deno fmt/lint)
brew install deno

## JSON
npm i -g fixjson

## Solidity
npm install @nomicfoundation/solidity-language-server -g
# solhint (nvim-lint): lints projects that have a .solhint.json
npm i -g solhint
# forge fmt (conform), forge test (neotest-foundry), forge test --debug
# (<leader>dt) — Foundry: install manually, see https://getfoundry.sh
#   curl -L https://foundry.paradigm.xyz | bash && foundryup

# Lua
brew install lua-language-server
brew install stylua
# Homebrew's bottle, not `luarocks install luacheck`: luarocks builds it for
# brew `lua` (5.5), where luacheck 1.2.0 crashes ("attempt to assign to const
# variable"); the bottle is patched for it.
brew install luacheck

# Rust
rustup component add rust-analyzer
rustup component add rustfmt
rustup component add clippy
# Debugger: rustaceanvim uses `codelldb` from PATH, else `lldb-dap`; the C/C++
# configs (lua/plugins/dap-cpp.lua) use `lldb-dap`. Xcode ships it but not on PATH:
mkdir -p ~/.local/bin
ln -sf "$(xcrun -f lldb-dap)" ~/.local/bin/lldb-dap

cargo install cargo-watch

# Solana CLI — install manually, see official docs:
#   https://docs.anza.xyz/cli/install
# After install, ensure ~/.local/share/solana/install/active_release/bin is in PATH.

# Anchor — install via avm (Anchor Version Manager) once Solana is on PATH:
#   cargo install --git https://github.com/coral-xyz/anchor avm --force
#   avm install latest && avm use latest

# CSharp
dotnet tool install --global csharp-ls

# Python (pyright: types/LSP, ruff: lint LSP, black: format, djlint: Django
# templates, debugpy: debugger, its `debugpy-adapter` is what nvim-dap runs)
npm i -g pyright
uv tool install ruff
uv tool install black
uv tool install djlint
uv tool install debugpy

# Go
# Homebrew's Go only (oh-my-posh depends on it too). Don't also install the
# go.dev .pkg: it lands in /usr/local/go, shadows this one on PATH and gets old.
# `go install` puts binaries in $(go env GOPATH)/bin (~/go/bin), which must be
# on PATH; rebuild them after a major Go upgrade by re-running these lines.
brew install go
## Language Server
go install golang.org/x/tools/gopls@latest
## Linter
go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@latest
## Formatters (conform: goimports, then gofumpt)
go install golang.org/x/tools/cmd/goimports@latest
go install mvdan.cc/gofumpt@latest
## Debugger (nvim-dap-go)
go install github.com/go-delve/delve/cmd/dlv@latest
## Test runner for neotest-golang
go install gotest.tools/gotestsum@latest

## Protobuf

### Plugins
go install google.golang.org/protobuf/cmd/protoc-gen-go@v1.28
go install google.golang.org/grpc/cmd/protoc-gen-go-grpc@v1.2

### Language server (CLI only: no proto LSP is configured in Neovim)
go install github.com/bufbuild/buf-language-server/cmd/bufls@latest

# C/C++: clangd, clang-format, clang-tidy (add "$(brew --prefix llvm)/bin" to
# PATH, llvm is keg-only); debugger is lldb-dap (see Rust above).
# Per project, clangd needs compile_commands.json in the root, see CLAUDE.md.
brew install llvm cmake neocmakelsp
# offline CMake reference: :CMakeDoc, <leader>cD in CMake files, :Man cmake-commands
brew install cmake-docs
# compile_commands.json for Makefile projects: `bear -- make`
brew install bear

# Tailwind
npm install -g @tailwindcss/language-server

# Nginx
uv tool install nginxfmt

# YAML
brew install yq # conform yaml formatter

# checkhealth (the Python provider is the pynvim host at the end of this file)
npm i -g neovim
brew install tree-sitter-cli # nvim-treesitter (main) builds parsers with it; not from npm

# fonts
# https://www.nerdfonts.com/font-downloads
brew install --cask font-dejavu-sans-mono-nerd-font

# AI (avante.nvim -> Ollama at localhost:11434)
brew install ollama
ollama pull qwen2.5-coder:14b

# Writing/lint CLIs (not wired into the Neovim config)
npm i -g write-good
uv tool install codespell
uv tool install yamllint

npm install -g @commitlint/{config-conventional,cli}
npm install -g commitlint-format-json

# Python provider for Neovim (vim-mundo); g.python3_host_prog points here
uv venv --python 3.13 ~/.local/share/nvim/python-host
uv pip install --python ~/.local/share/nvim/python-host/bin/python pynvim
