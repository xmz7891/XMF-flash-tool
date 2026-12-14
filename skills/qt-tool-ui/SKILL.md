# Qt Tool UI

Use when working on the XMF desktop flashing toolbox UI. This is an operator tool, not a website.

## Rules

- Keep the existing workflow: sidebar pages, flash console, mode workbenches, tool sheet, dialogs and button meanings must not move or rename without a product decision.
- Prefer native Qt Quick Controls and flat panels. Do not build web-style landing pages, hero sections, glassmorphism, glow or decorative gradients.
- One accent color: amber. Use it for the primary action, active state and focus; leave secondary controls neutral.
- On a screen, make the working area the largest thing. Page title is one line at 18-20px; no oversized hero text.
- Group by function, not by equal cards. Use thin 1px dividers, flat section headers, and one panel radius (4px). Controls are 3-4px.
- Dense and calm: 28-32px controls, 10-13px secondary text, 12-14px body, monospace only for logs/IDs/paths.
- Remove hover scale/bounce; use color changes only. No animations longer than 160ms unless they communicate progress.
- Primary action: at most one filled amber button per task area. Secondary actions use outline or flat styles.
- Hover, focus, disabled, empty, loading and error states must be visible. Give focus rings a clear 1px accent border. Keep body contrast above 4.5:1.
- Logs, paths and partition names use the monospace face. Long paths elide in the middle, never push layout.
- No emoji icons. Use the existing Lucide icon set.
- Do not add a visual treatment that has no job in a flashing tool.

## Refactor checklist

- [ ] Tokens live in `qml/Theme.qml`; no new hard-coded colors/radii in pages.
- [ ] Shared `GlassSurface`, `PageHeader`, `AppButton`, `ModeCard` carry the visual system.
- [ ] Tools page is a scannable list/table, not a card grid.
- [ ] Console work area is the focal point; status strip and log stay visible.
- [ ] Dialog, menu, tool sheet and settings use the same flat panel and 3-4px control radius.
- [ ] Build passes; screenshots at 1440 and 1180 show no clipped controls or horizontal scroll.
