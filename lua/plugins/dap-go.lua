-- Go debugging via Delve (`dlv` on PATH, installed by setup.sh). Registers the
-- `go` DAP adapter and launch configurations (file, package, test, attach), so
-- the generic dap keymaps in nvim-dap-ui.lua (<leader>b, <leader>dc, ...) work.
local dap_go = require("dap-go")

dap_go.setup()

local function set_test_keymaps(bufnr)
  vim.keymap.set("n", "<leader>dt", dap_go.debug_test, { buffer = bufnr, desc = "Debug nearest Go test" })
  vim.keymap.set("n", "<leader>dT", dap_go.debug_last_test, { buffer = bufnr, desc = "Debug last Go test" })
end

-- The plugin loads on the first Go buffer (ft = "go"), so map that one too.
set_test_keymaps(vim.api.nvim_get_current_buf())
vim.api.nvim_create_autocmd("FileType", {
  pattern = "go",
  callback = function(args)
    set_test_keymaps(args.buf)
  end,
})
