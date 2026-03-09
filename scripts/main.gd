extends Control

const CELL := 20
const COLS := 25
const ROWS := 25
const START_SPEED := 0.11
const MIN_SPEED := 0.05
const SAVE_PATH := "user://leaderboards.cfg"

const DIR_UP := Vector2i(0, -1)
const DIR_DOWN := Vector2i(0, 1)
const DIR_LEFT := Vector2i(-1, 0)
const DIR_RIGHT := Vector2i(1, 0)

const COLOR_P1 := Color("00e5ff")
const COLOR_P2 := Color("ff6e00")
const COLOR_BG := Color("071126")
const COLOR_BG_ALT := Color("040913")
const COLOR_GRID := Color(0.0, 0.9, 1.0, 0.08)
const COLOR_TEXT := Color("e8f7ff")

enum GameState { MENU, PLAYING, PAUSED, DEAD, INITIALS }

var state: GameState = GameState.MENU
var mode := 1
var players: Array = []
var food := Vector2i.ZERO
var accumulator := 0.0
var step_speed := START_SPEED
var grid_time := 0.0
var board_rect := Rect2()

var leaderboard_1p: Array = []
var leaderboard_2p: Array = []

var header_label: Label
var leaderboard_label: Label
var hint_label: Label
var overlay_panel: PanelContainer
var overlay_title: Label
var overlay_subtitle: Label
var overlay_content: VBoxContainer
var initials_edit: LineEdit
var initials_button: Button
var pending_score := 0
var pending_winner_mode := 0
var pending_winner_label := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	randomize()
	_load_leaderboards()
	_build_ui()
	_layout_ui()
	prime_preview()
	show_mode_select()
	set_process(true)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if header_label == null or leaderboard_label == null or hint_label == null or overlay_panel == null:
			return
		_layout_ui()
		queue_redraw()


func _build_ui() -> void:
	header_label = Label.new()
	header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_label.add_theme_font_size_override("font_size", 26)
	header_label.add_theme_color_override("font_color", COLOR_TEXT)
	add_child(header_label)

	leaderboard_label = Label.new()
	leaderboard_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	leaderboard_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	leaderboard_label.add_theme_font_size_override("font_size", 17)
	leaderboard_label.add_theme_color_override("font_color", Color(0.7, 0.92, 1.0, 0.9))
	add_child(leaderboard_label)

	hint_label = Label.new()
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 16)
	hint_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	add_child(hint_label)

	overlay_panel = PanelContainer.new()
	overlay_panel.visible = true
	add_child(overlay_panel)

	var overlay_margin := MarginContainer.new()
	overlay_margin.add_theme_constant_override("margin_left", 28)
	overlay_margin.add_theme_constant_override("margin_top", 28)
	overlay_margin.add_theme_constant_override("margin_right", 28)
	overlay_margin.add_theme_constant_override("margin_bottom", 28)
	overlay_panel.add_child(overlay_margin)

	var overlay_box := VBoxContainer.new()
	overlay_box.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay_box.add_theme_constant_override("separation", 14)
	overlay_margin.add_child(overlay_box)

	overlay_title = Label.new()
	overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_title.add_theme_font_size_override("font_size", 40)
	overlay_title.add_theme_color_override("font_color", COLOR_P1)
	overlay_box.add_child(overlay_title)

	overlay_subtitle = Label.new()
	overlay_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_subtitle.add_theme_font_size_override("font_size", 18)
	overlay_subtitle.add_theme_color_override("font_color", Color(1, 1, 1, 0.82))
	overlay_box.add_child(overlay_subtitle)

	overlay_content = VBoxContainer.new()
	overlay_content.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay_content.add_theme_constant_override("separation", 10)
	overlay_box.add_child(overlay_content)

	update_header()
	refresh_leaderboard_text()


