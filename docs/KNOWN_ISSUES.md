# Known Issues and Limitations

1. **Code is unverified.** The Luau in `src/` has not been type-checked or run. First Studio session must confirm it.
2. **Studio MCP not yet connected.** Claude cannot build, run or screenshot in Studio until a Remote Control session with Studio MCP is set up.
3. **Project folder is inside OneDrive.** OneDrive sync can lock files while Rojo or Studio writes them, and can conflict on the `.rbxl` file. If problems appear, move the project out of OneDrive or pause sync while working. Git is recommended for history either way.
4. **Thatch has no built-in Roblox material.** Placeholder uses Grass; likely needs a MaterialVariant.
5. **Villagers and animals** will probably need meshes; not yet decided (PHASE_0_PLAN.md §5).
