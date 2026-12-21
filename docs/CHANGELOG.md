# Changelog

## 2026-12-21: Feedback window

- More > Feedback lets players send an idea, a bug or anything else (10 to 500 characters).
- `FeedbackService` runs each note through Roblox's text filter (`TextService:FilterStringAsync`, broadcast string), allows one note a minute and ten a day per player, and keeps it in the `Feedback` data store under `<userId>_<time>_<id>` with the player's user id attached (Studio tests use `Feedback_Studio`). Read notes in Creator Hub > Data Stores. Studio playtests don't filter text; live servers do.
- The X key no longer drops the build tool while someone is typing.
- A new settlement no longer opens the Help window by itself. It opens the More row instead, so the Help button is in sight without covering the map.

## 2026-12-21: Christmas decorations on buildings

- Every finished building gets fir garlands with red bows along its roof ridge, hips and gable edges, and a wreath on each door that swings open with the door (`DecorController`, client only: nothing saved, nothing to build, clicks pass through).
- They come down by themselves at midnight, in each player's own time, on 2 January 2027 (`MenuArt.DECOR_UNTIL`), even mid-game. The menu's holiday picture is a separate switch (`MenuArt.HOLIDAY`).
- Studio test hook: `ColonyQA:Invoke("Finished", asset)` puts a finished building near the start site.

## 2026-12-21: drawing roads on touch screens

- On a phone or tablet a road is one drag: press where it begins, drag to where it ends (the preview follows the finger), lift to lay it. One finger no longer moves the map while a road tool is out; two fingers still do.
- With Shape: curved, draw an arc: the road bends through the point of the finger's path furthest from the straight line.
- The End road button is gone on touch, since each drag is its own road. Roads still join others they start or end near. Mouse drawing is unchanged.

## 2026-12-21: demolish buildings

- A finished building's window has a **Demolish** button. Builders and labourers (people with no trade) walk over and take it apart; it takes half as long as building it, and half its materials go back to storage. **Stop demolishing** calls it off.
- A family whose house comes down keeps its food and firewood (back to storage) and moves into another empty house if there is one. Workers of a demolished workplace become labourers again.
- The last store can't be demolished. Crop fields keep Remove field, worked-out mines keep Take down hut, roads keep Remove road.
- The order is saved with the town. Help, First steps, has a line about it.
- Studio test hook: `ColonyQA:Invoke("KeepSave", true)` makes saves leave the stored town as it was.

## 2026-12-21: holiday main menu
- The start screen shows Cody's Christmas picture full screen (uploaded in two halves; `UI/MenuArt.luau` holds the ids), with a shade on the left, falling snow, the golden Settleroot wordmark (`MenuArt.LOGO`), a BETA mark and "Christmas in the Colony". Play is gold and Settings pine green. Set `MenuArt.HOLIDAY = false` to go back to the walnut menu after the holidays.
- The hearth tune plays on repeat while players are in the menu; in the settlement the music works as before.
- Smoke rises from the three chimneys in the picture: calm wood-smoke plumes of soft puffs (a generated image, `MenuArt.SMOKE`) that drift up, lean gently right, widen and fade. The picture is a version with clear chimneys, so only the moving smoke shows. Chimney spots are in `MenuArt.CHIMNEYS`.
- `Widgets.button` keeps colours given in its props (lighter on hover).

## 2026-12-21: phones and tablets
- Touch camera (`CameraController`): drag one finger to move over the land (the ground follows the finger), pinch to zoom, twist two fingers to turn. Fingers that land on the interface are left to it.
- Touch orders (`BuildController`): a tap does what a click does (select, set a road point). A building's preview sits where the last tap was, the middle of the screen at first, and the map can be dragged under it; a row of buttons above the build bar places, turns, switches snapping or road shape, ends a road and puts the tool away. Gather boxes and crop fields are dragged with one finger, and two fingers then move the map. Road hints say Tap instead of Click.
- Bigger interface on touch screens (`HudController.rescale`): up to the screen height over 480 or its width over 940, so on a phone in landscape about a third larger than before.
- Windows (`Widgets.window`) now keep their content in a scrolling frame: a window too tall for the screen stops above the build bar and scrolls. Window title bars can be dragged by touch.
- Start screen and Help name the touch controls on touch screens. Checked in Studio's device simulator on iPhone 17 Pro and iPad (10th generation); pinch and twist can't be tried there with a mouse.

