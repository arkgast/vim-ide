-- JavaScript/TypeScript debugging with Microsoft's js-debug, run as a
-- standalone DAP server (built by lazy, see plugins.lua). nvim-dap starts it
-- on a free port and handles the child sessions it opens for each process.
-- Node 22.18+ runs .ts files natively (type stripping), so "Launch file" works
-- for TypeScript too; enums and namespaces need --experimental-transform-types.
local dap = require("dap")

local server = vim.fn.stdpath("data") .. "/lazy/vscode-js-debug/dist/src/dapDebugServer.js"

dap.adapters["pwa-node"] = {
  type = "server",
  host = "localhost",
  port = "${port}",
  executable = { command = "node", args = { server, "${port}" } },
}

local configs = {
  {
    type = "pwa-node",
    request = "launch",
    name = "Launch file",
    program = "${file}",
    cwd = "${workspaceFolder}",
    sourceMaps = true,
    skipFiles = { "<node_internals>/**" },
  },
  {
    type = "pwa-node",
    request = "attach",
    name = "Attach to process",
    processId = require("dap.utils").pick_process,
    cwd = "${workspaceFolder}",
    sourceMaps = true,
    skipFiles = { "<node_internals>/**" },
  },
}

for _, language in ipairs({ "javascript", "javascriptreact", "typescript", "typescriptreact" }) do
  dap.configurations[language] = configs
end
