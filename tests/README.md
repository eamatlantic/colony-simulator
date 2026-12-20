# Tests

`WorldGen.spec.luau` returns a function `(StartingConditions, WorldGen) -> (passed, failed, messages)`. It needs no Roblox API, so it runs in two places.

## In Studio (Edit mode, command bar or MCP `execute_luau`)
Copy the spec into a ModuleScript (for example `ServerStorage.Tests.WorldGenSpec`), then:
```lua
local RS = game.ReplicatedStorage
local spec = require(game.ServerStorage.Tests.WorldGenSpec:Clone())
print(spec(require(RS.Shared.Config.StartingConditions), require(RS.Shared.WorldGen)))
```

## Offline (any machine with Rust)
`tests/offline` has a small `require` shim that maps Roblox-style `script.Parent.X` lookups onto files, and `luaurun`, a tiny standalone Luau runner built on the `mlua` crate (it exposes `readfile`, `writefile`, `clock` and `arg`). Luau 0.748 was used on 2026-12-18.
```sh
cd tests/offline/luaurun && cargo build --release
./target/release/luaurun ../run_tests.luau ../../..
```
