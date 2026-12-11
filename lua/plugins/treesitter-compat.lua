-- nvim-treesitter's master branch is frozen and does not support Neovim
-- 0.12: its predicate/directive handlers were written for the legacy
-- `all = false` calling convention, where a capture mapped to a single
-- node. Neovim 0.12 dropped that option, so handlers now receive a list
-- of nodes per capture and crash on `node:range()` (nil value).
--
-- Restore the old semantics for registrations that ask for `all = false`
-- (core used the last captured node). Loaded from the spec's `init`, so the
-- wrapper is in place before nvim-treesitter registers its handlers.

local query = require("vim.treesitter.query")

-- Core used to hand back the last captured node when `all = false`.
local function collapse(match)
  local single = {}
  for capture_id, nodes in pairs(match) do
    single[capture_id] = type(nodes) == "table" and nodes[#nodes] or nodes
  end
  return single
end

-- Predicate/directive handlers (query_predicates.lua).
for _, fn_name in ipairs({ "add_predicate", "add_directive" }) do
  local original = query[fn_name]
  query[fn_name] = function(name, handler, opts)
    if type(opts) == "table" and opts.all == false then
      local stripped = {}
      for key, value in pairs(opts) do
        if key ~= "all" then
          stripped[key] = value
        end
      end
      opts = stripped

      local legacy_handler = handler
      handler = function(match, ...)
        return legacy_handler(collapse(match), ...)
      end
    end
    return original(name, handler, opts)
  end
end

-- Match iteration (nvim-treesitter/query.lua passes `all = false` too,
-- which breaks textobjects via tsrange.TSRange.from_nodes). Query is a
-- local class in Neovim's runtime, so reach it through a parsed query.
local ok, probe = pcall(query.parse, "lua", "(comment) @comment")
local Query = ok and probe and getmetatable(probe) or nil
if Query and Query.iter_matches then
  local original_iter_matches = Query.iter_matches
  Query.iter_matches = function(self, node, source, start, stop, opts)
    local iter = original_iter_matches(self, node, source, start, stop, opts)
    if type(opts) ~= "table" or opts.all ~= false then
      return iter
    end
    return function()
      local pattern, match, metadata, tree = iter()
      if not match then
        return pattern, match, metadata, tree
      end
      return pattern, collapse(match), metadata, tree
    end
  end
end
