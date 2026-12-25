extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://preview.png")
	var s = game.sim
	for p in [Vector2i(19,16),Vector2i(23,16)]:
		s.order(p,s.HARVEST)
	for i in 47: s.tick()
	s.order(Vector2i(20,17),s.DIG)
	for i in 200: s.tick()
	game.refresh()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://materials.png")
	for p in [Vector2i(19,16),Vector2i(23,16)]:
		s.order(p,s.HARVEST)
	for i in 45: s.tick()
	game.action("research")
	game.action("learn/Fiber binding")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://research.png")
	game.action("back")
	s.order(Vector2i(26,16),s.NEST)
	while s.ticks < 1065:
		if s.ticks == 890: s.order(Vector2i(29,16),s.HARVEST)
		s.tick()
	game.sim.events.clear()
	game.sim.notices.clear()
	game.refresh()
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://outpost.png")
	game.action("population")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://population.png")
	quit()