## 2026-12-21: tool menu, mining huts, more deposits
- Blacksmith tool menu: click a finished smithy and open its tool menu to choose what it makes. Wood + stone (4 stone, 2 logs for 2 tools; last 8 months, work takes 15% longer), wood + iron ore (as before: 2 iron, 2 logs; 12 months, full speed), wood + iron ingot (20 months, 15% quicker), which stays locked until the Smelter arrives in a later update (`needs` in `Colony.TOOLS`). Each kind has its own pile (StoneTools, OreTools, IngotTools attributes; the Tools attribute is all of them) and people take the best kind there is. The Jobs tool target counts every kind. Old saves: their tools are iron ore tools.
- Stone and Iron Mining Huts under Build, Resources. A hut must stand within 5 m of an unclaimed deposit of its kind (server rule and build preview share `Shared/MineSite`); the preview slides it up to the deposit nearest the mouse and lights up the nearest ten it could work. Its three miners quarry the rock first, then work the shaft below it: 2,000 stone or 1,000 iron ore more, 10 or 6 a trip. A worked-out hut frees its miners and can be taken down for half its materials. Pithead model with an open front, shaft, ladder and windlass (`AssetFactory` 1.16.0).
- More deposits: every map now has 1.5 times as many stone and 2 times as many iron deposits on top of its own, two in five within an easy walk of the start (`Placement.moreDeposits`). They are added after the trees, so saved towns still match their map (the map signature counts only the first ones, `BaseDeposits`); when an old town loads, new deposits that would sit on its buildings or roads are left out. The server places the missing deposit models at start, so the saved place needs no rebuild.
- The Iron chip now reads "Iron ore". Help and tooltips updated.

## 2026-12-21: brick and paved roads wait for their buildings
- Brick and paved roads can't be ordered until the Brickworks and Stonemason arrive in the spring update. Their buttons stay under Roads, dimmed and marked "Spring update", and the server refuses the order too (`needs` in `Colony.ROADS`). Towns that already have such a road keep it.

## 2026-12-21: Gather starts closed
- The Gather menu no longer opens by itself on entering the game. Gather and Build both start folded; G and B, or their buttons, open them.

## 2026-12-21: warning before a new settlement
- New settlement now warns that the old town will be deleted for good, shows which town that is, and offers Back or Delete and start new. It no longer offers to keep the town: a player has one saved town.

## 2026-12-21: calmer mouse camera
- Turning the camera with the middle or right mouse button was far too fast. The input binding it used (`MouseDelta`) reports pixels per second, not pixels, and grows with the frame rate. The camera now reads `UserInputService:GetMouseDelta()`: 0.2 degrees of turn and 0.12 of tilt per pixel (`SETTINGS.MouseRotate` and `MouseTilt` in `CameraController`).

