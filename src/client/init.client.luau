--!strict
-- Client bootstrap. Controllers live in ./Controllers and are started here.
-- The player never controls an avatar (Players.CharacterAutoLoads is off); the view is the strategy camera.
local Controllers = script:WaitForChild("Controllers")

require(Controllers:WaitForChild("LoadingController")).start()
require(Controllers:WaitForChild("CameraController")).start()
require(Controllers:WaitForChild("AgentController")).start()
task.spawn(require(Controllers:WaitForChild("DoorController")).start)
task.spawn(require(Controllers:WaitForChild("DecorController")).start)
require(Controllers:WaitForChild("HudController")).start()
require(Controllers:WaitForChild("TownController")).start()
require(Controllers:WaitForChild("GoalsController")).start()
require(Controllers:WaitForChild("HelpController")).start()
require(Controllers:WaitForChild("BuildController")).start()
require(Controllers:WaitForChild("SoundController")).start()
task.spawn(require(Controllers:WaitForChild("FeedbackController")).start)

print("[ColonySim] Client bootstrap loaded.")
