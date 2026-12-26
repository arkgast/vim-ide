local map = vim.keymap.set
local api = vim.api
local lsp = vim.lsp

local deno_markers = { "deno.json", "deno.jsonc", "deno.lock" }
local ts_markers = { "package.json", "tsconfig.json", "jsconfig.json", ".git" }

-- Run a command on the named client attached to the current buffer.
-- Replaces vim.lsp.buf.execute_command(), which is deprecated.
--
-- Sends workspace/executeCommand directly rather than using client:exec_cmd():
-- exec_cmd() refuses commands the server doesn't advertise in
-- executeCommandProvider, and both "pyright.organizeimports" and
-- "_typescript.organizeImports" are private/unadvertised commands.
local function exec_cmd(name, command)
  local client = lsp.get_clients({ bufnr = 0, name = name })[1]
  if not client then
    vim.notify(name .. " is not attached to this buffer", vim.log.levels.WARN)
    return
  end
  client:request("workspace/executeCommand", {
    command = command.command,
    arguments = command.arguments,
  }, nil, 0)
end

-- Apply the named client's source.organizeImports code action.
local function code_action_organize_imports(name)
  local client = lsp.get_clients({ bufnr = 0, name = name })[1]
  if not client then
    vim.notify(name .. " is not attached to this buffer", vim.log.levels.WARN)
    return
  end

  -- position_encoding is required since Neovim 0.11; omitting it warns.
  local params = lsp.util.make_range_params(0, client.offset_encoding)
  params.context = { only = { "source.organizeImports" } }
  local result = lsp.buf_request_sync(0, "textDocument/codeAction", params, 1000)
  if not result or vim.tbl_isempty(result) then
    return
  end
  for _, res in pairs(result) do
    for _, action in pairs(res.result or {}) do
      if action.edit then
        lsp.util.apply_workspace_edit(action.edit, client.offset_encoding)
      end
    end
  end
end

-- TypeScript/JavaScript: ts_ls uses its private command; tsgo and denols
-- expose organize imports as a code action.
local function ts_organize_imports()
  if lsp.get_clients({ bufnr = 0, name = "ts_ls" })[1] then
    exec_cmd("ts_ls", {
      command = "_typescript.organizeImports",
      arguments = { api.nvim_buf_get_name(0) },
      title = "",
    })
  elseif lsp.get_clients({ bufnr = 0, name = "tsgo" })[1] then
    code_action_organize_imports("tsgo")
  else
    code_action_organize_imports("denols")
  end
end

-- Go: Uses gopls code action for source.organizeImports
local function go_organize_imports()
  code_action_organize_imports("gopls")
end

-- Python: pyright's organize imports only sorts, so prefer ruff, which also
-- removes unused imports (conform formatter `ruff_imports`).
local function py_organize_imports()
  local ruff = require("python_venv").bin_or_global(vim.fn.expand("%:p:h"), "ruff")
  if vim.fn.executable(ruff) == 1 then
    require("conform").format({ formatters = { "ruff_imports" }, async = true })
    return
  end
  exec_cmd("pyright", {
    command = "pyright.organizeimports",
    arguments = { vim.uri_from_bufnr(0) },
  })
end

