## One run at the game: the board and the dragon on it, from the first tick until the
## run ends. Rules that involve more than the dragon (food, score, what the dragon can
## run into) belong here, so Dragon stays about movement and app/ only draws.
class_name Session
extends RefCounted

var board: Board
var dragon: Dragon
var score: int = 0
var rng: RandomNumberGenerator
var collectible: Vector2i


func _init(grid_size: Vector2i, rng_seed := 1) -> void:
	board = Board.bordered(grid_size)
	dragon = Dragon.new(grid_size)
	rng = RandomNumberGenerator.new()
	rng.seed = rng_seed
	spawner()


func spawner() -> void:
	var cell_list: Array[Vector2i] = []
	for x in board.size.x:
		for y in board.size.y:
			var cell := Vector2i(x, y)
			if !board.is_solid(cell) && !dragon.body.has(cell):
				cell_list.append(cell)

	if cell_list:
		collectible = cell_list[rng.randi_range(0, cell_list.size() - 1)]
	else:
		collectible = Vector2i(-1, -1)

	return


## One step of the rules. TODO for D4: food, growth, and collisions with the dragon's
## own body and with solid tiles (board.is_solid). Each needs the dragon and something
## else, which is why they go here rather than in Dragon.tick.
func tick() -> void:
	dragon.tick()
	if dragon.body[0] == collectible:
		dragon.grow(1)
		score += 1
		spawner()
