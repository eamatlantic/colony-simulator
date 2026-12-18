--!strict
-- Mesh templates the Asset Factory clones. The MeshParts themselves live in Studio at
-- ServerStorage.Assets.Meshes.<Name> (binary assets cannot live in this repo); the ids below
-- let anyone rebuild a template with AssetService:CreateMeshPartAsync if it goes missing.
-- Origin: "Generated" = made for this project with Studio's mesh generator (original, ours).

return table.freeze({
	WheatClump = table.freeze({
		MeshId = "rbxassetid://127077952390142",
		TextureId = "rbxassetid://137445676937569",
		Origin = "Generated",
		HeightM = 1.07, -- as generated; the factory rescales per use
		Notes = "Ripe wheat clump, about 0.75 m wide. Used by Props.WheatField with the WheatMesh material: the generated texture was too orange for the palette, so it is replaced in code.",
	}),
})
