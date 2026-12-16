# DejAra | دژآرا — Grid & Camera Foundation

Godot 4 mobile strategy prototype, using original DejAra visuals and Clash-like base-building conventions.

## Map
- Buildable map: **44 × 44 cells** (1 world unit per cell).
- The public CoC base editor describes the Home Village grid as **44 × 44 tiles**. DejAra deliberately uses 44 × 44 as requested; it is not an exact reproduction of the Clash map dimensions.
- Cell coordinates are integer `(x, z)`, zero-based. Cell centers are at `(x + 0.5, z + 0.5)`.
- Each building is defined by a width × depth footprint. The occupancy map records every cell under each building, not just its center.
- A placement is rejected if its footprint crosses the 44 × 44 border or overlaps any occupied cell.

## Building footprints
| DejAra building type | Footprint | Basis |
|---|---:|---|
| Citadel (Town-Hall equivalent) | 4 × 4 | Clash Town Hall reference |
| Army Camp | 4 × 4 | Clash Home Village reference |
| Cannon | 3 × 3 | Clash reference |
| Archer Tower | 3 × 3 | Clash reference |
| Gold Mine | 3 × 3 | Clash reference |
| Elixir Collector | 3 × 3 | Clash reference |
| Gold / Elixir Storage | 3 × 3 | Clash reference |
| Barracks / Laboratory | 3 × 3 | DejAra prototype choice pending exact reference validation |
| Builder Hut | 2 × 2 | DejAra prototype choice |
| Wall / Trap / Decoration | 1 × 1 | Wall 1 × 1 reference; trap/decor are DejAra defaults |

These footprints are initial placement rules, not a claim that Supercell publishes a complete official tile-size table. Clash building dimensions are generally established from game data and observed base-editor layouts. Where a building’s footprint has not been independently confirmed, the size is explicitly marked as a DejAra design choice.

## Camera and touch
- Orthographic projection; fixed azimuth/elevation (no free rotation).
- Zoom-to-fit is recalculated from viewport aspect ratio so portrait/landscape windows do not use the same fixed zoom value.
- At maximum zoom-out the camera locks to the center of the 50 × 50 field.
- Zooming in unlocks panning; panning is clamped to the surrounding scenic world.
- One-finger drag is inverted per the requested control scheme:
  - finger moves up → camera/view moves down (world appears to move down);
  - finger moves left → camera/view moves right (world appears to move right).
- Pinch zoom uses the midpoint of the two touches as a ground-plane anchor. The same world point is held under that midpoint while the orthographic camera size changes, preventing unintended lateral drift.
- Touch drag uses `InputEventScreenDrag.screen_relative` for resolution-independent physical-pixel deltas.

## Performance
- 2,500 ground cells (50 × 50) render through one MultiMesh.
- The ground tiles render through one MultiMesh.
- Ground-cell colors are unshaded to avoid the black-ground issue discovered in the first prototype.
- Small stylized environment, dynamic shadows disabled and no high-cost post-processing.

## Current playable stage: Citadel level 1
The current prototype includes:
- A 50 × 50 field, with 44 × 44 buildable cells and a non-buildable 3-cell perimeter.
- A starting village with the Citadel, Gold Mine, Elixir Spring, two storages, Barracks, Army Camp, one Builder Workshop and one Stone-Thrower Cannon.
- A 4 × 4 Citadel footprint; the initial Cannon is 3 × 3. Other footprints are defined in the data table above.
- 40 regular obstacles plus one Gem Chest. Obstacles are biased toward the edges and keep a one-cell clearance from buildings and other obstacles. The 45 regular-obstacle cap excludes the Gem Chest.
- Obstacle selection shows the name, footprint and planned removal cost. Actual removal is not implemented yet.
- Resource counters for Gold, Elixir, Ember Ink and Gems. The Gold Mine and Elixir Spring generate one pending unit every two seconds; collecting transfers pending resources into storage, capped at 1,000 each.
- Barracks training for the first Arvan Warrior troop, costing 50 Elixir per troop; Army Camp capacity is 10. The starting roster follows the TH1 core set: one Cannon, one Army Camp, one Barracks, one Gold Mine, one Elixir Collector, one of each storage and one Builder Workshop. The Laboratory and Archer Tower are defined as future building types but remain locked at Citadel 1.
- A guided first-session tutorial: collect Gold, collect Elixir, train a Warrior, then enter the Dīv campaign.
- Three single-player Dīv camp levels. A level unlocks after at least one star on the previous level. Battles have no timer; the player deploys troops and can end a battle to calculate stars.
- Star rules: one star for destroying the core or reaching 50%; two stars for both; three stars for destroying every target building. First-clear rewards are granted once per level.
- Local save data stored in `user://dejara_save.cfg` for resources, troop count, tutorial progress, stars and first-clear rewards.
- A procedural, temporary 3D battle arena and simple warrior units.