-- C/C++: clangd has no source.organizeImports; apply its include fixes
-- (unused-includes, plus missing-includes when the project's .clangd sets
-- Diagnostics.MissingIncludes). Each kind has a fix-all ("remove all unused
-- includes") once two or more includes are affected, else a single fix.
-- clang-format sorts the includes on save (SortIncludes).
local c_include_codes = { ["unused-includes"] = true, ["missing-includes"] = true }
local function c_organize_imports()
  local client = lsp.get_clients({ bufnr = 0, name = "clangd" })[1]
  if not client then
    vim.notify("clangd is not attached to this buffer", vim.log.levels.WARN)
    return
  end
  local diagnostics = {}
  for _, d in ipairs(vim.diagnostic.get(0)) do
    if c_include_codes[d.code] and d.user_data and d.user_data.lsp then
      table.insert(diagnostics, d.user_data.lsp)
    end
  end
  if #diagnostics == 0 then
    return
  end
  local params = {
    textDocument = lsp.util.make_text_document_params(0),
    range = { start = { line = 0, character = 0 }, ["end"] = { line = api.nvim_buf_line_count(0), character = 0 } },
    context = { diagnostics = diagnostics, only = { "quickfix" } },
  }
  local res = client:request_sync("textDocument/codeAction", params, 1000, 0)
  -- per diagnostic code: the fix-all if offered, else the one single fix
  local chosen = {}
  for _, action in ipairs(res and res.result or {}) do
    local code = action.edit and action.diagnostics and action.diagnostics[1] and action.diagnostics[1].code
    if code and c_include_codes[code] then
      local fix_all = action.title:match("^remove all") or action.title:match("^add all")
      if not chosen[code] or (fix_all and not chosen[code].fix_all) then
        chosen[code] = { edit = action.edit, fix_all = fix_all }
      end
    end
  end
  for _, c in pairs(chosen) do
    lsp.util.apply_workspace_edit(c.edit, client.offset_encoding)
  end
end

local c_filetypes = { "c", "cpp", "objc", "objcpp", "cuda" }
local c_root_markers =
  { "compile_commands.json", "compile_flags.txt", ".clangd", ".git", "CMakeLists.txt", "Makefile", "meson.build" }

-- Universal organize imports function that detects filetype
local function organize_imports()
  local ft = vim.bo.filetype
  if ft == "typescript" or ft == "typescriptreact" or ft == "javascript" or ft == "javascriptreact" then
    ts_organize_imports()
  elseif ft == "go" then
    go_organize_imports()
  elseif ft == "python" then
    py_organize_imports()
  elseif vim.tbl_contains(c_filetypes, ft) then
    c_organize_imports()
  else
    vim.notify("Organize imports not supported for filetype: " .. ft, vim.log.levels.WARN)
  end
end

-- config
local capabilities = require("cmp_nvim_lsp").default_capabilities()
-- workspace/willRenameFiles etc., so renaming a file in nvim-tree lets the
-- server rewrite imports (antosha417/nvim-lsp-file-operations)
local has_file_ops, file_ops = pcall(require, "lsp-file-operations")
if has_file_ops then
  capabilities = vim.tbl_deep_extend("force", capabilities, file_ops.default_capabilities())
end

-- Use LspAttach autocommand to only map the following keys
-- after the language server attaches to the current buffer
vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("UserLspConfig", {}),
  callback = function(ev)
    local bufnr = ev.buf
    local client = vim.lsp.get_client_by_id(ev.data.client_id)

    -- Enable completion triggered by <c-x><c-o>
    vim.bo[bufnr].omnifunc = "v:lua.vim.lsp.omnifunc"

    -- Inlay hints: initialize disabled; toggle per-buffer with <leader>Th
    if client and client:supports_method("textDocument/inlayHint") then
      vim.lsp.inlay_hint.enable(false, { bufnr = bufnr })
    end

    -- Enable codelens if supported (Neovim keeps enabled lenses refreshed)
    if client and client:supports_method("textDocument/codeLens") then
      vim.lsp.codelens.enable(true, { bufnr = bufnr })
    end

    -- Buffer local mappings.
    -- See `:help vim.lsp.*` for documentation on any of the below functions
    local opts = { buffer = bufnr }
    local function o(desc)
      return vim.tbl_extend("force", opts, { desc = desc })
    end
    map("n", "gD", lsp.buf.declaration, o("Go to declaration"))
    map("n", "gd", lsp.buf.definition, o("Go to definition"))
    map("n", "gi", lsp.buf.implementation, o("Go to implementation"))
    map("n", "gr", lsp.buf.references, o("References"))
    map("n", "gt", lsp.buf.type_definition, o("Go to type definition"))
    map("n", "ga", lsp.buf.code_action, o("Code actions"))
    map("n", "<leader>oi", organize_imports, o("Organize imports"))
    map("n", "<leader>rn", lsp.buf.rename, o("Rename symbol"))
    map("n", "<leader>i", lsp.buf.hover, o("Hover"))
    -- Signature help: Neovim's default insert-mode <C-s>. (A normal-mode <C-i>
    -- map also captured <Tab> in most terminals and broke jumplist-forward.)
    vim.keymap.set("n", "<leader>=", function()
      vim.lsp.buf.format({ async = true })
    end, o("Format buffer"))

    -- Inlay hints toggle
    map("n", "<leader>Th", function()
      vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = bufnr }), { bufnr = bufnr })
    end, o("Toggle inlay hints"))

    -- Codelens actions
    if client and client:supports_method("textDocument/codeLens") then
      map("n", "<leader>cl", vim.lsp.codelens.run, o("Run codelens"))
      map("n", "<leader>cL", function()
        vim.lsp.codelens.enable(not vim.lsp.codelens.is_enabled({ bufnr = bufnr }), { bufnr = bufnr })
      end, o("Toggle codelens"))
    end
  end,
})

