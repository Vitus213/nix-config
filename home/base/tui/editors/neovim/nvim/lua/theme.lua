-- Home Manager generates the shared values beside the live nvim directory.
-- Fallback mirrors vars/theme.nix so a missing file never blocks startup.
local path = vim.fn.fnamemodify(vim.fn.stdpath("config"), ":h") .. "/nvim-theme.lua"
local ok, theme = pcall(dofile, path)
return ok and theme or { name = "catppuccin", flavor = "mocha" }
