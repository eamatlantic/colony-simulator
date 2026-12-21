--!strict
-- Saves one settlement per player to a DataStore, under the player's UserId.
--
-- A town can shrink (stock gets eaten, people die), so exactly one server may own it at a time.
-- Opening a record claims it: `writer` becomes that server's session id and `lockedAt` the time.
-- Every save refreshes `lockedAt`, and the last save clears it. A crashed server's lock goes stale
-- after LOCK_STALE_S. A save is refused ("lost") once another session has become the writer.
--
-- Record (version 2): { version, writer, lockedAt?, unlockedCrops = { "Wheat", ... }, town? }
-- Version 1 held only unlockedCrops. ColonyService owns the shape of `town` (its snapshot).
--
-- Studio playtests use their own store, so testing never touches a live settlement.

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local SettlementStore = {}

local SUFFIX = if RunService:IsStudio() then "_Studio" else ""
local STORE_NAME = "Settlement_v1" .. SUFFIX
local BACKUP_NAME = "SettlementReplaced_v1" .. SUFFIX -- the last town a player replaced with a new one
local CURRENT_VERSION = 2

SettlementStore.AUTOSAVE_S = 60
local LOCK_STALE_S = 180

export type Record = {
	version: number,
	writer: string?,
	lockedAt: number?,
	unlockedCrops: { string },
	town: any?,
}

local function getStore(name: string): DataStore?
	local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, name)
	if not ok then
		warn(`[SettlementStore] DataStore unavailable: {result}`)
		return nil
	end
	return result
end

local function keyFor(userId: number): string
	return `settlement_{userId}`
end

local function withRetry(attempts: number, fn: () -> ()): boolean
	local delaySeconds = 1
	for attempt = 1, attempts do
		local ok, err = pcall(fn)
		if ok then
			return true
		end
		warn(`[SettlementStore] attempt {attempt}/{attempts} failed: {err}`)
		if attempt < attempts then
			task.wait(delaySeconds)
			delaySeconds = math.min(delaySeconds * 2, 8)
		end
	end
	return false
end

-- Only known crop names, once each, in a stable order.
local function cleanCrops(list: any, known: { [string]: any }): { string }
	local out, seen = {}, {}
	if type(list) == "table" then
		for _, name in list do
			if type(name) == "string" and known[name] and not seen[name] then
				seen[name] = true
				table.insert(out, name)
			end
		end
	end
	table.sort(out)
	return out
end

local function migrate(data: any, known: { [string]: any }): Record
	if type(data) ~= "table" then
		return { version = CURRENT_VERSION, unlockedCrops = {} }
	end
	return {
		version = CURRENT_VERSION,
		writer = data.writer,
		lockedAt = data.lockedAt,
		unlockedCrops = cleanCrops(data.unlockedCrops, known),
		town = data.town,
	}
end

-- Claims a player's record for this session. With `resume`, only succeeds if this session was the
-- last to write it (the player left and came back to the same server).
-- Returns "ok" and the record, "locked" (another server still has it), "lost" (resume refused) or
-- "failed" (the DataStore did not answer: never treat that as a new player).
function SettlementStore.open(userId: number, session: string, known: { [string]: any }, resume: boolean): (string, Record?)
	local ds = getStore(STORE_NAME)
	if not ds then
		return "failed", nil
	end
	local status, record = "failed", nil :: Record?
	local ok = withRetry(if RunService:IsStudio() then 1 else 4, function()
		ds:UpdateAsync(keyFor(userId), function(old: any)
			local r = migrate(old, known)
			if resume and r.writer ~= session then
				status, record = "lost", nil
				return nil
			end
			if r.lockedAt and r.writer ~= session and os.time() - r.lockedAt < LOCK_STALE_S then
				status, record = "locked", nil
				return nil
			end
			r.writer = session
			r.lockedAt = os.time()
			status, record = "ok", r
			return r, { userId }
		end)
	end)
	return if ok then status else "failed", record
end

-- Writes the settlement. `town` nil keeps the stored town. `release` gives up the claim (last save).
-- Returns "ok", "lost" or "failed".
function SettlementStore.save(userId: number, session: string, crops: { string }?, town: any?, release: boolean, known: { [string]: any }): string
	local ds = getStore(STORE_NAME)
	if not ds then
		return "failed"
	end
	local status = "failed"
	local ok = withRetry(3, function()
		ds:UpdateAsync(keyFor(userId), function(old: any)
			local r = migrate(old, known)
			if r.writer ~= session then
				status = "lost"
				return nil
			end
			if crops then
				r.unlockedCrops = cleanCrops(crops, known)
			end
			if town then
				r.town = town
			end
			r.lockedAt = if release then nil else os.time()
			status = "ok"
			return r, { userId }
		end)
	end)
	return if ok then status else "failed"
end

-- Keeps the town a player is about to replace, so it could be brought back by hand.
function SettlementStore.backup(userId: number, record: Record): boolean
	local ds = getStore(BACKUP_NAME)
	if not ds then
		return false
	end
	return withRetry(3, function()
		ds:UpdateAsync(keyFor(userId), function()
			return { unlockedCrops = record.unlockedCrops, town = record.town, replacedAt = os.time() }, { userId }
		end)
	end)
end

return SettlementStore