-- Language servers setup
-- typescript: one server per project, ts_ls (tsserver, TypeScript <= 6) or
-- tsgo (TypeScript 7 native). TS 7 ships no tsserver, so ts_ls cannot run on a
-- project whose own node_modules/typescript is v7+.
--   vim.g.ts_server = "auto" (default) | "ts_ls" | "tsgo"
-- auto picks tsgo when the project has a local tsgo or TypeScript >= 7.
-- Switch at runtime with :TsServer [auto|ts_ls|tsgo].
vim.g.ts_server = vim.g.ts_server or "auto"

local function project_ts_major(root)
  local f = io.open(root .. "/node_modules/typescript/package.json")
  if not f then
    return nil
  end
  local ok, pkg = pcall(vim.json.decode, f:read("*a"))
  f:close()
  return ok and tonumber(((pkg or {}).version or ""):match("^(%d+)")) or nil
end

-- Command for tsgo in this project: local tsgo, else the project's TS 7 `tsc`
-- (same native binary), else a global tsgo (@typescript/native-preview).
local function tsgo_cmd(root)
  local local_tsgo = root .. "/node_modules/.bin/tsgo"
  if vim.fn.executable(local_tsgo) == 1 then
    return { local_tsgo, "--lsp", "--stdio" }
  end
  local local_tsc = root .. "/node_modules/.bin/tsc"
  if (project_ts_major(root) or 0) >= 7 and vim.fn.executable(local_tsc) == 1 then
    return { local_tsc, "--lsp", "--stdio" }
  end
  if vim.fn.executable("tsgo") == 1 then
    return { "tsgo", "--lsp", "--stdio" }
  end
end

local function ts_server_for(root)
  local pref = vim.g.ts_server
  local want
  if pref == "ts_ls" or pref == "tsgo" then
    want = pref
  elseif (project_ts_major(root) or 0) >= 7 or vim.fn.executable(root .. "/node_modules/.bin/tsgo") == 1 then
    want = "tsgo"
  else
    want = "ts_ls"
  end
  if want == "tsgo" and not tsgo_cmd(root) then
    vim.notify_once("tsgo not found for " .. root .. "; using ts_ls", vim.log.levels.WARN)
    want = "ts_ls"
  end
  return want
end

-- root_dir for ts_ls/tsgo: skip Deno projects, then only claim the project if
-- it is assigned to this server.
local function ts_root_dir(server)
  return function(bufnr, on_dir)
    local fname = vim.api.nvim_buf_get_name(bufnr)
    if vim.fs.root(fname, deno_markers) then
      return
    end
    local r = vim.fs.root(fname, ts_markers)
    if r and ts_server_for(r) == server then
      on_dir(r)
    end
  end
