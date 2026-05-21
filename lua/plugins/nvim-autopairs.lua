local npairs = require("nvim-autopairs")
npairs.setup()

local Rule = require("nvim-autopairs.rule")
local cond = require("nvim-autopairs.conds")

npairs.add_rules({
  Rule("<", ">", { "rust" })
    :with_pair(cond.before_regex("[%w_:]", 3))
    :with_move(function(opts) return opts.char == ">" end),
})
