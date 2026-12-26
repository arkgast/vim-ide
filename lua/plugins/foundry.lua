-- Foundry (Solidity) test debugging. There is no DAP adapter for the EVM:
-- Foundry's debugger is a terminal UI (`forge test --debug`), which needs a
-- single matching test, so these keys pick the test function under the
-- cursor and open the debugger in a terminal tab at the Foundry root.
--   <leader>dt / <leader>dT (Solidity buffers): debug nearest / last test,
--   like Go's and Python's; neotest's <leader>td calls debug_nearest() here.
--   <leader>dc (Solidity buffers): instead of nvim-dap's "No configuration
--   found for `solidity`" (there is no DAP adapter to configure), a list
--   like the other languages' launch configs: test at cursor, a test in
--   this file, last test. With a DAP session running it continues it.
local M = {}

local last -- { root, file, contract, test } of the last debugged test

local function foundry_root(path)
  return vim.fs.root(path, { "foundry.toml" })
end

-- Test function (`test...` / `invariant...`) and contract around the cursor.
local function nearest_test()
  local ok, node = pcall(vim.treesitter.get_node)
  if not ok then
    return nil
  end
  local test, contract
  while node do
    local kind = node:type()
    if kind == "function_definition" and not test then
      local name = node:field("name")[1]
      local text = name and vim.treesitter.get_node_text(name, 0)
      if text and (text:match("^test") or text:match("^invariant")) then
        test = text
      end
    elseif kind == "contract_declaration" then
      local name = node:field("name")[1]
      contract = name and vim.treesitter.get_node_text(name, 0)
      break
    end
    node = node:parent()
  end
  if test and contract then
    return { test = test, contract = contract }
  end
end

local function run(t)
  local cmd = {
    "forge",
    "test",
    "--debug",
    "--match-path",
    t.file,
    "--match-contract",
    "^" .. t.contract .. "$",
    -- forge matches the signature, `test_Foo()`: anchor on the "(".
    "--match-test",
    "^" .. t.test .. "\\(",
  }
  -- A tab, not a split: the debugger refuses to draw in a small window.
  vim.cmd.tabnew()
  local buf = vim.api.nvim_get_current_buf()
  vim.fn.jobstart(cmd, {
    term = true,
    cwd = t.root,
    on_exit = function(_, code)
      -- Quitting the debugger (q) closes the tab; a failure stays to be read.
      if code == 0 and vim.api.nvim_buf_is_valid(buf) then
        vim.api.nvim_buf_delete(buf, { force = true })
      end
    end,
  })
  vim.cmd.startinsert()
end

function M.debug_nearest()
  local file = vim.api.nvim_buf_get_name(0)
  local root = foundry_root(file)
  if not root then
    vim.notify("No foundry.toml above " .. file .. " (Foundry's debugger only)", vim.log.levels.WARN)
    return
  end
  local t = nearest_test()
  if not t then
    vim.notify("Cursor is not inside a test function (test*/invariant*)", vim.log.levels.WARN)
    return
  end
  t.root, t.file = root, vim.fs.relpath(root, file) or file
  last = t
  run(t)
end

-- Every test function in the buffer, as { test, contract }.
local tests_query = [[
  (contract_declaration
    name: (_) @contract
    body: (contract_body (function_definition name: (_) @test)))
]]
local function file_tests()
  local ok, parser = pcall(vim.treesitter.get_parser, 0, "solidity")
  if not ok or not parser then
    return {}
  end
  local query = vim.treesitter.query.parse("solidity", tests_query)
  local tests = {}
  for _, match in query:iter_matches(parser:parse()[1]:root(), 0, 0, -1) do
    local t = {}
    for id, nodes in pairs(match) do
      t[query.captures[id]] = vim.treesitter.get_node_text(nodes[1], 0)
    end
    if t.test and (t.test:match("^test") or t.test:match("^invariant")) then
      table.insert(tests, t)
    end
  end
  return tests
end

function M.debug_in_file()
  local file = vim.api.nvim_buf_get_name(0)
  local root = foundry_root(file)
  if not root then
    vim.notify("No foundry.toml above " .. file .. " (Foundry's debugger only)", vim.log.levels.WARN)
    return
  end
  local tests = file_tests()
  if #tests == 0 then
    vim.notify("No test functions (test*/invariant*) in this file", vim.log.levels.WARN)
    return
  end
  vim.ui.select(tests, {
    prompt = "Debug Foundry test:",
    format_item = function(t)
      return t.contract .. "." .. t.test
    end,
  }, function(t)
    if t then
      t.root, t.file = root, vim.fs.relpath(root, file) or file
      last = t
      run(t)
    end
  end)
end

local choices = {
  {
    name = "Debug test at cursor",
    run = function()
      M.debug_nearest()
    end,
  },
  {
    name = "Debug a test in this file…",
    run = function()
      M.debug_in_file()
    end,
  },
  {
    name = "Debug last test",
    run = function()
      M.debug_last()
    end,
  },
}

-- <leader>dc in Solidity buffers: continue a running DAP session, else the
-- Foundry choices (there are no dap.configurations.solidity to pick from).
function M.continue()
  local ok, dap = pcall(require, "dap")
  if ok and dap.session() then
    dap.continue()
    return
  end
  vim.ui.select(choices, {
    prompt = "Foundry debugger:",
    format_item = function(c)
      return c.name
    end,
  }, function(c)
    if c then
      c.run()
    end
  end)
end

function M.debug_last()
  if not last then
    vim.notify("No Foundry test debugged yet (<leader>dt)", vim.log.levels.WARN)
    return
  end
  run(last)
end

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("foundry_debug", { clear = true }),
  pattern = "solidity",
  callback = function(args)
    local opts = { buffer = args.buf }
    vim.keymap.set(
      "n",
      "<leader>dt",
      M.debug_nearest,
      vim.tbl_extend("force", opts, { desc = "Debug nearest Foundry test" })
    )
    vim.keymap.set("n", "<leader>dT", M.debug_last, vim.tbl_extend("force", opts, { desc = "Debug last Foundry test" }))
    vim.keymap.set(
      "n",
      "<leader>dc",
      M.continue,
      vim.tbl_extend("force", opts, { desc = "Foundry debugger / continue" })
    )
  end,
})

return M