### Deliberate prototype limits
This is a first playable vertical slice, not a finished Clash-like game. Dīv camps currently use simple procedural meshes; friendly troops move directly toward the nearest target; enemy defenses do not yet attack; there is no pathfinding, troop death, building upgrade timer, obstacle removal, full construction shop, multiplayer, backend account or final character art. The three Dīv levels vary in target count and durability, but their layouts are still prototype layouts. These are explicit next-stage tasks, not features claimed as complete.

## Android build
The GitHub Actions workflow exports a debug APK for arm64 Android. The APK must pass the Godot headless import and export steps before it is considered a successful build. Install and test the resulting artifact on the Poco C65 before treating the mobile build as verified.

## References
- CoC community base editor: 44×44 tile Home Village grid and per-building footprints: https://cocwiki.com/tools/base-editor
- Town Hall 4×4 (game-data-derived community reference): https://goblinsfarm.com/wiki/buildings/town-hall.html
- Army Camp 4×4 and historical resize note: https://clashofclans.fandom.com/wiki/Army_Camp
- Cannon 3×3: https://goblinsfarm.com/wiki/buildings/cannon.html
- Archer Tower 3×3: https://goblinsfarm.com/wiki/buildings/archer-tower.html
- Gold Mine 3×3: https://goblinsfarm.com/wiki/buildings/gold-mine.html
- Elixir Collector 3×3: https://goblinsfarm.com/wiki/buildings/elixir-collector.html
- Gold Storage 3×3: https://clashofclans.fandom.com/wiki/Gold_Storage
- Godot GridMap uniform-cell principle: https://docs.godotengine.org/en/stable/classes/class_gridmap.html
- Godot screen-relative touch deltas: https://docs.godotengine.org/en/stable/classes/class_inputeventscreendrag.html
- Godot Camera3D ray projection for ground-plane anchoring: https://docs.godotengine.org/en/stable/classes/class_camera3d.html

## Test checklist
1. Confirm all 44 × 44 buildable cells and the 3-cell border are visible at high zoom.
2. Confirm Citadel footprint occupies the 4 × 4 cells from (18,18) through (21,21).
3. Confirm an attempted building at an occupied cell is rejected.
4. Confirm a 3 × 3 building fits in empty cells and is rejected if any occupied cell overlaps.
5. On phone: drag up/left and verify inverse view movement.
6. On phone: pinch with a fixed midpoint and verify the same terrain feature remains under the midpoint.
7. At maximum zoom-out, verify panning is locked and map is centered.
8. Zoom in and pan to every edge; no empty void should appear beyond the scenic bounds.
9. Confirm the 50 × 50 field, stone perimeter road, and distant scenery render with no blue background.
10. Verify obstacle spacing, selection details, and shadow-free visuals.
11. Verify on the target Android device; no real-device test has been performed by the authoring environment.


## World and obstacles
- The visible ground is 50 × 50 cells: 44 × 44 buildable cells plus a 3-cell border on every side.
- The initial village contains up to 40 randomly placed obstacles plus one gem chest; the hard obstacle cap is 45.
- Obstacles keep a one-cell clearance from buildings and from one another. Their distribution is weighted toward the field edges.
- The stone path and scenic props are outside the 50 × 50 field; no scenic prop is placed on the road.
- Dynamic shadows are disabled for the prototype.
- Obstacle tapping displays its Persian name, footprint, and future removal cost; removal itself is intentionally not implemented in this stage.


## Stage 2: contextual HUD and guided first-session tutorial
- The village HUD is arranged into fixed screen zones for player profile, stacked resources, the available side actions (guide and army), and battle entry; the central area remains available for the village. Store, messaging and construction controls are omitted because those systems are not implemented yet.
- Selecting a building opens a contextual panel. The panel only exposes actions supported by the current Citadel 1 implementation: resource collection for the Gold Mine and Elixir Collector, and Arvan Warrior training for the Barracks.
- No upgrade button is shown for the Citadel 1 Barracks or other buildings because building upgrades are not implemented in this stage. Locked or unimplemented features are described honestly rather than presented as working controls.
- Selecting empty ground hides the contextual panel. Selecting an obstacle shows its information and states that obstacle removal is not yet available.
- The army window currently reports the troop composition and Army Camp capacity. A full card-based training queue is not yet implemented.
- The tutorial now guides the player in order: select Gold Mine → collect Gold → select Elixir Collector → collect Elixir → select Barracks → train an Arvan Warrior → open the Dīv campaign → select level 1 → deploy a Warrior → finish the battle. A directional arrow points to the current world object or UI control.
- Tutorial progress uses version 2. Existing local saves from the previous tutorial sequence restart the tutorial at its welcome step while preserving the player's village resources, army and campaign progress.
- The tutorial teaches the actual prototype mechanics; it does not ask the player to upgrade or construct systems that do not yet exist.
