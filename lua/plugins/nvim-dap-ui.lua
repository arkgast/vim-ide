local dap, dapui = require("dap"), require("dapui")

dapui.setup({
  icons = { expanded = "▾", collapsed = "▸" },
  mappings = {
    -- Use a table to apply multiple mappings
    expand = { "<CR>", "<2-LeftMouse>" },
    open = "o",
    remove = "d",
    edit = "e",
    repl = "r",
  },
  sidebar = {
    open_on_start = true,
    elements = {
      -- You can change the order of elements in the sidebar
      "scopes",
      "breakpoints",
      "stacks",
      "watches",
    },
    width = 40,
    position = "left", -- Can be "left" or "right"
  },
  tray = {
    open_on_start = true,
    elements = { "repl" },
    height = 10,
    position = "bottom", -- Can be "bottom" or "top"
  },
})

dap.listeners.after.event_initialized["dapui_config"] = function()
  dapui.open()
end
dap.listeners.before.event_terminated["dapui_config"] = function()
  dapui.close()
end
dap.listeners.before.event_exited["dapui_config"] = function()
  dapui.close()
end

-- keymaps: <leader>d is the debug prefix only (nothing is mapped to
-- <leader>d itself, so the second key never waits on a timeout)
local function map(mode, lhs, rhs, desc)
  vim.keymap.set(mode, lhs, rhs, { silent = true, desc = desc })
end

map("n", "<leader>db", dap.toggle_breakpoint, "Toggle breakpoint")
map("n", "<leader>dB", function()
  dap.set_breakpoint(vim.fn.input("Breakpoint condition: "))
end, "Conditional breakpoint")
map("n", "<leader>dc", dap.continue, "Start / continue")
map("n", "<leader>dn", dap.step_over, "Step over (next)")
map("n", "<leader>di", dap.step_into, "Step into")
map("n", "<leader>do", dap.step_out, "Step out")
map("n", "<leader>dq", dap.terminate, "Stop debugging")
map("n", "<leader>dr", dap.repl.open, "Open REPL")
map("n", "<leader>dl", dap.run_last, "Run last")
map("n", "<leader>dX", dap.clear_breakpoints, "Clear all breakpoints")
map("n", "<leader>du", dapui.toggle, "Toggle debugger UI")
map({ "n", "x" }, "<leader>de", dapui.eval, "Evaluate under cursor / selection")
