# annotate.nvim Design

## Purpose

A neovim plugin for annotating lines of code in any codebase — similar to
GitHub's PR review interface, but for arbitrary source files (not tied to diffs
or PRs). Designed for code review workflows where annotations are exported as
markdown for human review or AI consumption.

## Core Features

1. **Line/range annotation** — select a line or visual range, open a floating
   window, write a comment
2. **Gutter signs** — annotated lines get a sign-column indicator
3. **Markdown export** — all annotations exported to a single markdown file,
   grouped by file with code snippets

## Data Model

```lua
{
  file = "src/auth/login.ts",   -- relative to project root
  start_line = 42,
  end_line = 45,                -- same as start_line for single-line
  text = "This doesn't handle...",
  created_at = "2026-02-06T14:30:00"
}
```

Storage: `.annotations.json` in project root. JSON array. No external
dependencies.

## Interface

### Keymaps (defaults)

| Keymap | Mode | Action |
|---|---|---|
| `<leader>ca` | n, v | Add annotation (current line or visual range) |
| `<leader>ce` | n | Edit annotation on current line |
| `<leader>cd` | n | Delete annotation on current line |
| `<leader>cl` | n | List all annotations (quickfix / fzf-lua) |
| `<leader>cx` | n | Export annotations to markdown |

### Commands

- `:AnnotateExport [path]` — export to markdown (default: `annotations.md` in
  project root)

### Floating Window

- Small scratch buffer for writing/editing annotation text
- Multi-line capable
- `<C-s>` or `:w` to save and close
- `q` or `<Esc>` to cancel

## Architecture

```
annotate.nvim/
├── lua/
│   └── annotate/
│       ├── init.lua        -- setup(), config, public API
│       ├── store.lua       -- load/save JSON, CRUD on annotations
│       ├── signs.lua       -- sign define/place/refresh
│       ├── ui.lua          -- floating window for add/edit
│       └── export.lua      -- markdown generation
└── plugin/
    └── annotate.lua        -- autocmds, command definitions
```

### Modules

- **store** — owns the annotations table, JSON read/write, provides add(),
  get(), delete(), update(), all(), for_file()
- **signs** — defines sign, places/clears for a buffer, refreshes on BufRead
- **ui** — floating window lifecycle, save/cancel handling, callbacks to store
- **export** — reads annotations from store, reads code snippets from source
  files, writes grouped markdown

### Export Format

```markdown
## src/auth/login.ts

### Lines 42-45
\`\`\`typescript
const token = generateToken(user)
saveToken(token)
\`\`\`
> This doesn't handle the case where generateToken fails.
> Should wrap in try/catch and return a proper error.

### Line 78
\`\`\`typescript
return res.redirect('/')
\`\`\`
> Should this redirect to the original requested URL instead?
```

### Configuration

```lua
require("annotate").setup({
  sign = "●",
  sign_hl = "DiagnosticInfo",
  storage_file = ".annotations.json",
  export_file = "annotations.md",
  keymaps = {
    add = "<leader>ca",
    edit = "<leader>ce",
    delete = "<leader>cd",
    list = "<leader>cl",
    export = "<leader>cx",
  },
})
```

### Dependencies

None required. Optional fzf-lua integration for listing annotations (falls
back to quickfix).

## Non-Goals (v1)

- Git/branch awareness
- Telescope integration
- Collaborative/shared annotations
- Inline virtual text display
- Categories/tags on annotations
