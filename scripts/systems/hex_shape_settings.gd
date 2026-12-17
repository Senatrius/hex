class_name HexShapeSettings
extends RefCounted
## How the smooth terrain style (HexShape) rounds the painted hexes. Plain
## data, set up by MapGenerator and kept on the grid (HexGrid.shape), so the
## terrain mesh and everything standing on it (HexGrid.surface_y()) agree.
## Lengths are in world units.

## Rounds the outer corners of every region of land (each level and the
## shore). Off: only the shore and rivers are rounded; higher levels keep
## their hex outlines.
var smooth_land := true
## How far outlines are blurred: rounds outer corners and fills inner ones.
var rounding := 1.5
## How far from an outline the terrain still feels it. Must cover half the
## widest slope plus the rounding and wobble, and stay under about 0.75 hex
## sizes, so both hexes on an edge see the same outlines.
var reach := 3.5
## Width of the slope from one level to the next.
var slope_width := 3.0
## Width of the slope from the sea floor up to level 1 (beaches).
var shore_width := 4.0
## Width of a cliff face (levels at least cliff_levels apart).
var cliff_width := 1.25
## A river one hex wide is drawn this wide (it still counts as a whole water
## hex). Wider water fills its hexes.
var river_width := 3.0
## Sideways noise on rounded outlines (not cliffs), so they aren't perfect
## curves.
var wobble := 0.4
var wobble_noise: Noise
## Lattice steps along each hex's edge: more is smoother and costs more.
var detail := 6

## Heights, as the terrain draws them (see HexShape.height_of()).
var level_height := 1.0
## How far the sea floor (level 0) is below y = 0.
var base_depth := 1.0
## Flat steps within each level's slope (0 = a plain slope).
var terraces := 0
