extends "res://tests/test_case.gd"


func test_a_tick_moves_the_dragon_head() -> void:
	var session := Session.new(Vector2i(10, 10))
	session.tick()
	assert_eq(session.dragon.body[0], Vector2i(6, 5))


func test_the_dragon_starts_on_open_floor_inside_a_wall() -> void:
	var session := Session.new(Vector2i(10, 10))
	assert_true(session.board.is_solid(Vector2i(0, 0)))
	assert_true(not session.board.is_solid(session.dragon.body[0]))


func test_eating_grows_dragon_and_scores() -> void:
	var session := Session.new(Vector2i(10, 10))
	session.collectible = session.dragon.body[0] + session.dragon.heading
	session.tick()
	assert_eq(session.score, 1)
	session.tick()
	assert_eq(session.dragon.body.size(), 5)


func test_spanwer_never_places_on_body_or_walls() -> void:
	var session := Session.new(Vector2i(10, 10))
	for i in range(50):
		session.spawner()
		assert_true(!session.board.is_solid(session.collectible))
		assert_true(!session.dragon.body.has(session.collectible))