end

vim.api.nvim_create_user_command("TsServer", function(o)
  if o.args ~= "" then
    vim.g.ts_server = o.args
  end
  -- disabling stops the clients; re-enabling re-runs root_dir on every buffer
  vim.lsp.enable({ "ts_ls", "tsgo" }, false)
  vim.lsp.enable({ "ts_ls", "tsgo" })
  vim.notify("TypeScript server: " .. vim.g.ts_server)
end, {
  nargs = "?",
  complete = function()
    return { "auto", "ts_ls", "tsgo" }
  end,
  desc = "Choose the TypeScript server (auto | ts_ls | tsgo) and restart",
})

vim.lsp.config.ts_ls = {
  capabilities = capabilities,
  cmd = { "typescript-language-server", "--stdio" },
  root_dir = ts_root_dir("ts_ls"),
  workspace_required = true,
  filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
  settings = {
    -- Function/method completions insert `fn(${1:arg})` snippets. nvim-autopairs'
    -- cmp hook sees the `(` in the resolved item and skips adding its own `()`.
    completions = { completeFunctionCalls = true },
    typescript = {
      inlayHints = {
        includeInlayParameterNameHints = "all", -- 'none' | 'literals' | 'all'
        includeInlayParameterNameHintsWhenArgumentMatchesName = true,
        includeInlayEnumMemberValueHints = true,
        includeInlayFunctionParameterTypeHints = true,
        includeInlayFunctionLikeReturnTypeHints = true,
        includeInlayPropertyDeclarationTypeHints = true,
        includeInlayVariableTypeHints = true,
        includeInlayVariableTypeHintsWhenTypeMatchesName = false,
      },
    },
    javascript = {
      inlayHints = {
        includeInlayParameterNameHints = "all",
        includeInlayParameterNameHintsWhenArgumentMatchesName = true,
        includeInlayEnumMemberValueHints = true,
        includeInlayFunctionParameterTypeHints = true,
        includeInlayFunctionLikeReturnTypeHints = true,
        includeInlayPropertyDeclarationTypeHints = true,
        includeInlayVariableTypeHints = true,
        includeInlayVariableTypeHintsWhenTypeMatchesName = false,
      },
    },
  },
}

-- tsgo speaks LSP natively and takes VS Code-style settings.
local tsgo_lang_settings = {
  suggest = { completeFunctionCalls = true },
  inlayHints = {
    parameterNames = { enabled = "all", suppressWhenArgumentMatchesName = false },
    parameterTypes = { enabled = true },
    variableTypes = { enabled = true, suppressWhenTypeMatchesName = true },
    propertyDeclarationTypes = { enabled = true },
    functionLikeReturnTypes = { enabled = true },
    enumMemberValues = { enabled = true },
  },
}
vim.lsp.config.tsgo = {
  capabilities = capabilities,
  cmd = function(dispatchers, config)
    return vim.lsp.rpc.start(tsgo_cmd(config.root_dir) or { "tsgo", "--lsp", "--stdio" }, dispatchers)
  end,
  root_dir = ts_root_dir("tsgo"),
  workspace_required = true,
  filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
  settings = {
    typescript = tsgo_lang_settings,
    javascript = tsgo_lang_settings,
  },
}

-- eslint: vscode-eslint-language-server (vscode-langservers-extracted).
-- nvim-lspconfig's lsp/eslint.lua supplies cmd (prefers the project's
-- node_modules/.bin), root detection (only projects with an eslint config),
-- workspace folder and Yarn PnP handling, and :LspEslintFixAll.
vim.lsp.config.eslint = {
  capabilities = capabilities,
  settings = {
    -- conform/prettier formats; keep eslint out of vim.lsp.buf.format()
    format = false,
  },
}

