-- < nur nach Buchstabe/Ziffer/: paaren (Vec<, ::<), damit `a < b` kein > bekommt
-- { auch in Strings paaren (Format-Strings "{name}"); LazyVim ueberspringt Strings sonst
return {
  "nvim-mini/mini.pairs",
  opts = {
    mappings = {
      ["<"] = { action = "open", pair = "<>", neigh_pattern = "[%w:]." },
      [">"] = { action = "close", pair = "<>", neigh_pattern = "[^\\]." },
    },
  },
  config = function(_, opts)
    local pairs = require("mini.pairs")
    local raw = pairs.open
    LazyVim.mini.pairs(opts)
    local wrapped = pairs.open
    pairs.open = function(pair, neigh)
      if pair == "{}" and vim.fn.getcmdline() == "" then
        local row, col = unpack(vim.api.nvim_win_get_cursor(0))
        local ok, caps = pcall(vim.treesitter.get_captures_at_pos, 0, row - 1, math.max(col - 1, 0))
        for _, c in ipairs(ok and caps or {}) do
          if c.capture == "string" then
            return raw(pair, neigh)
          end
        end
      end
      return wrapped(pair, neigh)
    end
  end,
}
