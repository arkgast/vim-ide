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

-- Organize imports functions for different language servers
-- TypeScript/JavaScript: Uses ts_ls execute command
local function ts_organize_imports()
  exec_cmd("ts_ls", {
    command = "_typescript.organizeImports",
    arguments = { api.nvim_buf_get_name(0) },
    title = "",
  })
end

-- Go: Uses gopls code action for source.organizeImports
local function go_organize_imports()
  local client = lsp.get_clients({ bufnr = 0, name = "gopls" })[1]
  if not client then
    vim.notify("gopls is not attached to this buffer", vim.log.levels.WARN)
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

-- Python: Uses Pyright's organize imports command
local function py_organize_imports()
  exec_cmd("pyright", {
    command = "pyright.organizeimports",
    arguments = { vim.uri_from_bufnr(0) },
  })
end

-- Universal organize imports function that detects filetype
local function organize_imports()
  local ft = vim.bo.filetype
  if ft == "typescript" or ft == "typescriptreact" or ft == "javascript" or ft == "javascriptreact" then
    ts_organize_imports()
  elseif ft == "go" then
    go_organize_imports()
  elseif ft == "python" then
    py_organize_imports()
  else
    vim.notify("Organize imports not supported for filetype: " .. ft, vim.log.levels.WARN)
  end
end

-- config
local capabilities = require("cmp_nvim_lsp").default_capabilities()

-- Use LspAttach autocommand to only map the following keys
-- after the language server attaches to the current buffer
vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("UserLspConfig", {}),
  callback = function(ev)
    local bufnr = ev.buf
    local client = vim.lsp.get_client_by_id(ev.data.client_id)

    -- Enable completion triggered by <c-x><c-o>
    vim.bo[bufnr].omnifunc = "v:lua.vim.lsp.omnifunc"

    -- Inlay hints: initialize disabled; toggle per-buffer with <leader>th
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
    map("n", "gD", lsp.buf.declaration, opts)
    map("n", "gd", lsp.buf.definition, opts)
    map("n", "gi", lsp.buf.implementation, opts)
    map("n", "gr", lsp.buf.references, opts)
    map("n", "gt", lsp.buf.type_definition, opts)
    map("n", "ga", lsp.buf.code_action, opts)
    map("n", "<leader>oi", organize_imports, opts)
    map("n", "<leader>rn", lsp.buf.rename, opts)
    map("n", "<leader>i", lsp.buf.hover, opts)
    -- Signature help: Neovim's default insert-mode <C-s>. (A normal-mode <C-i>
    -- map also captured <Tab> in most terminals and broke jumplist-forward.)
    vim.keymap.set("n", "<leader>=", function()
      vim.lsp.buf.format({ async = true })
    end, opts)

    -- Inlay hints toggle
    map("n", "<leader>th", function()
      vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = bufnr }), { bufnr = bufnr })
    end, opts)

    -- Codelens actions
    if client and client:supports_method("textDocument/codeLens") then
      map("n", "<leader>cl", vim.lsp.codelens.run, opts)
      map("n", "<leader>cL", function()
        vim.lsp.codelens.enable(not vim.lsp.codelens.is_enabled({ bufnr = bufnr }), { bufnr = bufnr })
      end, opts)
    end
  end,
})

-- Language servers setup
-- typescript
vim.lsp.config.ts_ls = {
  capabilities = capabilities,
  cmd = { "typescript-language-server", "--stdio" },
  commands = {
    OrganizeImports = {
      ts_organize_imports,
      description = "Organize TypeScript/JavaScript Imports",
    },
  },
  root_dir = function(bufnr, on_dir)
    local fname = vim.api.nvim_buf_get_name(bufnr)
    if vim.fs.root(fname, deno_markers) then
      return
    end
    local r = vim.fs.root(fname, ts_markers)
    if r then
      on_dir(r)
    end
  end,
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
  filetypes = { "html", "css", "scss", "javascriptreact", "typescriptreact" },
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
  commands = {
    OrganizeImports = {
      go_organize_imports,
      description = "Organize Go Imports",
    },
  },
  filetypes = { "go", "gomod", "gowork", "gotmpl" },
}

-- python
vim.lsp.config.pyright = {
  capabilities = capabilities,
  cmd = { "pyright-langserver", "--stdio" },
  root_markers = { "pyrightconfig.json", "pyproject.toml", "setup.py", "setup.cfg", "requirements.txt", ".git" },
  workspace_required = true,
  commands = {
    OrganizeImports = {
      py_organize_imports,
      description = "Organize Python Imports",
    },
  },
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
  root_markers = { "compile_commands.json", "compile_flags.txt", ".clangd", ".git" },
  workspace_required = true,
  filetypes = { "c", "cpp", "objc", "objcpp", "cuda" },
  settings = {
    clangd = {
      InlayHints = {
        Designators = true,
        Enabled = true,
        ParameterNames = true,
        DeducedTypes = true,
      },
    },
  },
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
  "denols",
  "tailwindcss",
  "gopls",
  "pyright",
  "solidity",
  "clangd",
  "csharp_ls",
  "lua_ls",
})

-- Create global OrganizeImports command
vim.api.nvim_create_user_command("OrganizeImports", organize_imports, {
  desc = "Organize imports for current buffer (TypeScript/JavaScript/Go/Python)",
})