vim.lsp.config.denols = {
  capabilities = capabilities,
  cmd = { "deno", "lsp" },
  root_markers = deno_markers,
  workspace_required = true,
  filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
  settings = {
    deno = {
      enable = true,
      lint = true,
      unstable = true,
      suggest = { completeFunctionCalls = true },
      codeLens = {
        implementations = true,
        references = true,
        referencesAllFunctions = true,
      },
      inlayHints = {
        parameterNames = { enabled = "all" }, -- 'none' | 'literals' | 'all'
        parameterTypes = { enabled = true },
        variableTypes = { enabled = true },
        propertyDeclarationTypes = { enabled = true },
        functionLikeReturnTypes = { enabled = true },
        enumMemberValues = { enabled = true },
      },
    },
  },
  init_options = {
    lint = true,
    unstable = true,
  },
  handlers = {
    -- Filter "React must be in scope" (TS 2686) for Preact/Fresh projects.
    ["textDocument/publishDiagnostics"] = function(err, result, ctx, config)
      if result and result.diagnostics then
        result.diagnostics = vim.tbl_filter(function(d)
          return d.code ~= 2686
        end, result.diagnostics)
      end
      return vim.lsp.handlers["textDocument/publishDiagnostics"](err, result, ctx, config)
    end,
  },
}

vim.lsp.config.tailwindcss = {
  capabilities = capabilities,
  cmd = { "tailwindcss-language-server", "--stdio" },
  root_markers = { "tailwind.config.js", "tailwind.config.ts", "tailwind.config.cjs", ".git" },
  workspace_required = true,
  filetypes = { "html", "htmldjango", "css", "scss", "javascriptreact", "typescriptreact" },
}

-- go
vim.lsp.config.gopls = {
  capabilities = capabilities,
  cmd = { "gopls" },
  root_markers = { "go.work", "go.mod", ".git" },
  workspace_required = true,
  settings = {
    gopls = {
      analyses = {
        unusedparams = true,
      },
      staticcheck = true,
      gofumpt = true,
      hints = {
        assignVariableTypes = true,
        compositeLiteralFields = true,
        compositeLiteralTypes = true,
        constantValues = true,
        functionTypeParameters = true,
        parameterNames = true,
        rangeVariableTypes = true,
      },
      codelenses = {
        gc_details = true,
        generate = true,
        regenerate_cgo = true,
        tidy = true,
        upgrade_dependency = true,
        vendor = true,
      },
    },
  },
  filetypes = { "go", "gomod", "gowork", "gotmpl" },
}

-- python
local py_root_markers = {
  "pyrightconfig.json",
  "pyproject.toml",
  "setup.py",
  "setup.cfg",
  "requirements.txt",
  "Pipfile",
  "manage.py", -- Django
  ".git",
}

vim.lsp.config.pyright = {
  capabilities = capabilities,
  cmd = { "pyright-langserver", "--stdio" },
  root_markers = py_root_markers,
  workspace_required = true,
  before_init = function(_, config)
    -- Assign in place (client.settings is this same table) and always assign,
    -- so a path found for one project never leaks into the next.
    -- Without a pythonPath pyright uses the first `python` on PATH and
    -- reports every third-party import (django, ...) as unresolved.
    config.settings.python.pythonPath = require("python_venv").python(config.root_dir)
  end,
  filetypes = { "python" },
  settings = {
    python = {
      analysis = {
        autoSearchPaths = true,
        useLibraryCodeForTypes = true,
        diagnosticMode = "workspace",
        inlayHints = {
          variableTypes = true,
          functionReturnTypes = true,
          callArgumentNames = true,
          parameterTypes = true,
        },
      },
    },
  },
}

-- ruff: Python linting (and quick fixes) from the language server, like
-- eslint for JS/TS. Formatting stays with black via conform; hover is left
-- to pyright.
vim.lsp.config.ruff = {
  capabilities = capabilities,
  -- The project's own ruff (pinned version) when its venv has one.
  cmd = function(dispatchers, config)
    local ruff = require("python_venv").bin_or_global(config.root_dir, "ruff")
    return vim.lsp.rpc.start({ ruff, "server" }, dispatchers, { cwd = config.root_dir })
  end,
  root_markers = { "pyproject.toml", "ruff.toml", ".ruff.toml", unpack(py_root_markers) },
  workspace_required = true,
  filetypes = { "python" },
  on_attach = function(client)
    client.server_capabilities.hoverProvider = false
  end,
}

