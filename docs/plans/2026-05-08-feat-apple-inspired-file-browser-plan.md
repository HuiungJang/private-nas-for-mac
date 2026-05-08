---
title: "feat: Apply Apple-inspired file browser design"
type: feat
status: active
date: 2026-05-08
origin: docs/brainstorms/2026-05-08-apple-inspired-file-browser-brainstorm.md
---

# feat: Apply Apple-inspired file browser design

## Overview

Apply the `DESIGN.md` Apple design language as an Apple-inspired working app interface, with the first meaningful redesign focused on the Files experience. This plan carries forward the brainstorm decision to translate Apple traits into a high-utility NAS file manager, not to recreate a product marketing page (see brainstorm: `docs/brainstorms/2026-05-08-apple-inspired-file-browser-brainstorm.md`).

The implementation should keep upload, folder creation, search, filters, tabs, selection, drag and drop, details, and Task Center workflows intact. Login and Admin should inherit safe global token changes, but page-level redesign for those surfaces stays out of scope (see brainstorm: `docs/brainstorms/2026-05-08-apple-inspired-file-browser-brainstorm.md`).

## Problem Statement / Motivation

The current frontend has accumulated DSM/iOS naming and styling decisions: `ThemeProvider` is DSM-inspired, `App*` components wrap `IOS*` primitives, and the Files surface uses MUI defaults plus local `sx` styling. The result is functional but visually mixed. `DESIGN.md` provides a clear Apple-style target: Action Blue, quiet chrome, refined typography, pill controls, parchment surfaces, soft hairlines, frosted bars, and restrained elevation.

The project needs a focused visual pass that makes Files feel intentional while preserving operational density. A token-only pass would be too subtle, while a full Apple product-page layout would conflict with file management workflows (see brainstorm: `docs/brainstorms/2026-05-08-apple-inspired-file-browser-brainstorm.md`).

## Research Findings

### Local Context

- `frontend/src/app/providers/ThemeProvider.tsx` owns global MUI palette, typography, shape, and component overrides. This is the right foundation for Action Blue, parchment surfaces, typography, and shared component defaults.
- `frontend/src/shared/ui/AppShell.tsx` provides the protected app shell with sidebar, top bar, logout, and Task Center dock. It should be polished rather than replaced.
- `frontend/src/shared/ui/AppButton.tsx`, `AppCard.tsx`, `AppInput.tsx`, and `AppBreadcrumbs.tsx` are aliases over `IOS*` components. This preserves imports but hides stale naming internally.
- `frontend/src/features/file-browser/ui/FileBrowser.tsx` contains the main Files composition: header, action toolbar, tab chips, path controls, favorites/recent panels, search/filter controls, preset chips, selection bar, table/grid, details panel, dialogs, and context menu.
- `frontend/src/widgets/file-table/ui/FileTable.tsx` owns list/grid visuals, virtualization, selection, drag/drop affordances, thumbnails, and responsive mobile list behavior.
- Existing plans show that AppShell, toolbar hierarchy, tabs, details panel, Task Center, and virtualization have already been built. This plan should preserve those behaviors and focus the next pass on visual consistency.

### Institutional Learnings

No `docs/solutions/` or critical-patterns file exists in this repository, so there are no stored institutional learnings to carry forward.

### External Documentation

Material UI v7.3.2 documentation confirms that this app should continue using `createTheme({ components: { ... styleOverrides ... } })` for global component styling, `palette.mode` for color mode, and `theme.breakpoints` for responsive styling. The implementation should avoid deprecated compound Chip selectors and prefer current granular class combinations if class selectors are needed.

## Proposed Solution

Implement the redesign in three phases:

1. Establish Apple-inspired MUI tokens and shared primitives.
2. Apply the visible redesign to Files-specific surfaces.
3. Verify responsive behavior, accessibility, and behavioral regressions.

The visual target is a working app adaptation:

