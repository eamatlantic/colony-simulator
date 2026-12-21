--!strict
-- Data produced by the world generator. Plain tables (no Roblox types) so worlds can be generated,
-- inspected and compared offline. Coordinates are metres, map centred on (0, 0); y is up.

export type Settings = {
	Relief: number,
	HillScaleM: number,
	Roughness: number,
	MountainCoverage: number,
	MountainHeightM: number,
	BorderMountains: boolean,
	RiverCount: number,
	RiverWidthM: number,
	RiverMeander: number,
	LakeCount: number,
	LakeRadiusM: number,
	ForestCoverage: number,
	TreeSpacingM: number,
	LoneTreeChance: number,
	StoneDeposits: number,
	IronDeposits: number,
	DeerHerds: number,
	HerdSizeMin: number,
	HerdSizeMax: number,
	StartClearingM: number,
	GuaranteeStartResources: boolean,
}

export type Point = { x: number, z: number }

export type River = { points: { Point }, widthM: number, tributary: boolean }
export type Lake = { x: number, z: number, radiusM: number, phase: number }

export type Tree = { x: number, z: number, species: string, seed: number, scale: number, yaw: number }
export type Deposit = { x: number, z: number, kind: string, seed: number, yaw: number, starter: boolean }
export type Herd = { x: number, z: number, species: string, count: number, radiusM: number, seed: number }
export type StartSite = { x: number, z: number, radiusM: number, heightM: number }

export type World = {
	Seed: number,
	SizeM: number,
	CellM: number,
	N: number, -- grid cells per side; arrays are row-major, index = iz * N + ix + 1
	WaterLevelM: number,
	Height: { number }, -- ground height (m) at each cell centre
	Surface: { number }, -- Surface id (see WorldGen.Surface) at each cell
	WaterDist: { number }, -- signed metres to the nearest water edge (negative under water)
	Mountain: { number }, -- mountain mask 0..1
	Rivers: { River },
	Lakes: { Lake },
	Trees: { Tree },
	Deposits: { Deposit },
	BaseDeposits: number, -- how many of them came before Placement.moreDeposits; saves are matched to the map by it
	Herds: { Herd },
	StartSite: StartSite,
	Stats: { [string]: number },
}

return table.freeze({})
