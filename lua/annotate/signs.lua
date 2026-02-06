local M = {}

local store = require("annotate.store")

local config = {
  sign = "●",
  sign_hl = "DiagnosticInfo",
}

local sign_group = "annotate_nvim"
local sign_name = "AnnotateMark"

function M.setup(opts)
  config = vim.tbl_extend("force", config, opts or {})
  vim.fn.sign_define(sign_name, {
    text = config.sign,
    texthl = config.sign_hl,
  })
end

function M.refresh(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  vim.fn.sign_unplace(sign_group, { buffer = bufnr })

  local file = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ":.")
  if file == "" then
    return
  end

  local file_annotations = store.for_file(file)
  for _, a in ipairs(file_annotations) do
    for line = a.start_line, a.end_line do
      vim.fn.sign_place(0, sign_group, sign_name, bufnr, { lnum = line })
    end
  end
end

function M.refresh_all()
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) and vim.bo[bufnr].buflisted then
      M.refresh(bufnr)
    end
  end
end

return M
