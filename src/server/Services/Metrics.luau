--!strict
-- What players do in the game, for Creator Hub > Analytics. Holds every event the game sends, so the
-- names live in one place. Roblox records events only from the published game, never from Studio, and
-- already tracks visits, play time, retention, crashes and frame rate itself.
--
-- Onboarding funnel (each player's first run; a later step counts the earlier ones as done), STEPS below.
-- Custom events, with their value and up to three fields:
--   GoalMet             month of the settlement   Goal
--   BuildingFinished    1                         Building
--   VillagerDied        1                         Cause, Year
--   YearReached         people alive              Year
--   SettlementRestarted months the old town ran   (a saved town given up for a new one)

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Metrics = {}

-- Dashboards keep history by number: add new steps at the end and never renumber.
local STEPS = table.freeze({
	"Joined",
	"Settlement started",
	"Marked something to gather",
	"Placed a building or field",
	"Finished a building",
	"First food in storage",
	"First year completed",
})
Metrics.STEP = table.freeze({ Joined = 1, Started = 2, Marked = 3, Placed = 4, Built = 5, Food = 6, Year = 7 })

local FIELDS = { Enum.AnalyticsCustomFieldKeys.CustomField01.Name, Enum.AnalyticsCustomFieldKeys.CustomField02.Name, Enum.AnalyticsCustomFieldKeys.CustomField03.Name }

local owner: number? = nil
local logged: { [number]: boolean } = {}
Metrics.recent = {} :: { string } -- Studio only: what would have been sent, for tests

local function send(what: string, call: (Player) -> ())
	local player = if owner then Players:GetPlayerByUserId(owner) else nil
	if not player then
		return
	end
	if RunService:IsStudio() then
		table.insert(Metrics.recent, what)
	end
	local ok, err = pcall(call, player)
	if not ok then
		warn(`[Metrics] {what}: {err}`)
	end
end

local function fieldsOf(list: { string }): { [string]: string }
	local out = {}
	for i, value in list do
		if FIELDS[i] then
			-- Roblox drops the whole event if a field holds a quote or a comma ("Fisherman's Hut").
			out[FIELDS[i]] = (value:gsub("[,\"'\r\n]", ""))
		end
	end
	return out
end

-- Whose settlement this server runs. Everything is counted for them.
function Metrics.setOwner(userId: number)
	if owner ~= userId then
		owner = userId
		table.clear(logged)
	end
end

function Metrics.step(step: number, ...: string)
	if logged[step] then
		return
	end
	logged[step] = true
	local fields = fieldsOf({ ... })
	send(`step {step} {STEPS[step]} {table.concat({ ... }, ", ")}`, function(player)
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, STEPS[step], fields)
	end)
end

function Metrics.event(name: string, value: number, ...: string)
	local fields = fieldsOf({ ... })
	send(`{name} {value} {table.concat({ ... }, ", ")}`, function(player)
		AnalyticsService:LogCustomEvent(player, name, value, fields)
	end)
end

return Metrics