## 2026-12-21: roads, work animations, T-pose fix
- Roads under Build, Roads (key 5): dirt (+15% walking speed, free), cobble (+30%, 1 stone a metre), brick (+45%, 1 stone and 1 firewood), paved (+60%, 2.5 stone). Click the start, click the end, and the next piece carries on from there. V switches to curves, which take one more click for the bend. Ends join roads they come near. Numbers are in `Colony.ROADS`.
- Haulers bring the materials and builders lay the road two metres at a time. Clicking a road shows its state and removes it: everything back while it is being laid, half once it is finished.
- `Shared/RoadPath` holds a road's shape and checks for server and preview. `server/Colony/Roads` holds the models, a half-metre speed grid and a network for finding the way. Villagers take a road when it saves at least 5% of the time and keep to the right. `Sim` puts the speed-up in a Route's third number, so clients stay in step.
- Buildings held near a road stand beside it with the door towards it (Snap to roads, N; R turns them from there). Buildings and fields can't be placed on a road. Trees and forage on a new road are cleared; rock deposits block it.
- Roads are saved with the town (`town.roads`), half-laid ones too. Limits: 300 pieces, 2,500 m, 60 m a piece.
- From the Codex review: curves that double back on themselves are refused (they could send a builder to a spot that does not exist), the 2,500 m limit counts the new piece, and road ends are rounded to the centimetre when placed, as a save rounds them, so a road loads exactly as it was.
- Every kind of work has its own motion and tool (`client/Motions`): felling, splitting, quarrying, building, digging, paving, forging, picking berries, cutting mushrooms, reaping, hoeing, planting, fishing, sewing, stalking and dressing game. Carrying has its own pose. Legs move at the speed the villager really walks, and work sounds land with the stroke.
- Villagers stuck in a T-pose: the client took hold of a model before all of it had arrived, found no arm bones and never looked again. The server now says how many pieces a model has (`Pieces`, `Sim.showAgent`) and the client waits for them. Reproduced in Studio with a villager arriving in two parts; not seen there by itself.

## 2026-12-21: server checks on player orders
- Orders draw on an allowance (24 saved up, 12 back per second; Mark and PlaceField cost 3, Place 2). A flood past it is dropped, with a notice at most every 5 seconds. It replaces the 0.08 s gap, which also dropped quick honest clicks.
- Positions must lie on or near the map before anything else looks at them. A far-off point used to make the server walk the ground all the way to it, which could freeze it.
- `Colony.LIMITS`: 40 waiting build sites, 60 crop fields, 500 buildings.
- Place no longer accepts the crop field entry, which only PlaceField may make.
- Fixed: cancelling a site while someone carried materials to it lost those materials, and a site cancelled in mid-build could still finish. They now go back to storage.
- The `ColonyQA` test hook exists only in Studio.

## 2026-12-21: fisherman's hut with a pier
- The Fisherman's Hut is rebuilt from the Fishing Hut Tier 1 sheet: a board hut under layered thatch, door and steps on the land side, open on the other side onto a railed pier on posts in the water, with a fish sign and a drying net (`builders.PierHut`, Asset Factory 1.15.0). It is 4 x 6 m, the last 2.4 m of it pier.
- It must stand half on land, half over water. `Shared/Waterside` holds the rule for server and preview. The preview slides to the nearest bank and turns the pier to the water by itself, shows the land part green and the pier part blue, and says what is wrong when it doesn't fit.
- Fishermen walk through the hut and fish from the end of the pier.
- Towns saved with the old hut: it moves to the nearest free bank when the town loads. If there is none within 16 m it stays where it was.
- Fixed: analytics dropped the BuildingFinished event for every building with an apostrophe in its name (`Metrics` now strips quotes and commas from fields).

## 2026-12-21: R rotates buildings
- R turns a building before it is placed (was T). Keyboard zoom moved from R and F to T and F. Tooltips and the help window say so.

## 2026-12-21: deer animation, windows, camera, analytics
- Deer walk with a proper four-beat step matched to their speed, lower their heads to graze and now and then look up (`Limb` in `AgentController`).
- Window openings have a dark pane set back in the wall and crossed wooden bars, so the hollow inside never shows (`Components.windowBars`, Asset Factory 1.14.0). Board walls now take windows: the hunter's cabin had a tiny door at ground level where its window belonged.
- The camera rises over any building it passes above (`clearRoofs` in `CameraController`).
- Analytics (`Services/Metrics`): a first-run funnel (joined, started, marked, placed, built, first food, first year) and the events GoalMet, BuildingFinished, VillagerDied, YearReached and SettlementRestarted. Roblox records them only from the published game. `ColonyQA:Invoke("Metrics")` lists them in Studio.

## 2026-12-21: resource bar moved to the top centre
- The bar sits in the strip beside Roblox's own buttons (`GuiService.TopbarInset`), centred, so it no longer covers the map. It always shows people, food, firewood, logs and stone.
- More opens a second row with the other goods and the Town, Stores, Jobs, Sound and Help buttons. New goods and windows go in that row (`ALWAYS_SHOWN` in `HudController` lists what stays in the bar).

