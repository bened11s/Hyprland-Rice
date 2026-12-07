-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Strg+Backspace löscht das Wort vor dem Cursor; <C-h>, falls das Terminal Strg+BS als ^H schickt
vim.keymap.set({ "i", "c" }, "<C-BS>", "<C-w>", { desc = "Wort zurück löschen" })
vim.keymap.set({ "i", "c" }, "<C-h>", "<C-w>", { desc = "Wort zurück löschen" })
