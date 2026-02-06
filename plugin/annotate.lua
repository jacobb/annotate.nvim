vim.api.nvim_create_user_command("AnnotateExport", function(cmd)
  local path = cmd.args ~= "" and cmd.args or nil
  require("annotate").export(path)
end, {
  nargs = "?",
  complete = "file",
  desc = "Export annotations to markdown",
})