- Single accent: Action Blue `#0066cc` for links, selected state, primary CTAs, focus, and important active chips.
- Surfaces: white and parchment `#f5f5f7`, with near-black reserved for small shell/nav accents only if it improves hierarchy.
- Typography: SF/system stack, 17px body rhythm where practical, weight 600 for headings, avoid heavy 700 unless already necessary for compact labels.
- Shapes: pill primary actions and search inputs; 8px compact utility controls; 18px cards only for true utility panels.
- Elevation: remove decorative shadows from UI chrome; use hairline borders and subtle surface changes instead.
- Density: keep the Files page usable as a file management tool, not a sparse marketing layout (see brainstorm: `docs/brainstorms/2026-05-08-apple-inspired-file-browser-brainstorm.md`).

### Visual Hierarchy Contract

- Hierarchy should read as `AppShell chrome < Files workspace header < primary action row < file content < transient/task overlays`.
- The table/grid remains the visual anchor. App chrome should recede through parchment/white surfaces, 1px hairlines, and muted text.
- Only one primary CTA should dominate at a time: `Upload` in normal browsing, selected-file actions only when a selection is active.
- Use compact app typography, not Apple marketing typography: page title around 24-28px / 600, section labels around 14px / 600, utility/table labels 12-14px, body/file names 14-17px.
- Surface roles should stay stable: parchment page background, white table/grid/details surfaces, frosted treatment only for top/selection/task utility areas where it improves orientation.

### Component State Contract

Every touched control should explicitly cover these visual states:

- Buttons: default, hover, active, focus-visible, disabled, and loading/in-progress where a mutation is running.
- Chips and tabs: default neutral pill, selected state, keyboard focus, delete/close affordance, and overflow truncation with tooltip.
- Table and grid items: default, hover, selected, focused, drag-over, invalid drop target, context-menu-open, and editing/renaming.
- Inputs and path/search controls: empty, focused, populated, invalid, disabled, and long-path truncation.
- Dialogs and menus: focus trap, escape/click-away behavior, destructive confirmation, and focus restoration.
- Task Center: pending/running, succeeded, failed, retrying, dismissible, and clear-finished disabled/enabled.
- Destructive and error states may keep semantic red. The "single blue accent" rule applies to normal actions, not to errors or destructive warnings.

### Implementation Boundaries

- This pass is presentational. It must not introduce new workflows, new persistent state, new view modes, new assets, or new design-system abstractions.
- Prefer token changes and small local `sx` cleanup over component extraction.
- Restyle existing groups in place first; do not move ownership of actions, filters, tabs, dialogs, or state unless required to fix overflow.
- Do not modify Login/Admin page components directly. Only verify that inherited global styling remains usable.
- Do not rename or delete `IOS*` internals in this pass unless the change is a tiny no-behavior alias cleanup.
- If a proposed visual change requires touching business logic, defer it.

## Scope

### In Scope

- `frontend/src/app/providers/ThemeProvider.tsx`
- `frontend/src/index.css`
- `frontend/src/shared/ui/AppShell.tsx`
- `frontend/src/shared/ui/AppButton.tsx`
- `frontend/src/shared/ui/AppCard.tsx`
- `frontend/src/shared/ui/AppInput.tsx`
- `frontend/src/shared/ui/AppBreadcrumbs.tsx` and/or `IOSBreadcrumbs.tsx`
- `frontend/src/shared/ui/TaskCenterPanel.tsx` and Task Center dock styling in `AppShell.tsx`
- `frontend/src/features/file-browser/ui/FileBrowser.tsx`
- `frontend/src/features/file-actions/ui/FileActionsToolbar.tsx`
- `frontend/src/widgets/file-table/ui/FileTable.tsx`
- Focused test updates if existing snapshots/queries are affected

### Out of Scope

- Backend/API changes.
- Changing file operation behavior.
- Replacing MUI.
- Full Apple product-page or hero/tile layout.
- Page-level redesign of Login, Change Password, Admin, UserTable, AuditLogTable, and SystemHealthWidget beyond inherited token effects.
- Removing `IOS*` files entirely unless it is a small mechanical alias cleanup with no broad churn.
- Backend pagination/API normalization. Large-folder API correctness is a known follow-up and should not be hidden by the visual redesign.

## Technical Approach

### Phase 1: Design Tokens and Shared UI Foundation

Update `frontend/src/app/providers/ThemeProvider.tsx`:

- Replace DSM palette with Apple-inspired tokens:
  - `primary.main: #0066cc`
  - `primary.light` / focus state near `#0071e3`
  - `background.default: #f5f5f7`
  - `background.paper: #ffffff`
  - `text.primary: #1d1d1f`
  - `text.secondary: #7a7a7a`
  - `divider: #e0e0e0`
