local new_set = MiniTest.new_set
local expect = MiniTest.expect

local T = new_set()

local ui = require("annotate.ui")

T["open_float"] = new_set()

T["open_float"]["saves via :w without buftype error"] = function()
  local saved_text = nil
  ui.open_float({ title = "Test" }, function(text)
    saved_text = text
  end)

  -- Find the floating window buffer
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)

  -- Type some text
  vim.cmd("stopinsert")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "hello from :w" })

  -- :w should trigger BufWriteCmd, not error
  vim.cmd("write")

  expect.equality(saved_text, "hello from :w")
end

T["open_float"]["saves via ctrl-s"] = function()
  local saved_text = nil
  ui.open_float({ title = "Test" }, function(text)
    saved_text = text
  end)

  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)

  vim.cmd("stopinsert")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "hello from ctrl-s" })

  -- Simulate <C-s> keypress
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<C-s>", true, false, true), "x", false)

  expect.equality(saved_text, "hello from ctrl-s")
end

T["open_float"]["cancel with q does not save"] = function()
  local saved_text = nil
  ui.open_float({ title = "Test" }, function(text)
    saved_text = text
  end)

  local buf = vim.api.nvim_win_get_buf(vim.api.nvim_get_current_win())

  vim.cmd("stopinsert")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "should not save" })

  vim.api.nvim_feedkeys("q", "x", false)

  expect.equality(saved_text, nil)
end

T["open_float"]["populates initial text"] = function()
  local saved_text = nil
  ui.open_float({ title = "Test", text = "existing note" }, function(text)
    saved_text = text
  end)

  local buf = vim.api.nvim_win_get_buf(vim.api.nvim_get_current_win())
  vim.cmd("stopinsert")

  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  expect.equality(lines, { "existing note" })

  -- Clean up
  vim.api.nvim_feedkeys("q", "x", false)
end

return T
