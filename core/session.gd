## One run at the game: the board and the dragon on it, from the first arrow key until
## a crash. Rules that involve more than the dragon (food, score, collisions) belong here.
class_name Session
extends RefCounted

enum State { WAITING, PLAYING, OVER }

const BASE_TICK_SECONDS := 0.16
const SPEED_STEP_SECONDS := 0.007
const MIN_TICK_SECONDS := 0.055

var board: Board
var valid_spawn = true
var dragon: Dragon
var score: int = 0
var rng: RandomNumberGenerator
var collectible: Vector2i
var state := State.WAITING
var crash_reason := ""


func _init(level: PackedStringArray, rng_seed := 1) -> void:
	board = Board.level_board(level)
	dragon = Dragon.new(board.size)
	for i in range(dragon.body.size()):
		if board.is_solid(dragon.body[i]):
			push_error("Error: dragon body cannot spawn where there is a wall")
			valid_spawn = false
	rng = RandomNumberGenerator.new()
	rng.seed = rng_seed
	spawner()


## Handle a directional input: the first valid arrow key starts the flight.
func steer(direction: Vector2i) -> void:
	if state == State.OVER:
		return
	if state == State.WAITING:
		if direction == -dragon.heading:
			return
		state = State.PLAYING
	dragon.turn(direction)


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


func tick_interval() -> float:
	return maxf(MIN_TICK_SECONDS, BASE_TICK_SECONDS - score * SPEED_STEP_SECONDS)


## One step of the rules: waits until started, ends on solid walls or self-collisions
## (moving into the cell the tail just vacated is safe), and grows on collectible pickup.
func tick() -> void:
	if state != State.PLAYING:
		return
	dragon.tick()
	var head := dragon.body[0]
	if board.is_solid(head):
		state = State.OVER
		crash_reason = "wall"
		return
	for i in range(1, dragon.body.size()):
		if dragon.body[i] == head:
			state = State.OVER
			crash_reason = "body"
			return
	if head == collectible:
		dragon.grow(1)
		score += 1
		spawner()