- Set typography font stack to `SF Pro Text`, `SF Pro Display`, `system-ui`, `-apple-system`, `BlinkMacSystemFont`, `Inter`, `Noto Sans KR`, `sans-serif`.
- Do not copy `DESIGN.md` negative letter-spacing globally into the app theme. Use `letterSpacing: 0` for MUI typography variants unless a specific component needs otherwise.
- Normalize button typography to text-transform none, weight 400 or 600 depending on role.
- Start with limited global overrides: palette, typography, `MuiButton`, `MuiOutlinedInput`, `MuiChip`, and minimal `MuiPaper`/`MuiCard`. Add `MuiTableCell`, `MuiTabs`, `MuiToggleButton`, `MuiDialog`, `MuiAlert`, and `MuiAppBar` only where the existing Files UI visibly needs shared treatment.
- Avoid untyped custom palette paths such as `primary.50`. Use `alpha(theme.palette.primary.main, value)`, existing `palette.action.*` slots, or explicit MUI theme module augmentation before referencing custom tokens.
- Avoid global active transforms. If `transform: scale(0.95)` is used, apply it only to primary action buttons where it does not disturb dense toolbar layout.
- Keep `CssBaseline` body background and color aligned with the new palette.

MUI v7 implementation rules:

- Use `createTheme` from `@mui/material/styles` in a mostly single-pass theme. If multiple theme fragments are needed, merge them explicitly before calling `createTheme`.
- Keep cross-app styling under `theme.components`, using `defaultProps` for global defaults and `styleOverrides` keyed by slots such as `root`, `label`, and `indicator`.
- Prefer `sx` for one-off instance styling and `styleOverrides` for shared behavior. In state styles, pair state classes with the component selector, such as `&.Mui-selected`, rather than styling bare global state classes.
- Keep default MUI breakpoints unless there is a concrete need to customize them. Use object responsive syntax such as `{ xs: 'column', md: 'row' }`.
- Add `CssBaseline` only once under the root `ThemeProvider`; global baseline overrides should live in `MuiCssBaseline.styleOverrides`.
- For `Chip`, avoid deprecated compound class selectors and combine granular classes when needed, such as `.MuiChip-filled.MuiChip-colorPrimary`.
- For `ToggleButton`, `ToggleButtonGroup`, `Tabs`, and `Tab`, use current v7 slots/classes and add explicit focus-visible styling if ripple is disabled.

Update shared primitives:

- `AppButton`: make contained buttons pill-shaped by default, keep outlined/text variants visually quiet, preserve existing props and `tonal` support.
- Refactor `AppButton`/`IOSButton` without new `as any`: keep the public `variant?: 'contained' | 'outlined' | 'text' | 'tonal'`, map `tonal` to a valid MUI `ButtonProps['variant']`, and pass custom styling through a non-forwarded app-specific prop rather than intercepting MUI's `variant` prop.
- `AppInput`: use pill-like radius for search/path-scale inputs and Apple-blue focus ring. Avoid hard-coded old blue.
- `AppCard`: remove card shadow, use white background, 1px hairline border, 18px radius for utility panels unless caller overrides.
- `AppBreadcrumbs` / `IOSBreadcrumbs`: align link color, typography, separator spacing, and current path weight with the new theme.

### Phase 2: Files Surface Redesign

Update `frontend/src/shared/ui/AppShell.tsx`:

- Convert top app bar to a frosted/parchment surface with backdrop blur and hairline border.
- Keep sidebar navigation and mobile drawer behavior unchanged.
- Make nav selection use Action Blue and subtle surface fill.
- Restyle Task Center dock as a quiet floating utility panel with hairline border and no heavy shadow.

Update `frontend/src/features/file-actions/ui/FileActionsToolbar.tsx`:

- Preserve upload, new folder, refresh, move, delete, and mobile icon behavior.
- Promote Upload as the primary blue pill CTA.
- Render New Folder and Move as secondary pill/outlined controls.
- Keep Refresh as a quiet text/icon control.
- Keep selection actions grouped after a divider; use a small neutral selected-count chip.
- Remove local `sx` values that conflict with theme-level button/radius tokens where practical.
- Add explicit `aria-label`s to all mobile icon-only buttons while keeping the existing upload input, create-folder dialog, move modal, delete confirmation, and refresh callbacks unchanged.

