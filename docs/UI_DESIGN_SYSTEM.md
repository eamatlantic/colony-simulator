# UI Design System

Status: **First pass on the test map (2026-12-18).** Theme, Widgets (walnut panel, button with hover/selected/press pop, bar, resource icon, parchment window) and the HUD live in `src/client/UI` and `src/client/Controllers/HudController.luau`. Still planned: WindowManager, resize, pin, minimise, tabs, persistence.

Decided so far: titles in Fondamento, body and numbers in Merriweather; pixel sizes designed at 1080p and scaled by window height (UIScale, never below 0.9 so body text stays at least 14 px); resource icons are 3D renders of the same Asset Factory models the world uses.

Classic medieval, desktop-first, floating windows. Palette in Palette.UI.

Planned components: Window (frame, title bar with pin/minimise/close, resizable), Button (normal/hover/pressed/disabled), Tab, ListRow, ResourceChip, Tooltip, ProgressBar, Divider, IconButton, NumberStepper (+/-).
Typography: serif headings and a highly readable body font, chosen from fonts available in Studio during Phase 1 (to be verified there), body text at least 14 px at 1080p.
WindowManager requirements: drag, resize, pin, minimise, close, reopen, focus order, edge snap, persisted position and size, layout reset, off-screen recovery, simulation keeps running.
