return {
  "catppuccin/nvim",
  name = require("theme").name,
  opts = function(_, opts)
    opts.flavour = require("theme").flavor
    opts.transparent_background = true -- setting the background color.
  end,
}
