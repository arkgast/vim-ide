require("neotest").setup({
  adapters = {
    require("neotest-jest")({
      jestCommand = "npx jest --",
      env = { CI = true },
    }),
    require("neotest-vitest"),
    require("rustaceanvim.neotest"),
    require("neotest-plenary"),
    -- gotestsum writes the JSON results to a file, which is more reliable than
    -- parsing `go test -json` from stdout
    require("neotest-golang")({ runner = "gotestsum" }),
    -- pytest when the project has it, else unittest; the project venv's
    -- python (same lookup as pyright); <leader>td debugs through debugpy
    require("neotest-foundry"),
    require("neotest-python")({
      python = function(root)
        return require("python_venv").python(root) or "python3"
      end,
    }),
  },
  status = { virtual_text = true },
  output = { open_on_run = true },
  quickfix = { enabled = false },
  icons = {
    running_animated = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" },
  },
})

local neotest = require("neotest")
local map = vim.keymap.set
map("n", "<leader>tt", function()
  neotest.run.run()
end, { desc = "Test nearest" })
map("n", "<leader>tf", function()
  neotest.run.run(vim.fn.expand("%"))
end, { desc = "Test file" })
map("n", "<leader>td", function()
  -- Foundry has no DAP adapter: its own debugger, in a terminal.
  if vim.bo.filetype == "solidity" then
    require("plugins.foundry").debug_nearest()
    return
  end
  neotest.run.run({ strategy = "dap" })
end, { desc = "Debug nearest test" })
map("n", "<leader>ts", function()
  neotest.summary.toggle()
end, { desc = "Toggle test summary" })
map("n", "<leader>to", function()
  neotest.output.open({ enter = true, auto_close = true })
end, { desc = "Test output" })
map("n", "<leader>tO", function()
  neotest.output_panel.toggle()
end, { desc = "Toggle output panel" })
map("n", "<leader>tw", function()
  neotest.watch.toggle(vim.fn.expand("%"))
end, { desc = "Toggle watch file" })
map("n", "<leader>tx", function()
  neotest.run.stop()
end, { desc = "Stop running test" })
