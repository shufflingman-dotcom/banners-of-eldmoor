Painted map art drops in here by file name (full list: the "Eldmoor map: painted art asset list" doc).

sprites/   transparent PNGs: house_1.png, house_stone_1.png, cottage_1.png, tree_oak_1.png, tree_small_1.png,
           tree_pine_1.png, castle_palisade.png, castle_keep.png, castle_citadel.png, windmill_1.png,
           fence_across.png, fence_away.png, stook_1.png, sheep.png, sheep_grazing.png, cow.png, goat.png,
           pig.png, goose.png, villager_1.png ... Race versions: house_elves_1.png, castle_keep_goblins.png.
           3/4 top-down view, light from the upper left, ground point at the bottom middle with 1/16 of the
           height left below it. Missing files fall back to the drawn versions.
ground/    seamless tiles: ground_grass, ground_meadow, ground_forest, ground_hills, ground_rock,
           ground_marsh, ground_sand, ground_wheat, ground_crops, ground_ploughed (.png)
           Missing ones use the generated stand-ins in ground_gen/ (tools/art/ground_gen.py).

Full-size painted map (2026-12-15): hd/hd_r<1-4>_c<1-8>.jpg are Ollie's 8192 x 5120 world painting
cut into 32 pieces (lossy import, no mipmaps). HiResLayer (scripts/map/hires_layer.gd) loads only
the pieces on screen when zoomed in. overlays/ holds Ollie's painted mountain/hill/forest pieces
(TerrainOverlay). All made by tools/art/build_world_art.py from art_src/map/world.