## 2026-12-21: help window
- New Help window (Help button in the top bar, or H) with three pages: Controls, First steps, Staying alive. It opens by itself once when a new settlement starts. Numbers come from the Colony config; keys are written out in `HelpController`, so change them there when a control changes.
- The start screen could come up at 60% size because it copied the interface scale before the window size was known. It now follows the scale.

## 2026-12-21: only gatherers hold the basket
- `VB_Basket` is on both adult templates (`ServerStorage.Assets.Villagers.Female01` and `Male01`), hidden. The server shows it while the villager is assigned as a Gatherer and hides it when they change job.
- Gatherers hold that arm clear of the body and keep the basket level. It is put away while they carry a load.

## 2026-12-21: villagers walk round things and use doorways
- Every building has a set entrance: its front door, or the open front of a shed. It is marked invisibly on the model (`Entrance_1`, `Inside_1`; `Work_1` where a craftsman stands) by the Asset Factory, and read by `server/Colony/Layout`.
- Villagers and deer find a way round buildings, build sites, yard goods, trees, rocks and berry bushes (`server/Colony/Nav`). Only hunters choose to cross water.
- Villagers go in through the entrance to fetch, store and bring supplies home, and come out the same way. Doors swing open for them (`DoorController`). They stand on floors and steps instead of sinking into them.
- Woodcutters work at the chopping block, blacksmiths at the anvil, tailors at the table, fishermen side by side facing the water. Builders spread round the site.
- New buildings need a clear yard and entrance: a spot that would block a neighbour's door or yard is refused with the reason.
- Checked with the `Clipping` test hook: 226 people for 12 game months at 5x with nobody inside a wall, goods, tree or rock. 60 fps; finding the way costs about 5 ms a second.

## 2026-12-20: recorded axe and hammer sounds
- Felling a tree, splitting firewood and building now each use five real hits, cut by `audio/cut_recordings.py` from recordings Cody supplied. They replace the made-up chop and hammer.
- The recordings and the cut files are third-party sound, so they are not in the repo.

## 2026-12-20: sound
- First sound in the game, all made from scratch by `audio/make_sounds.py` (no samples, no Creator Store).
- Nature follows the season: breeze and birds in spring and summer, crickets in summer and autumn, cold wind in winter. Rivers and ponds are heard when the view is near them.
- Villagers are heard at work in time with their swings: axe, pick, hammer, anvil, foraging, harvesting, digging, fishing, and trees coming down. Quieter from further away, silent while paused.
- Sounds for clicks, windows, placing a building, news, goals met, and a bell for deaths and new warnings.
- Two tunes with a few quiet minutes between them.
- Sound button in the top bar: Music, Nature, Work and Alerts, each Off to 10. The settings are not remembered between visits yet.
- To change the music: upload a file and put its asset id in `Sounds.FILES`.

## 2026-12-20: smaller screens and low graphics
- Checked at 1366x768, 1280x720, 1024x768 and 960x600 with every window open: nothing runs off screen.
- The build bar fits any width. If Gather and Build do not fit side by side, opening one folds the other; if one alone is too wide, the bar shrinks.
- Tooltips wrap at 420 px and stay on screen. They were one long line.
- The interface shrinks on small windows, and the Large setting stops before panels would collide. Windows open below the resource bar at every scale.
- Lowest graphics level looks right; only far trees drop out. On Cody's PC a town of 204 needs about 5 ms processor and 3 ms graphics time a frame there. Real low-end devices and memory use are still untested.