-- solidity
vim.lsp.config.solidity = {
  capabilities = capabilities,
  cmd = { "nomicfoundation-solidity-language-server", "--stdio" },
  root_markers = {
    "hardhat.config.js",
    "hardhat.config.ts",
    "hardhat.config.cjs",
    "foundry.toml",
    "forge.toml",
    ".git",
  },
  workspace_required = true,
  settings = {
    solidity = {
      includePath = {
        "node_modules",
        "lib",
        "contracts",
        "test",
        "script",
        "src",
      },
      compilerOptimization = {
        enabled = true,
        runs = 200,
      },
    },
  },
  filetypes = { "solidity" },
}

-- clangd
vim.lsp.config.clangd = {
  capabilities = capabilities,
  cmd = { "clangd" },
  -- In priority order: build files come after .git, so a git repo roots at
  -- the repo (not at a nested CMakeLists.txt) and a project without git
  -- still gets clangd.
  root_markers = c_root_markers,
  workspace_required = true,
  filetypes = c_filetypes,
  -- clangd takes no LSP settings: inlay hints (designators, parameter names,
  -- deduced types), clang-tidy and include diagnostics are on by default and
  -- are tuned per project in .clangd / .clang-tidy.
}

-- cmake (neocmakelsp; completion needs snippetSupport, which cmp provides)
vim.lsp.config.neocmake = {
  capabilities = capabilities,
  cmd = { "neocmakelsp", "stdio" },
  root_markers = { ".neocmake.toml", "CMakePresets.json", ".git" },
  workspace_required = true,
  filetypes = { "cmake" },
}

-- c#
vim.lsp.config.csharp_ls = {
  capabilities = capabilities,
  cmd = { "csharp-ls" },
  root_markers = { "*.sln", "*.csproj", ".git" },
  workspace_required = true,
  filetypes = { "cs" },
}

-- lua
vim.lsp.config.lua_ls = {
  capabilities = capabilities,
  cmd = { "lua-language-server" },
  root_markers = {
    ".luarc.json",
    ".luarc.jsonc",
    ".luacheckrc",
    ".stylua.toml",
    "stylua.toml",
    "selene.toml",
    "selene.yml",
    ".git",
  },
  settings = {
    Lua = {
      runtime = {
        version = "LuaJIT",
      },
      diagnostics = {
        globals = { "vim" },
      },
      workspace = {
        library = vim.api.nvim_get_runtime_file("", true),
        checkThirdParty = false,
      },
      telemetry = {
        enable = false,
      },
      format = {
        enable = false, -- Use stylua via conform.nvim instead
      },
      hint = {
        enable = true,
        setType = true,
        paramType = true,
        paramName = "All", -- 'All' | 'Literal' | 'Disable'
        semicolon = "All",
        arrayIndex = "Auto", -- 'Auto' | 'Enable' | 'Disable'
      },
      codeLens = {
        enable = true,
      },
    },
  },
  filetypes = { "lua" },
}

-- Enable all configured language servers
-- Note: rust_analyzer is configured via rustaceanvim plugin
vim.lsp.enable({
  "ts_ls",
  "tsgo",
  "eslint",
  "denols",
  "tailwindcss",
  "gopls",
  "pyright",
  "ruff",
  "solidity",
  "clangd",
  "neocmake",
  "csharp_ls",
  "lua_ls",
})

-- Create global OrganizeImports command
vim.api.nvim_create_user_command("OrganizeImports", organize_imports, {
  desc = "Organize imports for current buffer (TypeScript/JavaScript/Go/Python/C/C++)",
})
