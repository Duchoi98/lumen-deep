# Lumen Deep — Custom Art & Content Guide

Everything renders with built-in procedural fallbacks until you assign your own art.

## 1. Swap Terrain & Structures (`TileMapLayer`)
- Open `scenes/world/CavernView.tscn` in Godot.
- Assign a custom `TileSet` (24×24 tiles or higher-res scaled tiles) to `Custom Tileset` in the Inspector.
- Update `tile_atlas_coords` on any `.tres` file in `data/materials/` or `data/buildings/`.

## 2. Swap Glimmer, Machine, or Plant Sprites (`AnimatedSprite2D`)
- **Glimmers**: Open `scenes/world/Glimmer.tscn` and assign a `SpriteFrames` resource to `Custom Frames` with animations: `idle`, `walk`, `work`, `carry`, `eat`, `sleep`.
- **Machines**: Open any `.tres` in `data/buildings/` (`dynamo.tres`, `aerator.tres`, `farm.tres`, `nest.tres`) and assign `Sprite Frames` (`off`, `on`) or a static `Texture`.
- **Plants**: Open any `.tres` in `data/plants/` (`sunberry.tres`, `reed.tres`, `fan_fungus.tres`) and assign `Sprite Frames` (`growing`, `ripe`) or a static `Texture`.
- **Materials**: Open any `.tres` in `data/materials/` and assign a drop-pile `Texture`.