func _layout_ui() -> void:
	var board_size := Vector2(COLS * CELL, ROWS * CELL)
	var top_margin := 92.0
	var available_width := size.x
	var board_x: float = floor((available_width - board_size.x) * 0.5)
	board_rect = Rect2(Vector2(board_x, top_margin + 160.0), board_size)

	header_label.position = Vector2(0, 20)
	header_label.size = Vector2(size.x, 34)

	leaderboard_label.position = Vector2(0, 58)
	leaderboard_label.size = Vector2(size.x, 130)

	hint_label.position = Vector2(0, board_rect.position.y + board_rect.size.y + 18)
	hint_label.size = Vector2(size.x, 24)

	overlay_panel.position = board_rect.position
	overlay_panel.size = board_rect.size


func prime_preview() -> void:
	mode = 1
	players = [init_player(0)]
	place_food()
	update_header()
	update_hint()


func _process(delta: float) -> void:
	grid_time += delta
	if state == GameState.PLAYING:
		accumulator += delta
		while accumulator >= step_speed:
			accumulator -= step_speed
			step_game()
			if state != GameState.PLAYING:
				break
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		_handle_key(key_event.keycode)


func _handle_key(keycode: Key) -> void:
	if state == GameState.INITIALS:
		return

	if state == GameState.DEAD:
		if keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_W, KEY_A, KEY_S, KEY_D]:
			show_mode_select()
		return

	if state == GameState.MENU:
		if keycode == KEY_1:
			start_game(1)
		elif keycode == KEY_2:
			start_game(2)
		return

	if keycode == KEY_SPACE:
		if state == GameState.PLAYING:
			show_pause()
		elif state == GameState.PAUSED:
			resume_game()
		return

	if state != GameState.PLAYING:
		return

	match keycode:
		KEY_W:
			set_dir(0, DIR_UP)
		KEY_S:
			set_dir(0, DIR_DOWN)
		KEY_A:
			set_dir(0, DIR_LEFT)
		KEY_D:
			set_dir(0, DIR_RIGHT)

	if mode == 1:
		match keycode:
			KEY_UP:
				set_dir(0, DIR_UP)
			KEY_DOWN:
				set_dir(0, DIR_DOWN)
			KEY_LEFT:
				set_dir(0, DIR_LEFT)
			KEY_RIGHT:
				set_dir(0, DIR_RIGHT)
	else:
		match keycode:
			KEY_UP:
				set_dir(1, DIR_UP)
			KEY_DOWN:
				set_dir(1, DIR_DOWN)
			KEY_LEFT:
				set_dir(1, DIR_LEFT)
			KEY_RIGHT:
				set_dir(1, DIR_RIGHT)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("05101d"), true)
	_draw_background_glow()
	_draw_board()


func _draw_background_glow() -> void:
	var top_rect := Rect2(0, 0, size.x, size.y)
	draw_rect(top_rect, Color(0.02, 0.06, 0.12, 0.35), true)
	var halo_center := Vector2(size.x * 0.5, board_rect.position.y + board_rect.size.y * 0.45)
	draw_circle(halo_center, 360.0, Color(0.0, 0.85, 1.0, 0.035))
	draw_circle(halo_center + Vector2(0, 30), 220.0, Color(1.0, 0.4, 0.0, 0.025))


func _draw_board() -> void:
	if board_rect.size == Vector2.ZERO:
		return

	draw_rect(board_rect, COLOR_BG, true)
	draw_rect(board_rect.grow(2), Color(0.0, 0.85, 1.0, 0.18), false, 2.0)

	for x in range(COLS + 1):
		var pulse := 0.04 + sin(grid_time * 2.0 + float(x) * 0.35) * 0.015
		draw_line(
			board_rect.position + Vector2(x * CELL, 0),
			board_rect.position + Vector2(x * CELL, board_rect.size.y),
			Color(0.0, 0.9, 1.0, pulse),
			1.0
		)
	for y in range(ROWS + 1):
		var pulse_y := 0.04 + sin(grid_time * 2.0 + float(y) * 0.35) * 0.015
		draw_line(
			board_rect.position + Vector2(0, y * CELL),
			board_rect.position + Vector2(board_rect.size.x, y * CELL),
			Color(0.0, 0.9, 1.0, pulse_y),
			1.0
		)

	var colors := [COLOR_P1, COLOR_P2]
	for i in range(players.size()):
		_draw_trail(players[i], colors[i])
	for i in range(players.size()):
		_draw_bike(players[i], colors[i])
	_draw_food()