Update `frontend/src/features/file-browser/ui/FileBrowser.tsx`:

- Before layout work, extract and type pure helpers for `SortMode`, `FilterPreset`, visible-column preferences, path validation, and localStorage parsing. Use `as const` option arrays plus type guards; do not add new unchecked casts from `event.target.value` or `JSON.parse`.
- Replace the plain page header with a compact workspace header: page title, current path/context, actions, and view toggle.
- Style tab chips as Apple-style path capsules with clear selected state and full-path tooltip.
- Visually group the existing path input, recent selector, search, sort, and preset controls with spacing and borders. Do not introduce a new control model, a combined mega-toolbar, or state remounting.
- Restyle Favorites/Recent paths as utility cards or compact bands with no decorative shadow.
- Convert preset chips and column toggles to restrained pill controls with Action Blue only for active state.
- Restyle selection bar as a frosted/parchment sticky or near-table utility band.
- Restyle empty states as quiet utility panels with primary New Folder and secondary Upload controls.
- Keep details panel content and quick actions, but use hairline sectioning, compact metadata rows, and a white/parchment surface.
- Preserve context menu, rename/move dialogs, drag/drop alerts, hidden-file toggle, and all keyboard shortcuts.
- Preserve behavior by keeping action handlers wired through existing props during JSX restructuring. Avoid defining child components inside `FileBrowser`; extracted presentational components should receive typed props and stable keys.

Performance and large-folder guardrails for this visual pass:

- Do not claim improved large-folder correctness in this pass. The backend returns pagination metadata and defaults to limited results, while the current frontend treats listings as a loaded array. A separate API/pagination plan is required before promising full-folder filtering/sorting/total counts.
- Keep sort/filter/search semantics honest: if still client-side, they operate on loaded items only.
- Keep desktop list row height fixed. The current virtualizer estimate is 64px, so table row padding, thumbnail size, and name cells should stay single-line with ellipsis/tooltips unless measured-row virtualization is introduced.
- Do not change virtualized row DOM structure except class/style-level changes.
- Move repeated row/card inline `sx` into styled components or stable constants where practical; keep dynamic styling to selected/drag-over props or classes.
- Guard drag-over updates so `setDragOverDir` changes only when the target directory changes.
- Treat thumbnail loading as bounded: thumbnails should stay viewport/overscan-oriented, fall back to icons without row-height changes, and avoid full video download thumbnails unless a real thumbnail/poster endpoint exists.

Update `frontend/src/widgets/file-table/ui/FileTable.tsx`:

- Keep desktop virtualization for list view.
- Restyle table header as a quiet parchment or near-white header with 12px utility typography.
- Use subtle row hover/selected fills based on Action Blue alpha.
- Keep row height and cell padding stable so virtualization estimates remain valid.
- Restyle grid items as utility cards with 18px radius, hairline selected ring, no hover shadow.
- Do not change row height, virtualizer estimate, column structure, thumbnail sizing, or DnD markup during the visual pass.
- Preserve mobile list behavior and DnD affordances.

Update `frontend/src/shared/ui/TaskCenterPanel.tsx`:

- Align panel typography, buttons, chips, and dividers with the new design tokens.
- Preserve retry, details, dismiss, and clear-finished behavior.
- Do not redesign task layout, lifecycle states, progress UI, or behavior in this pass.

### Phase 3: Verification and Polish

- Run TypeScript/build checks.
- Run existing frontend tests.
- Run lint if the current baseline passes; otherwise run ESLint on touched files and document unrelated existing lint failures.
- Manually verify desktop and mobile layouts.
- Use browser screenshot review for Files at desktop and mobile widths.
- Check that Login/Admin remain usable under inherited global styling.
- Confirm no text overflow in buttons, chips, tab labels, details panel, and mobile controls.

## SpecFlow Analysis

### User Flow Overview

