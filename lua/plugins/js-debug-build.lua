-- lazy.nvim build hook for microsoft/vscode-js-debug: builds the standalone
-- DAP server (dist/src/dapDebugServer.js) that js-debug.lua starts.
-- A function, not a string: string builds are killed after 120 s and this
-- takes about 4 min. npm ci keeps package-lock.json untouched (a modified
-- lockfile blocks updates); Playwright's browsers are only for js-debug's
-- own tests.
return function(plugin)
  local opts = { cwd = plugin.dir, env = { PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = "1" } }
  for _, cmd in ipairs({
    { "npm", "ci", "--legacy-peer-deps" },
    { "npx", "gulp", "dapDebugServer" },
  }) do
    local res = vim.system(cmd, opts):wait()
    if res.code ~= 0 then
      error(table.concat(cmd, " ") .. " failed:\n" .. (res.stderr or ""))
    end
  end
end