func _draw_trail(player: Dictionary, color: Color) -> void:
	var snake: Array = player["snake"]
	if snake.size() < 2:
		return

	for i in range(snake.size() - 1, 0, -1):
		var cell: Vector2i = snake[i]
		var t := float(i) / float(snake.size())
		var alpha := 0.18 if player["dead"] else (0.34 + 0.56 * (1.0 - t))
		var pos := board_rect.position + Vector2(cell.x * CELL, cell.y * CELL)
		draw_rect(Rect2(pos + Vector2(4, 4), Vector2(CELL - 8, CELL - 8)), _with_alpha(color, alpha * 0.26), true)
		draw_rect(Rect2(pos + Vector2(7, 7), Vector2(CELL - 14, CELL - 14)), _with_alpha(color, alpha), true)
		if i < snake.size() - 1:
			var prev: Vector2i = snake[i + 1]
			var dx := cell.x - prev.x
			var dy := cell.y - prev.y
			if abs(dx) + abs(dy) == 1:
				var min_x: int = min(cell.x, prev.x)
				var min_y: int = min(cell.y, prev.y)
				if dx != 0:
					var h_pos := board_rect.position + Vector2(min_x * CELL + 7, cell.y * CELL + 7)
					draw_rect(Rect2(h_pos, Vector2(CELL * 2 - 14, CELL - 14)), _with_alpha(color, alpha), true)
				else:
					var v_pos := board_rect.position + Vector2(cell.x * CELL + 7, min_y * CELL + 7)
					draw_rect(Rect2(v_pos, Vector2(CELL - 14, CELL * 2 - 14)), _with_alpha(color, alpha), true)


func _draw_bike(player: Dictionary, color: Color) -> void:
	var head: Vector2i = player["snake"][0]
	var center := board_rect.position + Vector2(head.x * CELL + CELL / 2.0, head.y * CELL + CELL / 2.0)
	if player["dead"]:
		for i in range(8):
			var angle := TAU * float(i) / 8.0 + grid_time * 5.0
			var dist := 5.0 + sin(grid_time * 8.0 + float(i)) * 3.0
			draw_circle(center + Vector2(cos(angle), sin(angle)) * dist, 1.8, _with_alpha(color, 0.7))
		return

	draw_circle(center, 10.0, _with_alpha(color, 0.12))
	var dir: Vector2i = player["dir"]
	if dir.x != 0:
		draw_rect(Rect2(center + Vector2(-6, -3), Vector2(12, 6)), color, true)
		var front := 1 if dir.x > 0 else -1
		var points := PackedVector2Array([
			center + Vector2(front * 6, -4),
			center + Vector2(front * 9, 0),
			center + Vector2(front * 6, 4)
		])
		draw_colored_polygon(points, color)
		draw_rect(Rect2(center + Vector2(front * 4, -4), Vector2(2, 1)), Color.WHITE, true)
		draw_rect(Rect2(center + Vector2(front * 4, 3), Vector2(2, 1)), Color.WHITE, true)
		draw_rect(Rect2(center + Vector2(-front * 4, -4), Vector2(2, 1)), Color.WHITE, true)
		draw_rect(Rect2(center + Vector2(-front * 4, 3), Vector2(2, 1)), Color.WHITE, true)
	else:
		draw_rect(Rect2(center + Vector2(-3, -6), Vector2(6, 12)), color, true)
		var front_y := 1 if dir.y > 0 else -1
		var points_y := PackedVector2Array([
			center + Vector2(-4, front_y * 6),
			center + Vector2(0, front_y * 9),
			center + Vector2(4, front_y * 6)
		])
		draw_colored_polygon(points_y, color)
		draw_rect(Rect2(center + Vector2(-4, front_y * 4), Vector2(1, 2)), Color.WHITE, true)
		draw_rect(Rect2(center + Vector2(3, front_y * 4), Vector2(1, 2)), Color.WHITE, true)
		draw_rect(Rect2(center + Vector2(-4, -front_y * 4), Vector2(1, 2)), Color.WHITE, true)
		draw_rect(Rect2(center + Vector2(3, -front_y * 4), Vector2(1, 2)), Color.WHITE, true)