```mermaid
flowchart TD
  A["Authenticated user opens Files"] --> B["AppShell renders navigation and task dock"]
  B --> C["Files workspace loads current directory"]
  C --> D["User scans tabs, path, filters, and file list"]
  D --> E["User acts: upload, create folder, search, filter, select, drag, rename, move, delete"]
  E --> F["Existing API/action hooks run unchanged"]
  F --> G["Notifications and Task Center show outcomes"]
```

Additional flows that must remain intact:

- **Directory load and refresh**: Opening Files shows loading, then content, empty state, or load error. Refresh preserves current path, active tab, view mode, filters, search text, visible columns, and selection only if selected names still exist.
- **Path navigation**: Users can navigate by breadcrumb, directory row/card, path input, favorites, recent paths, or tab switch. Path input trims trailing slashes, requires `/`, shows inline validation, and does not navigate on invalid input.
- **Tab flow**: New tab opens at current path; duplicate paths focus the existing tab; closing the active tab navigates to the next remaining tab; the final tab cannot be closed.
- **Browse and select flow**: List/grid switching preserves current path and selected items. Desktop supports click, checkbox, shift-range, ctrl/cmd toggle, ctrl/cmd-a, arrow selection, space toggle, Enter into directories, Delete, F2 rename, and ctrl/cmd-c copy name.
- **File operation flow**: Upload, drag/drop upload, create folder, rename, move, trash, restore, and permanent delete must keep existing handlers and show clear in-progress, success, skipped, and failure feedback.
- **Details/context flow**: Selecting or focusing an item updates Details. Context menu and details quick actions expose copy name/path, rename, move, trash/delete, and share/copy path without hiding these actions behind visual-only affordances.

### Flow Permutations

| Context | Required behavior |
| --- | --- |
| Desktop list view | Table remains virtualized, readable, selectable, and drag/drop capable. |
| Desktop grid view | Grid items preserve selection, thumbnails, DnD, and context menu affordances. |
| Mobile | Drawer, mobile list, icon-only toolbar actions, and dialogs remain usable without overflow. |
| Empty folder | Empty state offers New Folder, Upload, and Refresh without visual clutter. |
| Large folder | Styling must not break virtual row sizing or add expensive rendering. |
| Selected files | Selection bar and action toolbar must make active operations visible. |
| Trash view | Trash-specific restore/delete-permanently actions remain visually clear. |
| Error/loading | Alerts and progress indicators remain accessible and not hidden by new surfaces. |

### Edge Case Requirements

- Invalid or stale `localStorage` values for sort, filter, favorites, recent paths, hidden files, and visible columns fall back to defaults without crashing.
- Long paths, long filenames, Unicode names, no-extension files, huge file sizes, and invalid/missing dates truncate or degrade cleanly with tooltips where useful.
- Search/filter no-results is distinct from a truly empty folder and provides an obvious way to clear search/presets.
- Favorites and recent paths that no longer exist show a load error for that path without deleting user history silently.
- Move operations skip self-move, duplicate source names, and destination name conflicts; feedback reports skipped and successful counts separately where the existing operation flow supports it.
- Trash behavior remains explicit: normal delete moves to `/.trash`; trash view delete is permanent; restore conflicts should not claim success.
- Dragging selected items onto a directory keeps the selected set stable until confirmation; canceling the move clears only drag state, not unrelated selection.
- Thumbnail/media preview failures fall back to the standard file icon without changing row height.
- Clipboard failures for copy name/path should show an error notification instead of silent failure.

### Mobile Requirements

- At mobile breakpoints, Files uses the mobile drawer, icon toolbar, and forced list layout; all primary actions remain reachable without horizontal scrolling.
- Header, path input, tabs, search, sort, filters, hidden toggle, and column controls wrap or scroll intentionally and never overlap the Task Center dock.
- Touch targets for toolbar buttons, tab close buttons, checkboxes, list rows, dialog actions, and chips should be at least 44px where practical.
- Mobile cannot rely on right-click/context menu or drag/drop as the only path to actions; rename, move, delete, copy, upload, and create folder remain available through toolbar/details/dialog flows.
- Dialogs for create folder, rename, move, and delete confirmation fit small screens, keep the primary action visible above the keyboard, and scroll content if needed.
- Large mobile folders preserve incremental rendering and do not resize list rows as thumbnails load.

### Error-State Requirements

