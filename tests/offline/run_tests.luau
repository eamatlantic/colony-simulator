-- Offline entry point: luaurun tests/offline/run_tests.luau <repo root>
local load = loadstring(readfile(arg[1] .. "/tests/offline/require.luau"))()
local SC = load(arg[1] .. "/src/shared/Config/StartingConditions.luau")
local WorldGen = load(arg[1] .. "/src/shared/WorldGen")
local spec = load(arg[1] .. "/tests/WorldGen.spec.luau")
local t = clock()
local passed, failed, log = spec(SC, WorldGen)
for _, line in log do print(line) end
print(string.format("WorldGen: %d passed, %d failed (%.1f s)", passed, failed, clock() - t))
if failed > 0 then error("tests failed") end
