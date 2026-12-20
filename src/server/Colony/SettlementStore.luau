--!strict
-- What a settlement keeps between sessions, saved to a DataStore under its owner's UserId.
--
-- For now that is the crops it has seed for. Unlocks only ever grow, so every save merges the
-- stored list with ours inside UpdateAsync: two servers saving at once, or a save after a failed
-- load, can never lose an unlock. That is why no session lock is needed yet. Anything later added
-- here that can shrink (stock, buildings) will need one.
--
-- Record (version 1): { version = 1, unlockedCrops = { "Wheat", ... } }

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local SettlementStore = {}

local STORE_NAME = "Settlement_v1"
local CURRENT_VERSION = 1

export type Record = {
	version: number,
	unlockedCrops: { string },
}

local store: DataStore? = nil
local function getStore(): DataStore?
	if store == nil then
		local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, STORE_NAME)
		if ok then
			store = result
		else
			warn(`[SettlementStore] DataStore unavailable: {result}`)
		end
	end
	return store
end

local function keyFor(userId: number): string
	return `settlement_{userId}`
end

local function withRetry(attempts: number, fn: () -> any): (boolean, any)
	local delaySeconds = 1
	for attempt = 1, attempts do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn(`[SettlementStore] attempt {attempt}/{attempts} failed: {result}`)
		if attempt < attempts then
			task.wait(delaySeconds)
			delaySeconds = math.min(delaySeconds * 2, 8)
		end
	end
	return false, nil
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
	return { version = CURRENT_VERSION, unlockedCrops = cleanCrops(data.unlockedCrops, known) }
end

-- Reads the owner's record. Returns nil if the read failed (not the same as no record yet).
function SettlementStore.load(userId: number, known: { [string]: any }): Record?
	local ds = getStore()
	if not ds then
		return nil
	end
	local ok, data = withRetry(3, function()
		return (ds :: DataStore):GetAsync(keyFor(userId))
	end)
	if not ok then
		return nil
	end
	return migrate(data, known)
end

-- Adds our unlocks to the stored record. Returns true when the write landed.
function SettlementStore.saveUnlocks(userId: number, crops: { string }, known: { [string]: any }): boolean
	local ds = getStore()
	if not ds then
		return false
	end
	local ok = withRetry(if RunService:IsStudio() then 2 else 4, function()
		return (ds :: DataStore):UpdateAsync(keyFor(userId), function(old: any)
			local record = migrate(old, known)
			local merged = table.clone(record.unlockedCrops)
			for _, name in crops do
				table.insert(merged, name)
			end
			record.unlockedCrops = cleanCrops(merged, known)
			return record
		end)
	end)
	return ok
end

return SettlementStore