## 2026-12-20: full-year playthrough fixes
- Played a new Easy town from spring to spring twice. Nobody died and all goals were met; the fixes below came out of it.
- Gather box: square to the screen instead of the map (`Nodes.mark` takes an angle), drawn over the trees, with a label saying how many things it will mark. Marked things show rings through the canopy while a gather tool is out.
- Crop fields: the preview shows its outline, size, farmers and trees to clear; a laid field has a rope between its stakes. The Gatherer's Hut preview counts trees in reach.
- Right-click or X cancels a tool, because Escape also opens Roblox's menu. A right-drag still turns the camera.
- Hunters search the whole map for deer (Cody's decision), follow the herd, take up to three deer a trip (`Colony.HUNT`) and wade rivers. The cabin has no range.
- Building or laying a field across water from every store is refused with a reason; before, such a site never got materials. Marking across water gives a warning.
- "Bring in your own food" is met when food reaches storage, not when a field is drawn.
- A finished workplace with nobody free to staff it says so. Idle winter fields say they rest until spring.
- "Start over" sits below "Keep my town", so a double-click cannot wipe a town. Notices sit below the resource bar.

## 2026-12-20: frame rate with large towns
- A town of 213 people went from 50 fps with stutters to a steady 60, and 413 people also hold 60 (PERFORMANCE_BUDGET.md).
- Stutters: villagers were drawn in batches shared by area, rebuilt whenever one walked into another area. `AgentController` now gives each villager a Humanoid, used for drawing only, so each has its own batch.
- Villager animation (`AgentController`) moves one welded root per model, reads attributes only when they change, skips people standing still or out of view, and poses distant ones less often. Clothing layers no longer cast their own shadow; the body, trousers and dress still do.
- Trees: `AssetFactory.merge` fuses each tree variant into one solid per material (about 22 parts down to 2). World generation uses it, and the 2,079 trees saved in the place were swapped for merged ones in the same spots. Merged trees have no collision.
- `ColonyQA:Invoke("Grow", houses)` adds finished houses with five adults each, for performance tests.

## 2026-12-20: first-year goals
- Five goals under the calendar (`Colony.GOALS`, `GoalsController`): mark something to gather, bring in food, build homes, put a woodcutter to work, bring everyone through winter. The first open goal explains how; the panel folds, and goes away once all are met.
- The Homes goal wants a home per family, or one more house when every family starts with one. The Winter goal fails for the year if hunger or cold kills anyone, and can be met the next year.
- The server decides (`checkGoals`, `goalYear`) and saves `goals`. Towns saved before this get goals only in their first year.
- Jobs now opens to the left of the calendar.

## 2026-12-20: Town window and house windows
- Town button on the resource bar (`TownController`): people and elders, houses, free beds, homeless, couples waiting, months of food, firewood against a winter's need, missing tools and clothes, births, marriages and deaths this year and last, and the last five news items. Shortages show in red.
- Clicking a house lists who lives there with their job and age, beds taken, food, firewood and warmth, with red lines for freezing, starving or worn-out clothes. Click a resident to go to them; a villager's window has Show home.
- Server: villagers carry `HomeId`; houses carry `Beds`, `Cold`, `Hungry`; `tally` and `lastTally` are saved (older saves start at zero). Settlement-wide notices are sent with a third argument `true`.
- `CameraController.lookAt` glides the view to a place.

## 2026-12-20: life cycle
- Villagers have an age (`Colony.LIFE`, `Colony.ageYears`): 2 years a month as children, grown at 12 after six months, then 1 year a month. From 60 old age can kill (2% a month, 1% more each year; nobody passes 85). First settlers are 18 to 30.
- Marriage (`houseFamilies`): homeless families get empty houses first. Single adults of 16 to 50, from different households and at most 15 years apart, marry into a home with no couple and a free bed, or start a household in an empty house. Otherwise they wait, and Jobs says how many couples are waiting.
- Births need a married mother up to 45 with a home, a free bed and food, at least five months after her last child (25% a month).
- Tuning (offline simulation): two new houses a year grow the town slowly; building none lets it dwindle over about eight years.
- Villager panel shows age, elder and spouse. First names are unique in town while the pool lasts.
- Saves gain `life`, spouse and lastBirth. Older towns load with new ages for their first settlers, who are paired as couples.

## 2026-12-20: Easy and Medium starts
- New settlements choose a start (`StartingConditions.STARTS`). Easy, the default: a finished Thatch House for each family round the green in front of the barn, plus 600 food and 40 firewood extra. Medium: the earlier start, a stocked barn and no homes.
- A player with no saved town now picks the start before the town is made (ColonyState Phase "New"); New settlement offers the same choice. Saved towns are untouched.
- Extra food because housed families have children at once: 13 people became 20 by month 4 and an idle town starved from month 7 on the old stock.

## 2026-12-20: tools and clothing wear out; Blacksmith and Tailor
- Every adult has a tool and everyone has clothes. Both last 12 months (`Colony.GEAR`), then the villager fetches a replacement from storage unasked. First settlers arrive with 6 to 12 months of wear left.
- No tool: work takes 1.5 times as long. No warm clothes: winter work takes 1.25 times as long, the home burns 1 more firewood a month, and a family without fire dies after 2 cold months instead of 3.
- Blacksmith (2 iron + 2 logs make 2 tools) and Tailor (4 leather make 2 clothes) under Build > Resources, 2 workers each. They, and the woodcutter, share one crafting loop (`Colony.RECIPES`, `craftCycle`): fetch inputs from storage, work, carry the output back, stop at the amount set in Jobs (Keep tools, Keep clothing, default 20).
- Warnings when tools or warm clothes run out; the villager panel shows how long each lasts. Saved with the town; older saves load with default wear.
- Asset Factory v1.12.0: Blacksmith, Tailor, and props Forge, Anvil, OreCrate, ClothLine, ClothTable. Materials Charcoal, Ember, DarkIron. Tools icon in ReplicatedStorage.UIIcons (Studio only, like the others).

## 2026-12-20: full settlement saving
- The whole town is saved per player (`SettlementStore`, record version 2; version 1 seed unlocks migrate): calendar, stock, jobs, buildings and part-built sites, fields plot by plot, households, villagers, felled and marked trees, deposits, forage and deer. Saved every 60 s, when the player leaves and when the server closes. Time does not pass while away.
- One settlement per server. A session lock stops two servers holding the same town; anyone else who joins is teleported to a reserved server of their own.
- Start screen: Continue or New settlement when there is a saved town. New settlement asks first and keeps a copy of the replaced town in `SettlementReplaced_v1`.
- A save that cannot be read never starts a fresh town over it (the player is asked to rejoin). Studio uses its own store and plays unsaved, with a warning, when API access is off.
- Changing the baked map (seed, generator version, size, tree or deposit count) makes old towns unusable: they are backed up and a new town starts.
- The starting 20 Clothing is kept and shown, with its own icon. Nothing uses it yet.

## 2026-12-18/19, Phase 2: world generation v0.1.0
- Cody approved the art test map; Phase 1 closed.
- Seeded, deterministic world generator (`src/shared/WorldGen`, pure Luau): border and interior mountains, rolling hills, edge-to-edge river with branching tributaries, lakes, forests (oak, pine, birch by altitude and water), stone and iron deposits (3 guaranteed near the start), deer herds, and a scored, levelled starting clearing. Details: WORLD_GENERATION.md.
- `StartingConditions` v2: every generator parameter in `World`, presets Rolling (default), Valleys and Mountains, clamped to `WORLD_LIMITS`; v1 tables migrate. `resolveSeed` picks a random seed on the server.
- `WorldGenerationService` (generate, build, start) and `TerrainWriter` (chunked WriteVoxels with a 64 m rising skirt beyond the map edge). Server bootstrap starts the service; a world made in Studio keeps its visuals and regenerates its data from the stored seed.
- `tools/WorldPreview` for Edit-mode previews; the art test map is archived, not deleted (`restoreTestMap`). `TestMap.lighting()` split out and now archives stray Atmosphere objects.
- Strategy camera reads workspace `MapSizeM` and `StartSite`: starts over the settlement, pans to the edge of a generated map, ground ray from higher up for tall mountains.
- Asset Factory v1.10.0: placeholder Deer (`AssetFactory.animal`, stag option). Iron ore colour toned down (#8A5638 to #6E5244) after it read orange on the generated map; not yet seen rendered.
- First Studio pass found sheer, faceted mountains, earth stripes on steep faces, a cliff into the void at the map edge, crossing rivers and forest on a rock plateau; all fixed in code and re-run in Studio (spec, stats, Play). New screenshots are pending because Studio's 3D view stopped rendering on the PC during the re-test.
- Polish pass (Cody chose it over merging as is): rock stays rock below the surface so border mountains lose their brown bands; river gorges close inside the skirt instead of ending at a cut; terrain fills only 2 m below each chunk's lowest ground and never below the map floor (a first try at 8 m added voxels instead); chunks near the start are written first; a "Preparing the land" cover (`LoadingController`) hides terrain while it draws; iron ore moved to dark Basalt (#5E4A3F).
- Tests: `tests/WorldGen.spec.luau` (120 checks) runs in Studio and offline via `tests/offline/luaurun`.

## 2026-12-18, Phase 1: starter house
- Cody's review: the timber-frame house is too fine for a starter home. Housing order (Cody, 2026-12-18): **Thatch House** (tier 1 starter) → **Stone House** (tier 2) → **Wooden House** (tier 3, the timber-frame house). The Boarding House stays separate.
- Wheat field rebuilt from an original low-poly WheatClump mesh made with Studio's mesh generator (Cody picked this over Creator Store wheat). About 250 clumps in rows on dirt furrows, random height, tilt and turn, no shadows; coloured from the palette (new `WheatMesh` material) because the generated texture was too orange. New `Primitives.mesh` clones templates from ServerStorage.Assets.Meshes; ids recorded in `src/shared/Config/MeshAssets.luau`. Field falls back to block rows if the template is missing. 276 parts, mostly instances of one mesh.
- Medieval HUD (test map): `src/client/UI` (Theme, Widgets, SampleColony) and `HudController`. Walnut resource bar with population, food, firewood, logs, stone and iron; calendar panel with Early/Mid/Late seasons, year bar and pause, 1×, 2×, 5× buttons; a draggable parchment Storehouse window (stored bar, contents, carriers stepper, close button, reopened from the bar's Stores button); shared tooltips. Fonts: Fondamento titles, Merriweather body. Resource icons are live 3D renders of the Asset Factory models, baked to ReplicatedStorage.UIIcons by `TestMap.icons()`. New `Props.LogPile`. Numbers are placeholders until the simulation exists.
- Asset Factory v1.9.0: nature props (StoneDeposit, IronDeposit with rust-red ore, Bush, FallenLog, WheatField 10 × 16 m) and `Characters.luau` with a static villager stand-in (`AssetFactory.villager`, 1.70 m, about 7.5 heads, seeded skin and tunic, optional farmer straw hat). `AssetFactory.prop` passes extra arguments to the builder. Test map: levelled wheat field west of the houses, a rocky knoll east of the barn holding two stone and two iron deposits, bushes and fallen logs along the forest edge, and a farmer beside the Thatch House door in place of one scale figure. New palette `Skin`, materials for cloth, skin, hair, underbrush, wheat and iron ore.
- Strategy camera (`src/client/Controllers/CameraController.luau`), started from the client bootstrap. Input Action System context `Inputs/StrategyCamera` (priority 2000, sinks its keys): WASD/arrows pan, Q/E rotate, wheel or R/F zoom, hold middle or right mouse and drag to rotate and tilt; gamepad sticks and L1/R1. Pitch rises with zoom; focus follows the ground; eye stays 4.5 m above the ground under it. Place settings changed in Studio: Players.CharacterAutoLoads off (no avatar) and Workspace.StreamingEnabled off for the test map.
- Test map landscape: map grows to 256 × 256 m, written with `WriteVoxels` from a heightmap (`TestMap.ground`). Flat village plain at y = 0, noise hills with rock on steep slopes, a winding river (water at -0.5 m, muddy banks) down the east side, a dirt road (tinted Sand) from the houses to the river and a yard path to the barn. Trees follow the ground; a 70-tree forest edge on the northern hills. Calibration: land renders half a voxel above its fill level, water does not.
- Asset Factory v1.8.0: trees (`Trees.luau`, `AssetFactory.tree`): Oak (thick trunk, limbs, wide leaf-ball crown), Pine (stacked four-sided tiers), Birch (pale trunk with bark marks, loose spiral crown on twigs). Seeded size and shape. New `Primitives.ball`; materials OakBark, BirchBark, OakLeaves, PineNeedles, BirchLeaves (Grass material: LeafyGrass showed pink flower flecks). Test map gains a review row and a grove west of the village.
- Asset Factory v1.7.0: storage reads apart from housing (Cody): every storage building gets a dark weathered-board roof (`RoofShingle`) while homes keep thatch; goods piled outside or under the roof (new `Sack` prop, blueprint `Goods` list); hoist beam with pulley over the door on the Storehouse and Barn (`Components.hoist`, blueprint `Hoist`).
- Asset Factory v1.6.0: storage progression per Cody: Storage Shelter 2 × 4 (`LeanTo` builder), Storage Hut 4 × 4 (reuses `RusticHut`), Storehouse 4 × 8 (reuses `StoneCottage`, chimney now optional), Storage Barn 10 × 14 as tier 4. Storage row added to the test map.
- Asset Factory v1.5.0: Storage Barn (board-clad wall, braced barn doors, `Barn` builder) and yard props (`Props.luau`: Barrel, Crate, FirewoodStack, Handcart, Gate) via `AssetFactory.prop()`. Test map gains a barn and a fenced yard.
- Fixed: test map terrain surface sat 0.5 m above y = 0, sinking every asset slightly. Terrain is now cleared and refilled so grass is exactly at ground level. Proportions between figures and houses were unaffected.
- Stone House approved by Cody.
- Footprints grow with each tier (Cody chose this over a shared footprint): upgrading means building a new house, not upgrading in place.
- Asset Factory v1.4.0: Stone House (stone wall, quoins, solid stone gables, `StoneCottage` builder). Test map housing row shows all three homes.
- Asset Factory v1.3.0: blueprints `ThatchHouse` (tier 1) and `WoodenHouse` (tier 3); `Tier` attribute on built models. Test map shows a housing row with an empty slot for the Stone House.
- Asset Factory v1.1.0: `Primitives.triangle` (any triangle from two wedges), rustic components (log post, wattle-and-daub wall, battened door, single shutter, hipped thatch roof with ridge and hip rolls, fieldstone skirt), `RusticHut` builder, `Tier` attribute.
- New palette colour `Architecture.Daub` and material key `WattleDaub` (Ground material), both Draft.
- Test map shows both houses side by side.

## 2026-12-18, Phase 1 (first pass)
- Studio connected through the Roblox Studio MCP. Config modules (Palette, Scale, Materials) synced into `ReplicatedStorage.Shared.Config` and run without errors.
- Scale check: a 1.70 m placeholder figure, the 1 × 2 m door and a 1.1 m fence look correctly proportioned at 4 studs per metre.
- Asset Factory v1.0.0 (`tools/AssetFactory`): metre-based Primitives (box, wedge, cylinder, beam), Components (timber-frame wall with openings, door, shuttered window, gable, gable roof, chimney, foundation, door step, fence run), and a blueprint-driven `build()` with construction stages, a collision hull, entrance and access attachments, and asset attributes.
- Wooden House blueprint built (Draft, awaiting Cody's review).
- Test map builder v0 (`tools/TestMap`): terrain ground in palette colours, late-morning lighting, atmosphere and colour grade, scale figure and fence. The template Baseplate and SpawnLocation were moved to `ServerStorage.TemplateArchive`, not deleted.
- Rojo: `tools/` now maps to `ServerStorage.Tools`.

## 2026-12-18, Phase 0
- Added project folder structure, Rojo project file, Selene and StyLua configs.
- Added shared config modules: Palette, Scale (1 m = 4 studs, approved), Materials, StartingConditions.
- Added server and client bootstrap scripts (smoke test prints).
- Added foundational documentation.
- Verified Studio MCP connection: ran a read-only Luau snippet in Edit mode and captured the viewport. Nothing was changed in the place.
- **Not tested:** the project's own Luau modules have not been synced into Studio or run yet.
