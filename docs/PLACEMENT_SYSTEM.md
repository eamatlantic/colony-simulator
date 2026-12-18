# Placement System

Status: **Planned. Not implemented.**

Hybrid free and grid placement. Controls: mouse positions, LMB confirm, RMB cancel, G grid snap, H grid visibility, R rotate 90°, fine rotate configurable, Shift repeat, Alt suppress snapping, Esc exit.

Preview states: green valid, yellow needs clearing, red invalid, blue valid water placement, always with an icon and text reason.
Validation (shared module, run on client for preview and on server for authority): slope, water depth/shore, building and road overlap, footprint collision, entrance access, map bounds, deposits. Trees and rocks create clearing jobs instead of blocking.
Snap increments from Scale.SNAP_INCREMENTS (0.25 / 0.5 / 1 / 2 m).
