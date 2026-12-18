--!strict
-- Client bootstrap. Controllers live in ./Controllers and are started here.
-- The player never controls an avatar (Players.CharacterAutoLoads is off); the view is the strategy camera.
local Controllers = script:WaitForChild("Controllers")

require(Controllers:WaitForChild("CameraController")).start()

print("[ColonySim] Client bootstrap loaded.")
