-- Lua debugging through osv (one-small-step-for-vimkind), a DAP server that
-- runs inside the Neovim being debugged. Registers the `nlua` adapter and
-- launch configs, so the generic dap keymaps in nvim-dap-ui.lua
-- (<leader>db, <leader>dc, ...) work:
--   Launch file: runs the current file in a fresh headless Neovim (LuaJIT,
--     with this project's lua/ on the runtimepath) and attaches to it
--   Attach to Neovim: a running instance that started the server with
--     <leader>dL (this config, plugins, autocmds, ...)
local dap = require("dap")

local attach_port = 8086
local osv_dir = vim.fn.stdpath("data") .. "/lazy/one-small-step-for-vimkind"
local launched -- the headless Neovim of the current "Launch file" session

local function free_port()
  local tcp = assert(vim.uv.new_tcp())
  tcp:bind("127.0.0.1", 0)
  local port = tcp:getsockname().port
  tcp:close()
  return port
end

dap.adapters.nlua = function(callback, config)
  if not config.program then
    callback({ type = "server", host = "127.0.0.1", port = config.port or attach_port })
    return
  end
  local port = free_port()
  -- --clean: no user config, so the script runs alone; blocking: the server
  -- holds Neovim until we attach, so breakpoints are set before the file runs.
  -- osv prints "Server started on port N" once it listens. (Probing the
  -- port instead would not do: osv takes the first connection as its client.)
  -- The message can arrive split over several reads, so match the total.
  local ready, received = false, ""
  local function on_output(_, data)
    received = received .. (data or "")
    if not ready and received:find("Server started on port", 1, true) then
      ready = true
      vim.schedule(function()
        callback({ type = "server", host = "127.0.0.1", port = port })
      end)
    end
  end
  launched = vim.system({
    "nvim",
    "--headless",
    "--clean",
    "--cmd",
    "set rtp^=" .. vim.fn.fnameescape(osv_dir) .. "," .. vim.fn.fnameescape(config.cwd),
    "--cmd",
    ("lua require('osv').launch({ port = %d, blocking = true })"):format(port),
    "-c",
    "luafile " .. vim.fn.fnameescape(config.program),
    "-c",
    "qa!",
  }, { cwd = config.cwd, stdout = on_output, stderr = on_output }, function(res)
    if not ready then
      vim.schedule(function()
        vim.notify(
          "osv: the debuggee Neovim exited (" .. res.code .. ") before its server started",
          vim.log.levels.ERROR
        )
      end)
    end
  end)
end

-- Stopping the session ends the headless Neovim too.
local function stop_launched()
  if launched and not launched:is_closing() then
    launched:kill(9)
  end
  launched = nil
end
dap.listeners.after.event_terminated["dap-lua"] = stop_launched
dap.listeners.after.disconnect["dap-lua"] = stop_launched

dap.configurations.lua = {
  {
    -- osv only answers `attach`: "launch" here means the adapter starts the
    -- Neovim to attach to (see `config.program` above).
    type = "nlua",
    request = "attach",
    name = "Launch file",
    program = "${file}",
    cwd = "${workspaceFolder}",
  },
  {
    type = "nlua",
    request = "attach",
    name = "Attach to Neovim (port " .. attach_port .. ")",
    port = attach_port,
  },
}

-- Global, not per buffer: you start the server in the Neovim you want to
-- debug, whatever it has open.
vim.keymap.set("n", "<leader>dL", function()
  require("osv").launch({ port = attach_port })
end, { desc = "Start Lua debug server in this Neovim (osv)" })
