---
date: 2026-05-08
topic: apple-inspired-file-browser
---

# Apple-Inspired File Browser Design

## What We're Building

Apply the `DESIGN.md` Apple design language to the project as an Apple-inspired working app interface, with the first meaningful redesign focused on the Files experience. The goal is not to turn the NAS into a marketing page. It is to translate the design system's useful traits into a high-utility file management surface: quiet chrome, a single blue action color, refined typography, pill controls, restrained borders, and lower visual noise.

The Files page remains a dense operational tool with upload, folder creation, search, filters, tabs, selection, drag and drop, details, and task center workflows. Login and Admin should inherit safe global token changes, but page-specific redesign there is deferred.

## Why This Approach

Three approaches were considered: a light token-only pass, a full Apple-style redesign, and a focused Apple-inspired working app pass. The focused pass is preferred because the product's core experience is file management, and the existing code already has a mature Files workflow. A token-only pass would be too shallow, while a full product-page treatment would reduce information density and conflict with NAS workflows.

This approach keeps the project practical: adjust shared tokens and components enough to establish the new design language, then apply the visible polish where users spend the most time.

## Key Decisions

- Focus the first redesign on Files: `FileBrowser`, `FileTable`, `FileActionsToolbar`, and shared UI primitives should receive the main visual treatment.
- Keep the tool density: Apple-inspired styling should improve clarity without removing existing file operations or turning controls into sparse marketing sections.
- Use `DESIGN.md` selectively: adopt Action Blue `#0066cc`, parchment surfaces, SF/system font stacks, pill buttons, soft hairlines, frosted bars, and restrained elevation.
- Avoid product-page patterns that do not fit: no full-viewport product tiles, no decorative hero sections, no low-density marketing layout for the file manager.
- Let Login and Admin inherit global polish only: deeper screen-level redesign for those surfaces should be planned separately after Files is stable.
- Preserve existing MUI architecture: work through `ThemeProvider`, `AppButton`, `AppCard`, `AppInput`, `AppShell`, and Files-specific components rather than replacing the UI stack.

## Open Questions

None at this stage.

## Next Steps

-> `/workflows:plan docs/brainstorms/2026-05-08-apple-inspired-file-browser-brainstorm.md` for implementation details.
