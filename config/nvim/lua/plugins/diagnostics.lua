-- Diagnosen live beim Tippen; im Text nur Fehler, Warnungen/Hinweise nur als Zeichen am Rand + Unterstrich.
return {
  "neovim/nvim-lspconfig",
  opts = {
    diagnostics = {
      update_in_insert = true,
      virtual_text = { severity = { min = vim.diagnostic.severity.ERROR } },
    },
  },
}
