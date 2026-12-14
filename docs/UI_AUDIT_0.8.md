# UI Audit — 0.8 tool-workspace refactor

Method: rendered the real Windows build, captured 1440×900 and 1180×760, read
`Theme.qml` and shared components, then scored from the screenshots. The Qt
official `qt-qml` / `qt-gui-design` skills were not installed in this session;
the audit used `ds-design-audit` and the project rule `skills/qt-tool-ui/SKILL.md`.

## Direction

Operator console for flashing and repair: dense, flat, calm around the task.
The live console/status area is the memorable part; chrome and decoration step back.
The familiar navigation, page order, button meaning and workbench entry points are kept.

## Before

Screenshots: `build/ui_before/` (tools, android, console, settings, mtkclient, firmware).

Visible problems:

- Tool library and Android tools were three-column grids of equal rounded cards.
- Every card had a coloured left bar, icon tile, radius and border; 259 tools produced a wall of cards.
- Android groups used eight hard-coded colours (`#E8A33D`, `#34D399`, `#38BDF8`, `#FB7185`, …).
- Buttons scaled on hover (`scale: 1.012`), decorative glass aliases and glow-like accent washes.
- Page titles were 22px with a 36px dark icon tile; every panel had a heavy header bar.
- Light mode kept a dark sidebar.

## Scores

| Area | Before | After | Evidence |
| --- | ---: | ---: | --- |
| Hierarchy | 3 | 4 | Tools list and category rail now make the working list the focal area; tool sheet remains clear. |
| Typography | 3 | 4 | One 19px page title, 12/11px rows, monospace for IDs/counts/paths. |
| Color | 2 | 4 | One amber accent; removed Android hard-coded colours and semantic green/red status is the only other colour. |
| Spacing | 3 | 4 | 4px panel radius, 3px control radius, 46px rows, 1px dividers. |
| States | 2 | 4 | Hover/disabled/empty/focus exist; Up/Down + Enter opens rows. |
| Accessibility | 2 | 3 | Contrast and focus rings improved; lists are keyboard operable. Search uses placeholder, not a visible label; rows are 46px (desktop pointer target). |
| Copy | 4 | 4 | Product-specific labels unchanged. |

## Fixes applied

1. `qml/Theme.qml` — tightened surface colours and radius scale; one amber accent.
2. `qml/components/GlassSurface.qml`, `PageHeader.qml`, `AppButton.qml` — flat panels,
   one-line 19px headers, no hover scale, quiet section header with 2px amber marker.
3. `qml/pages/ToolsPage.qml` — dense list + flat category rail; search/filter/ToolSheet unchanged.
4. `qml/pages/AndroidToolsPage.qml` — underline group tabs + dense list; removed colour cards.
5. `qml/pages/ModesPage.qml` — flat mode rows instead of 88px cards.
6. `qml/Main.qml` — sidebar uses theme tokens and a 2px active marker; no icon scale.

## Second pass — keyboard and 1180×760 workbenches

Keyboard:

- `ToolsPage` / `AndroidToolsPage` lists now take focus, show an amber focus row and support
  Up/Down, Home/End (ListView default) and Enter/Return to open the same ToolSheet as a click.
- Down from the search field moves focus into the list.
- Verified with real key injection: two Down presses moved the highlight to row 3 and Enter
  opened `File hash verification`.

1180×760 workbench sweep:

- Captured `qcom-edl`, `miflash`, `spflash`, `spdflash`, `rkdevtool`, `phoenixsuit`,
  `fastboot`, `recovery`, `amlogic-burn`, `mtkclient` and `pro` at 1180×760.
- `qcom-edl` already used a scrollable right column; unchanged.
- `SP Flash`, `MiFlash` and `SPD Flash`: right column is now a clipped Flickable, so tall
  cards and the run log no longer overlap the status bar. SP Flash BROM card height was
  raised so the COM/baud line is visible; MiFlash mode card height was raised so the third
  mode description is no longer cut off.
- Fastboot, Recovery, RKDevTool, PhoenixSuit, Amlogic, MTK Client and Pro workbench fit at
  1180×760; MTK Client keeps its own page Flickable.
- The right-column logs in the three scrollable pages are reachable by scrolling; they are
  not permanently cut off.

## Still open

- Long lists could still use column sorting and type-ahead.
- The 1180 sweep was done in dark mode; light mode was spot-checked on the console and settings only.
- 390px is not a target; the minimum window is 1180×760, so that breakpoint is not checked.