- Directory load errors show the attempted path, retain navigation controls, and provide Refresh plus a way back to a known path.
- Upload, create folder, rename, move, restore, delete, and permanent delete disable duplicate submission while running and restore controls after failure.
- Partial bulk operations report exact outcomes where supported by existing APIs: succeeded, skipped due to conflict, and failed.
- Network timeout/offline errors keep the current visible list if available and show retry affordances through notifications or Task Center.
- Auth/permission failures remain visible under the new chrome and must not be hidden by frosted surfaces, dialogs, sticky bars, or the Task Center dock.
- Path validation errors stay attached to the path input and are cleared only after a valid navigation attempt or explicit correction.

### Accessibility Requirements

- Keyboard focus order follows visible order: shell nav, page header actions, tabs, path controls, filters, toolbar, file list/grid, details, Task Center.
- Every icon-only control has an accessible name and tooltip: upload, new folder, refresh, view toggle, favorite, hidden files, column toggles, task dock, tab close, move, and delete.
- Focus rings use Action Blue with sufficient contrast on white, parchment, selected rows, chips, and dialogs.
- Selection state is exposed through checkboxes, selected row styling, and selected-count text; select-all supports checked, unchecked, and indeterminate states.
- Loading, dropzone, bulk operation, and Task Center status changes use visible text and screen-reader-friendly live updates where practical.
- Dialogs trap focus, restore focus to the invoking control on close, and connect validation helper text to the failing input.
- Respect `prefers-reduced-motion` for active scale, transitions, backdrop blur, and Task Center animations.

### Gaps Resolved by Assumption

- No new design asset dependency is required. The Files surface should rely on existing icons, thumbnails, and CSS/MUI tokens.
- No dark mode is required in this pass. `DESIGN.md` dark tiles do not map directly to this working-app scope.
- No backend state changes are required. The redesign is purely presentational with existing event handlers preserved.

## System-Wide Impact

- **Interaction graph**: User actions in Files continue through `FileBrowser` -> `useFileActions` / `fileApi` -> notification/task stores. This plan should not alter those function calls.
- **Error propagation**: Existing axios/global notification behavior remains unchanged. Visual changes must keep `Alert`, `Snackbar`, and dialog error states visible.
- **State lifecycle risks**: Selection, focus, tabs, favorites, recent paths, hidden file setting, sort, filters, and visible columns use local state/localStorage. Styling must not reset or remount those controls unnecessarily.
- **API surface parity**: `AppButton`, `AppCard`, `AppInput`, and `AppBreadcrumbs` are reused outside Files, so global changes affect Login, Change Password, Admin widgets, audit logs, user table, and system health cards.
- **Integration test scenarios**: Directory navigation, selection, drag/drop, move/delete dialogs, and mobile toolbar controls need manual smoke coverage because visual refactors can break click targets without changing TypeScript.

## Acceptance Criteria

### Functional Requirements

- [x] Files page uses Apple-inspired visual language from `DESIGN.md`: Action Blue, parchment/white surfaces, pill controls, hairline borders, quiet chrome, and restrained elevation.
- [x] Existing Files workflows remain available: upload, new folder, refresh, path navigation, recent paths, favorites, search, sort, preset filters, hidden files toggle, column toggles, list/grid switch, selection, drag/drop move, details quick actions, context menu, rename, move, trash, restore, and delete permanently.
- [x] `ThemeProvider` and shared UI primitives establish reusable design tokens without replacing MUI.
- [x] Login and Admin remain visually usable after global token changes, but are not page-redesigned.
- [x] No product-page patterns are introduced into Files: no full-viewport hero tiles, decorative gradients, or low-density marketing sections.
- [x] No new workflows, persistent UI state, view modes, design assets, or design-system abstractions are introduced.
- [x] No new `any`, `as any`, unchecked `JSON.parse(...) as T`, or unaugmented custom MUI palette keys are introduced in touched files.

### Non-Functional Requirements