func _draw_food() -> void:
	var pulse := sin(Time.get_ticks_msec() / 180.0) * 0.3 + 0.7
	var center := board_rect.position + Vector2(food.x * CELL + CELL / 2.0, food.y * CELL + CELL / 2.0)
	draw_circle(center, 11.0 + pulse * 2.0, Color(1, 1, 1, pulse * 0.12))
	var diamond := PackedVector2Array([
		center + Vector2(0, -6),
		center + Vector2(6, 0),
		center + Vector2(0, 6),
		center + Vector2(-6, 0)
	])
	draw_colored_polygon(diamond, Color(1, 1, 1, 0.75 + pulse * 0.2))
	draw_circle(center, 2.0, Color.WHITE)


func init_player(index: int) -> Dictionary:
	var cy := ROWS / 2
	if mode == 1:
		var cx := COLS / 2
		return {
			"snake": [Vector2i(cx, cy), Vector2i(cx - 1, cy), Vector2i(cx - 2, cy)],
			"dir": DIR_RIGHT,
			"next_dir": DIR_RIGHT,
			"score": 0,
			"dead": false
		}

	if index == 0:
		var sx := COLS / 4
		return {
			"snake": [Vector2i(sx, cy), Vector2i(sx - 1, cy), Vector2i(sx - 2, cy)],
			"dir": DIR_RIGHT,
			"next_dir": DIR_RIGHT,
			"score": 0,
			"dead": false
		}

	var sx2 := COLS * 3 / 4
	return {
		"snake": [Vector2i(sx2, cy), Vector2i(sx2 + 1, cy), Vector2i(sx2 + 2, cy)],
		"dir": DIR_LEFT,
		"next_dir": DIR_LEFT,
		"score": 0,
		"dead": false
	}


func start_game(selected_mode: int) -> void:
	mode = selected_mode
	players = [init_player(0)]
	if mode == 2:
		players.append(init_player(1))
	step_speed = START_SPEED
	accumulator = 0.0
	place_food()
	state = GameState.PLAYING
	overlay_panel.visible = false
	update_header()
	update_hint()


func show_mode_select() -> void:
	state = GameState.MENU
	overlay_panel.visible = true
	_clear_overlay_content()
	overlay_title.text = "Light Cycles"
	overlay_subtitle.text = "Pick a mode to start"
	var button_1p := _make_button("1 Player")
	button_1p.pressed.connect(func() -> void: start_game(1))
	overlay_content.add_child(button_1p)
	var button_2p := _make_button("2 Players")
	button_2p.modulate = Color(1.0, 0.65, 0.35)
	button_2p.pressed.connect(func() -> void: start_game(2))
	overlay_content.add_child(button_2p)
	update_header()
	update_hint()
	refresh_leaderboard_text()


func show_pause() -> void:
	state = GameState.PAUSED
	overlay_panel.visible = true
	_clear_overlay_content()
	overlay_title.text = "Paused"
	overlay_subtitle.text = "Press Space to resume"


func resume_game() -> void:
	state = GameState.PLAYING
	overlay_panel.visible = false
	accumulator = 0.0


func set_dir(player_index: int, new_dir: Vector2i) -> void:
	if player_index < 0 or player_index >= players.size():
		return
	var player: Dictionary = players[player_index]
	if player["dead"]:
		return
	var current_dir: Vector2i = player["dir"]
	if new_dir + current_dir == Vector2i.ZERO:
		return
	player["next_dir"] = new_dir
	players[player_index] = player


