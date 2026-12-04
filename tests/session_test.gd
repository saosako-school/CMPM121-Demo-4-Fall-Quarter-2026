extends "res://tests/test_case.gd"

var test_level: PackedStringArray = [
	"##########",
	"#        #",
	"#        #",
	"#        #",
	"#        #",
	"#        #",
	"#        #",
	"#        #",
	"#        #",
	"##########"
]

var broken_test_level: PackedStringArray = [
	"##########",
	"##########",
	"##########",
	"##########",
	"##########",
	"##########",
	"##########",
	"##########",
	"##########",
	"##########"
]


func test_dragon_cannot_spawn_in_wall() -> void:
	var session := Session.new(broken_test_level)
	assert_eq(session.valid_spawn, false)


func test_nothing_moves_until_first_arrow_key() -> void:
	var session := Session.new(test_level)
	var start_body := session.dragon.body.duplicate()
	session.tick()
	session.tick()
	assert_eq(session.dragon.body, start_body)
	assert_eq(session.state, Session.State.WAITING)

	session.steer(Vector2i.RIGHT)
	session.tick()
	assert_eq(session.state, Session.State.PLAYING)
	assert_eq(session.dragon.body[0], Vector2i(6, 5))


func test_a_tick_moves_the_dragon_head() -> void:
	var session := Session.new(test_level)
	session.steer(Vector2i.RIGHT)
	session.tick()
	assert_eq(session.dragon.body[0], Vector2i(6, 5))


func test_the_dragon_starts_on_open_floor_inside_a_wall() -> void:
	var session := Session.new(test_level)
	assert_true(session.board.is_solid(Vector2i(0, 0)))
	assert_true(not session.board.is_solid(session.dragon.body[0]))


func test_eating_grows_dragon_and_scores() -> void:
	var session := Session.new(test_level)
	session.collectible = session.dragon.body[0] + session.dragon.heading
	session.steer(Vector2i.RIGHT)
	session.tick()
	assert_eq(session.score, 1)
	session.tick()
	assert_eq(session.dragon.body.size(), 5)


func test_spanwer_never_places_on_body_or_walls() -> void:
	var session := Session.new(test_level)
	for i in range(50):
		session.spawner()
		assert_true(!session.board.is_solid(session.collectible))
		assert_true(!session.dragon.body.has(session.collectible))


func test_hitting_a_wall_ends_the_run() -> void:
	var session := Session.new(test_level)
	session.steer(Vector2i.RIGHT)
	for i in 4:
		session.tick()
	assert_eq(session.state, Session.State.OVER)
	assert_eq(session.crash_reason, "wall")
	var crashed_head := session.dragon.body[0]
	session.tick()
	assert_eq(session.dragon.body[0], crashed_head)


func test_biting_the_body_ends_the_run() -> void:
	var session := Session.new(test_level)
	session.dragon.body = [
		Vector2i(5, 5),
		Vector2i(4, 5),
		Vector2i(4, 4),
		Vector2i(5, 4),
		Vector2i(6, 4),
		Vector2i(6, 5),
		Vector2i(6, 6),
	]
	session.dragon.heading = Vector2i.RIGHT
	session.state = Session.State.PLAYING
	session.tick()
	assert_eq(session.state, Session.State.OVER)
	assert_eq(session.crash_reason, "body")


func test_chasing_tail_into_leaving_cell_is_safe() -> void:
	var session := Session.new(test_level)
	# 4-cell loop where the head steps into the cell the tail is just leaving.
	session.dragon.body = [
		Vector2i(5, 5),
		Vector2i(4, 5),
		Vector2i(4, 4),
		Vector2i(5, 4),
	]
	session.dragon.heading = Vector2i.RIGHT
	session.state = Session.State.PLAYING
	session.steer(Vector2i.UP)
	session.tick()
	assert_eq(session.state, Session.State.PLAYING)
	assert_eq(session.dragon.body[0], Vector2i(5, 4))


func test_two_quick_turns_inside_one_tick_after_start() -> void:
	var session := Session.new(test_level)
	session.steer(Vector2i.UP)
	session.steer(Vector2i.LEFT)
	session.tick()
	assert_eq(session.dragon.body[0], Vector2i(5, 4))
	session.tick()
	assert_eq(session.dragon.body[0], Vector2i(4, 4))


func test_speed_increases_with_pickups() -> void:
	var session := Session.new(Vector2i(10, 10))
	var start_interval := session.tick_interval()
	assert_eq(start_interval, Session.BASE_TICK_SECONDS)

	session.collectible = session.dragon.body[0] + session.dragon.heading
	session.steer(Vector2i.RIGHT)
	session.tick()
	assert_eq(session.score, 1)
	assert_true(session.tick_interval() < start_interval)

	session.score = 100
	assert_eq(session.tick_interval(), Session.MIN_TICK_SECONDS)