- [x] Desktop list virtualization remains stable and row heights do not visibly jump during scroll.
- [x] Mobile layout has no horizontal overflow across header, toolbar, filter chips, table/list, dialogs, and details content.
- [x] Interactive controls have visible focus states and sufficient contrast.
- [x] Button/chip/tab labels do not overflow their containers; long paths remain truncated with tooltips where already supported.
- [x] UI chrome uses no decorative card/button shadows; elevation is limited to necessary overlays/docks.
- [x] Virtualized desktop list row heights remain fixed or the virtualizer is updated to measured rows with explicit verification.
- [x] Thumbnail requests and rendered DOM nodes remain bounded by the existing loaded-item behavior; the redesign does not increase thumbnail pressure.
- [x] Large-folder API limitations are documented honestly; client-side filtering/sorting is not presented as full-folder behavior unless pagination is addressed separately.

### Quality Gates

- [x] `cd frontend && npm run build`
- [x] `cd frontend && npx vitest run`
- [x] `cd frontend && npm run lint` if the current baseline passes; otherwise run ESLint on touched files and document unrelated existing lint failures.
- [x] Manual smoke: desktop Files list and grid.
- [x] Manual smoke: mobile Files view.
- [ ] Manual smoke: Login, Change Password, Admin first screen.
- [x] Browser screenshot review for desktop and mobile Files.
- [ ] Keyboard smoke: tab through controls, arrow file selection, space toggle, ctrl/cmd-a, F2 rename, Enter directory, Delete selected, Escape dialog/menu close.
- [ ] Error smoke: invalid path, stale favorite/recent path, upload failure, move conflict, delete failure, clipboard failure, thumbnail failure.
- [x] Accessibility smoke: icon button names, visible focus on every interactive control, contrast for muted text/chips/table headers, and dialog focus trap.
- [ ] Performance smoke: large folder scroll keeps virtualized row height stable and grid/list switching does not unexpectedly lose path, filters, or selection.

Verification notes:

- Full `npm run lint` still fails on the existing repo-wide Prettier/`any` baseline. ESLint on touched files exits with 0 errors and one existing TanStack Virtual React Compiler warning at `FileTable.tsx`.
- Browser verification used the built frontend with a same-origin mock API because Docker/backend was not running locally.
- Login and Admin first screens were smoke-checked; Change Password was not fully smoke-checked because the mock auth flow does not enter the first-login password-change state.
- Keyboard/error/performance smoke coverage was partial: ctrl/cmd-a selection and invalid path validation were checked, but the full shortcut/failure/large-folder matrix remains open.

### Screenshot Verification Matrix

- Desktop 1440x900 Files list: default folder, selected rows, long names, and details panel.
- Desktop 1440x900 Files grid: selected item, thumbnail and missing-thumbnail fallback, drag-over state.
- Tablet around 768px: wrapped controls, details behavior, no overlap.
- Mobile 390x844: header, toolbar, tabs, path input, search/filter controls, list rows, and dialogs.
- Empty folder state and search/filter no-results state.
- Loading and directory load error states.
- Trash view with restore and delete permanently.
- Task Center open with running and failed tasks.
- Login, Change Password, and Admin first screen after inherited token changes.

## Implementation Checklist

- [x] Update global theme tokens and only the MUI overrides needed by Files in `frontend/src/app/providers/ThemeProvider.tsx`.
- [x] Align base font stack and body background in `frontend/src/index.css`.
- [x] Restyle `AppButton`, `AppCard`, `AppInput`, and breadcrumbs to remove stale DSM/iOS hard-coded colors without changing public props.
- [x] Restyle `AppShell` top bar, sidebar active state, and Task Center dock.
- [x] Restyle `FileActionsToolbar` hierarchy and selected-actions grouping.
- [x] Add typed guards/helpers for file-browser preferences, path validation, and option parsing before JSX restructuring.
- [x] Restyle existing `FileBrowser` header, tab strip, path controls, favorites/recent panels, search/filter strip, preset chips, selection bar, empty/error states, and details panel in place.
- [x] Let dialogs inherit theme tokens unless a specific dialog visibly clashes or overflows.
- [x] Restyle `FileTable` colors, borders, hover/selected states, mobile list, and grid item cards without changing layout or virtualization.
- [x] Restyle `TaskCenterPanel` typography/colors/buttons only.
- [x] Update tests only where visual refactor changes accessible labels or structural expectations.
- [x] Run build/tests and perform manual/browser verification.

## Dependencies & Risks

