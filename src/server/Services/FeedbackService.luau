--!strict
-- Players' ideas and feedback from the Feedback window (FeedbackController). Each note is run
-- through Roblox's text filter, so anything vulgar arrives as ####, and kept in the "Feedback" data
-- store under "<userId>_<time>" so a player's notes can be found and removed on request. Read them
-- in Creator Hub > Data Stores ("Feedback"; Studio tests write to "Feedback_Studio").
--
-- Limits, kept on the server: one note a minute and ten a day per player, 10 to 500 characters.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local FeedbackService = {}

local KINDS = { Idea = true, Bug = true, Other = true }
local MIN_CHARS, MAX_CHARS = 10, 500
local EVERY_S = 60
local PER_DAY = 10

local store = DataStoreService:GetDataStore(if RunService:IsStudio() then "Feedback_Studio" else "Feedback")
local sent: { [number]: { last: number, today: number, day: number } } = {}

local function trim(s: string): string
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Returns whether it was kept, and what to tell the player.
local function submit(player: Player, kind: unknown, text: unknown): (boolean, string)
	if type(kind) ~= "string" or not KINDS[kind] or type(text) ~= "string" then
		return false, "Something went wrong. Please try again."
	end
	local body = trim(text)
	if utf8.len(body) == nil then
		return false, "That note has characters we can't read."
	end
	local length = utf8.len(body) :: number
	if length < MIN_CHARS then
		return false, `Please write at least {MIN_CHARS} characters.`
	elseif length > MAX_CHARS then
		return false, `Please keep it under {MAX_CHARS} characters.`
	end
	local now = os.time()
	local day = now // 86400
	local mine = sent[player.UserId]
	if not mine or mine.day ~= day then
		mine = { last = 0, today = 0, day = day }
		sent[player.UserId] = mine
	end
	if now - mine.last < EVERY_S then
		return false, `Thanks! You can send another note in {EVERY_S - (now - mine.last)} seconds.`
	elseif mine.today >= PER_DAY then
		return false, "Thanks for all your notes today! You can send more tomorrow."
	end
	mine.last = now -- a failed filter or save still counts, so nobody can hammer it

	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(body, player.UserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or type(filtered) ~= "string" then
		return false, "The note couldn't be checked just now. Please try again in a minute."
	end

	local key = `{player.UserId}_{now}_{HttpService:GenerateGUID(false):sub(1, 6)}`
	local value = {
		userId = player.UserId,
		kind = kind,
		text = filtered,
		at = now,
		version = game.PlaceVersion,
	}
	local saved = false
	for attempt = 1, 3 do
		saved = pcall(function()
			store:SetAsync(key, value, { player.UserId })
		end)
		if saved then
			break
		end
		task.wait(attempt * 2)
	end
	if not saved then
		return false, "The note couldn't be sent just now. Please try again in a minute."
	end
	mine.today += 1
	return true, "Thank you! Your note was sent to the developer."
end

function FeedbackService.start()
	local remote = Instance.new("RemoteFunction")
	remote.Name = "FeedbackRemote"
	remote.OnServerInvoke = submit
	remote.Parent = ReplicatedStorage
	Players.PlayerRemoving:Connect(function(player)
		sent[player.UserId] = nil
	end)
end

return FeedbackService