func step_game() -> void:
	var heads: Array = []
	for player in players:
		if player["dead"]:
			heads.append(null)
			continue
		player["dir"] = player["next_dir"]
		var head: Vector2i = player["snake"][0]
		heads.append(head + player["dir"])

	for i in range(players.size()):
		var player: Dictionary = players[i]
		if player["dead"]:
			continue
		var next_head: Vector2i = heads[i]
		if next_head.x < 0 or next_head.x >= COLS or next_head.y < 0 or next_head.y >= ROWS:
			player["dead"] = true
			players[i] = player
			continue
		for segment in player["snake"]:
			if segment == next_head:
				player["dead"] = true
				break
		if player["dead"]:
			players[i] = player
			continue
		for j in range(players.size()):
			if i == j:
				continue
			var other: Dictionary = players[j]
			if other["dead"]:
				continue
			for other_segment in other["snake"]:
				if other_segment == next_head:
					player["dead"] = true
					break
			if player["dead"]:
				break
		if player["dead"]:
			players[i] = player
			continue
		for j in range(players.size()):
			if i == j or heads[j] == null:
				continue
			if next_head == heads[j]:
				player["dead"] = true
				break
		players[i] = player

	for i in range(players.size()):
		var player: Dictionary = players[i]
		if player["dead"] or heads[i] == null:
			continue
		var snake: Array = player["snake"]
		snake.push_front(heads[i])
		if heads[i] == food:
			player["score"] += 1
			if mode == 1:
				step_speed = max(MIN_SPEED, START_SPEED - float(player["score"]) * 0.0015)
			place_food()
		else:
			snake.pop_back()
		player["snake"] = snake
		players[i] = player

	update_header()

	if mode == 1 and players[0]["dead"]:
		end_game()
	elif mode == 2:
		var alive_count := 0
		for player in players:
			if not player["dead"]:
				alive_count += 1
		if alive_count == 0:
			end_game()


func end_game() -> void:
	if mode == 1:
		var score: int = int(players[0]["score"])
		if _is_top_three(score):
			show_initials_prompt_1p(score)
		else:
			show_dead_screen()
	else:
		show_dead_screen_2p()
	refresh_leaderboard_text()


func show_initials_prompt_1p(score: int) -> void:
	state = GameState.INITIALS
	pending_score = score
	pending_winner_mode = 1
	overlay_panel.visible = true
	_clear_overlay_content()
	overlay_title.text = "Derezzed"
	overlay_subtitle.text = "Score: %d" % score
	_add_initials_form("Enter your initials", "_submit_initials")


func show_dead_screen() -> void:
	state = GameState.DEAD
	overlay_panel.visible = true
	_clear_overlay_content()
	overlay_title.text = "Derezzed"
	overlay_subtitle.text = "Score: %d" % players[0]["score"]
	var prompt := Label.new()
	prompt.text = "Press any key to continue"
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_color_override("font_color", Color(1, 1, 1, 0.62))
	overlay_content.add_child(prompt)


func show_dead_screen_2p() -> void:
	var p1_score: int = int(players[0]["score"])
	var p2_score: int = int(players[1]["score"])
	if p1_score == p2_score:
		show_2p_end_screen("Draw!")
		return

	state = GameState.INITIALS
	pending_winner_mode = 2
	pending_winner_label = "Player 1 Wins!" if p1_score > p2_score else "Player 2 Wins!"
	overlay_panel.visible = true
	_clear_overlay_content()
	overlay_title.text = pending_winner_label
	overlay_subtitle.text = "P1: %d   P2: %d" % [p1_score, p2_score]
	_add_initials_form("Winner initials", "_submit_initials")


func show_2p_end_screen(title_text: String) -> void:
	state = GameState.DEAD
	overlay_panel.visible = true
	_clear_overlay_content()
	overlay_title.text = title_text
	overlay_subtitle.text = "P1: %d   P2: %d" % [players[0]["score"], players[1]["score"]]
	var prompt := Label.new()
	prompt.text = "Press any key to continue"
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_color_override("font_color", Color(1, 1, 1, 0.62))
	overlay_content.add_child(prompt)


func _add_initials_form(label_text: String, submit_method: String) -> void:
	var form_label := Label.new()
	form_label.text = label_text
	form_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_content.add_child(form_label)

	initials_edit = LineEdit.new()
	initials_edit.placeholder_text = "AAA"
	initials_edit.max_length = 3
	initials_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	initials_edit.custom_minimum_size = Vector2(140, 42)
	initials_edit.text_submitted.connect(Callable(self, submit_method))
	overlay_content.add_child(initials_edit)

	initials_button = _make_button("OK")
	initials_button.pressed.connect(Callable(self, submit_method).bind(""))
	overlay_content.add_child(initials_button)

	initials_edit.grab_focus()