- **MUI v7 theming cascade**: Local `sx` styles can override global theme decisions. Prefer removing conflicting local `sx` where practical rather than fighting it with heavier selectors.
- **Shared primitive blast radius**: `AppCard`, `AppButton`, and `AppInput` are used outside Files. Keep changes conservative enough that Login/Admin remain usable.
- **Virtualization sensitivity**: Table row styling should not create dynamic heights that invalidate `estimateSize: () => 64`.
- **Partial virtualization**: Desktop list is virtualized, but grid/mobile use incremental rendering and can accumulate mounted items. Do not add visual effects or thumbnail behavior that makes this worse.
- **Large-folder contract mismatch**: The backend exposes pagination metadata, but the current frontend listing model treats data as a loaded array. Do not use this design pass to imply full-folder totals or filtering correctness.
- **Thumbnail pressure**: Media thumbnails can create blob requests and memory churn in media-heavy folders. Keep thumbnail sizing stable and avoid expanding preview behavior.
- **Type-safety drift**: The touched files already contain unchecked casts and `JSON.parse` boundaries. New helper extraction should reduce, not increase, `any` or unchecked assertions.
- **Information density risk**: Apple-inspired spacing can become too airy. Keep Files compact enough for repeated file operations.
- **Accessibility risk**: Parchment/gray muted text can reduce contrast. Verify helper text, chip labels, selected states, and table headers.
- **Visual regression risk**: Many Files sub-surfaces are in one large component. Make changes in small sections and verify after each pass.

## Success Metrics

- Files visually reads as one coherent Apple-inspired working app rather than mixed DSM/iOS/MUI defaults.
- Existing file operation behavior is unchanged.
- Users can scan primary actions, current path, filters, selection state, and details panel faster because chrome is quieter and hierarchy is clearer.
- Build and test commands pass.
- Desktop and mobile screenshot checks show no overlapping controls or obvious overflow.
- Touched TypeScript remains strict-clean with no new unsafe casts or untyped palette paths.
- The redesign does not increase mounted row/card counts or thumbnail request pressure in large folders.

## Sources & References

### Origin

- **Brainstorm document:** `docs/brainstorms/2026-05-08-apple-inspired-file-browser-brainstorm.md`
  - Carry-forward decisions: focus first redesign on Files, preserve tool density, use `DESIGN.md` selectively, avoid product-page layouts, let Login/Admin inherit only global polish, preserve MUI architecture.

### Internal References

- `DESIGN.md`
- `frontend/src/app/providers/ThemeProvider.tsx`
- `frontend/src/shared/ui/AppShell.tsx`
- `frontend/src/shared/ui/AppButton.tsx`
- `frontend/src/shared/ui/AppCard.tsx`
- `frontend/src/shared/ui/AppInput.tsx`
- `frontend/src/shared/ui/AppBreadcrumbs.tsx`
- `frontend/src/shared/ui/TaskCenterPanel.tsx`
- `frontend/src/features/file-browser/ui/FileBrowser.tsx`
- `frontend/src/features/file-actions/ui/FileActionsToolbar.tsx`
- `frontend/src/widgets/file-table/ui/FileTable.tsx`
- `plan/15_frontend_synology_os_ui_plan.md`
- `plan/78_issue158_action_bar_hierarchy.md`
- `plan/80_issue160_tab_ux_polish.md`
- `plan/81_issue161_details_panel_quick_actions.md`
- `plan/61_frontend_virtualization_cache_metrics_benchmark.md`
- `docs/perf/large_folder_benchmark.md`

### External References

- Material UI v7 docs via Context7: [theming](https://v7.mui.com/material-ui/customization/theming/), [themed components](https://v7.mui.com/material-ui/customization/theme-components/), [how to customize](https://v7.mui.com/material-ui/customization/how-to-customize/), [sx prop](https://v7.mui.com/system/getting-started/the-sx-prop/), [breakpoints](https://v7.mui.com/material-ui/customization/breakpoints/), [CSS Baseline](https://v7.mui.com/material-ui/react-css-baseline/), [Chip API](https://v7.mui.com/material-ui/api/chip/), [ToggleButton API](https://v7.mui.com/material-ui/api/toggle-button/), [ToggleButtonGroup API](https://v7.mui.com/material-ui/api/toggle-button-group/), [Tabs API](https://v7.mui.com/material-ui/api/tabs/), [Tab API](https://v7.mui.com/material-ui/api/tab/).