func _submit_initials(_unused := "") -> void:
	var initials := "___"
	if initials_edit:
		initials = initials_edit.text.to_upper().strip_edges()
		initials = _sanitize_initials(initials)

	if pending_winner_mode == 1:
		leaderboard_1p.append({"name": initials, "score": pending_score})
		leaderboard_1p.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
		if leaderboard_1p.size() > 3:
			leaderboard_1p.resize(3)
		show_dead_screen()
	else:
		var found := false
		for i in range(leaderboard_2p.size()):
			if leaderboard_2p[i]["name"] == initials:
				leaderboard_2p[i]["wins"] += 1
				found = true
				break
		if not found:
			leaderboard_2p.append({"name": initials, "wins": 1})
		leaderboard_2p.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["wins"] > b["wins"])
		if leaderboard_2p.size() > 3:
			leaderboard_2p.resize(3)
		show_2p_end_screen(pending_winner_label)

	_save_leaderboards()
	refresh_leaderboard_text()
	update_header()


func _sanitize_initials(raw: String) -> String:
	var filtered := ""
	for ch in raw:
		if ch.unicode_at(0) >= 65 and ch.unicode_at(0) <= 90:
			filtered += ch
		if filtered.length() == 3:
			break
	while filtered.length() < 3:
		filtered += "_"
	return filtered


func place_food() -> void:
	var occupied := {}
	for player in players:
		if player["dead"]:
			continue
		for segment in player["snake"]:
			occupied["%d,%d" % [segment.x, segment.y]] = true
	for _i in range(1000):
		var candidate := Vector2i(randi() % COLS, randi() % ROWS)
		if not occupied.has("%d,%d" % [candidate.x, candidate.y]):
			food = candidate
			return
	food = Vector2i(COLS / 2, ROWS / 2)


func update_header() -> void:
	if mode == 1 and players.size() > 0:
		header_label.text = "Score: %d      Best: %d" % [players[0]["score"], _best_score()]
	elif players.size() >= 2:
		header_label.text = "P1: %d      P2: %d" % [players[0]["score"], players[1]["score"]]
	else:
		header_label.text = "Light Cycles"


func update_hint() -> void:
	if mode == 2:
		hint_label.text = "P1: WASD    P2: Arrow Keys    Space: Pause"
	else:
		hint_label.text = "Arrow Keys or WASD    Space: Pause"


func refresh_leaderboard_text() -> void:
	var lines: Array[String] = []
	lines.append("HIGH SCORES")
	for i in range(3):
		if i < leaderboard_1p.size():
			lines.append("%d. %s  %d" % [i + 1, leaderboard_1p[i]["name"], leaderboard_1p[i]["score"]])
		else:
			lines.append("%d. ---  -" % [i + 1])
	if leaderboard_2p.size() > 0:
		lines.append("")
		lines.append("2P MOST WINS")
		for i in range(3):
			if i < leaderboard_2p.size():
				lines.append("%d. %s  %dW" % [i + 1, leaderboard_2p[i]["name"], leaderboard_2p[i]["wins"]])
			else:
				lines.append("%d. ---  -" % [i + 1])
	leaderboard_label.text = "\n".join(lines)


func _is_top_three(score: int) -> bool:
	if score <= 0:
		return false
	if leaderboard_1p.size() < 3:
		return true
	return score > leaderboard_1p[leaderboard_1p.size() - 1]["score"]


func _best_score() -> int:
	if leaderboard_1p.is_empty():
		return 0
	return leaderboard_1p[0]["score"]


func _load_leaderboards() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		leaderboard_1p = []
		leaderboard_2p = []
		return
	leaderboard_1p = cfg.get_value("scores", "single_player", [])
	leaderboard_2p = cfg.get_value("scores", "two_player", [])


func _save_leaderboards() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("scores", "single_player", leaderboard_1p)
	cfg.set_value("scores", "two_player", leaderboard_2p)
	cfg.save(SAVE_PATH)


func _clear_overlay_content() -> void:
	for child in overlay_content.get_children():
		child.queue_free()
	initials_edit = null
	initials_button = null


func _make_button(text_value: String) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(180, 44)
	return button


func _with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, alpha)
