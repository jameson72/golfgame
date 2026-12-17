## Career mode screens: the new-career page (pick and name your pro), the career
## map of 14 sites with site details, the Pro screen, the career panel shown while
## you run a site, and the big-moment dialogs (tournament, results, win, fail).
## The host (main.gd) owns the course, the club and the career state.
extends CanvasLayer

const Sites = preload("res://scripts/career/sites.gd")
const Career = preload("res://scripts/career/career.gd")
const Tournament = preload("res://scripts/career/tournament.gd")
const PlayerGolf = preload("res://scripts/sim/player_golf.gd")
const CharacterSprites = preload("res://scripts/view/character_sprites.gd")
const TITLE_BG := "res://assets/ui/title_bg.png"

const KIND_COLOR := {"tournament": "gold", "celebrity": "violet", "rival": "salmon"}

var host # main.gd

var _root: Control
var _new_page: Control
var _map_page: Control
var _map_title: Label
var _site_buttons: Array = []
var _detail: RichTextLabel
var _start_button: Button
var _selected := 0
var _name_edit: LineEdit
var _pro_choice := ""
var _pro_buttons: Array = []

var panel: PanelContainer
var _panel_text: RichTextLabel
var pro_dialog: AcceptDialog
var _pro_text: RichTextLabel
var _pro_plus: Dictionary = {}
var _message: AcceptDialog
var _message_text: RichTextLabel
var _choice: ConfirmationDialog
var _choice_text: RichTextLabel
var _end_dialog: ConfirmationDialog
var _end_text: RichTextLabel
var _message_then := Callable()

## A tournament in progress: {field, field_scores, holes, total_par} while your
## pro is out on the course.
var _tourney: Dictionary = {}


func _ready() -> void:
	layer = 21
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(TITLE_BG):
		bg.texture = load(TITLE_BG)
	_root.add_child(bg)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.06, 0.04, 0.72)
	_root.add_child(dim)
	_new_page = _build_new_page()
	_map_page = _build_map_page()
	_build_dialogs()


func is_open() -> bool:
	return _root.visible


func _button(parent: Control, text: String, cb: Callable, min_w: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if min_w > 0.0:
		b.custom_minimum_size.x = min_w
	b.pressed.connect(func() -> void:
		if host != null:
			host.sfx.play("ui_click")
		cb.call())
	parent.add_child(b)
	return b


func _centered(child: Control) -> Control:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.add_child(child)
	cc.visible = false
	_root.add_child(cc)
	return cc


func _rich(min_size: Vector2) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.custom_minimum_size = min_size
	t.fit_content = true
	t.scroll_active = false
	return t


func close() -> void:
	_root.visible = false


# --- New career ----------------------------------------------------------------

func _build_new_page() -> Control:
	var panel_c := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel_c.add_child(box)
	var t := Label.new()
	t.text = "New career: who are you?"
	t.add_theme_font_size_override("font_size", 22)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var sub := Label.new()
	sub.text = "You run the club and you're its pro. Pick how you play; you start as a rookie and level up."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var group := ButtonGroup.new()
	for p in PlayerGolf.PROS:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.icon = CharacterSprites.load_set(p.character).idle[1]
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.custom_minimum_size = Vector2(200, 0)
		var style: String = {"rosa": "Big hitter", "walt": "Straight shooter", "june": "Silky putter"}.get(p.id, p.name)
		b.text = "%s\nPower %d\nAccuracy %d\nPutting %d" % [style, roundi(p.power * Career.ROOKIE * 100),
			roundi(p.accuracy * Career.ROOKIE * 100), roundi(p.putting * Career.ROOKIE * 100)]
		b.pressed.connect(func() -> void:
			_pro_choice = p.id
			if _name_edit.text.strip_edges() == "" or _is_pro_name(_name_edit.text):
				_name_edit.text = p.name)
		row.add_child(b)
		_pro_buttons.append(b)
	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(name_row)
	var nl := Label.new()
	nl.text = "Your name "
	name_row.add_child(nl)
	_name_edit = LineEdit.new()
	_name_edit.custom_minimum_size.x = 240
	_name_edit.max_length = 24
	name_row.add_child(_name_edit)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)
	_button(buttons, "Start career", _on_start_career, 180)
	_button(buttons, "Back", _back_to_title, 120)
	return _centered(panel_c)


static func _is_pro_name(s: String) -> bool:
	for p in PlayerGolf.PROS:
		if p.name == s:
			return true
	return false


func open_new_career() -> void:
	_pro_choice = PlayerGolf.PROS[0].id
	_pro_buttons[0].button_pressed = true
	_name_edit.text = PlayerGolf.PROS[0].name
	_root.visible = true
	_new_page.visible = true
	_map_page.visible = false


func _on_start_career() -> void:
	_name_edit.release_focus()
	host.begin_career(_pro_choice, _name_edit.text.strip_edges())


func _back_to_title() -> void:
	close()
	host.menus.open_title()


# --- Career map ----------------------------------------------------------------

func _build_map_page() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_map_title = Label.new()
	_map_title.add_theme_font_size_override("font_size", 22)
	_map_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_title.add_theme_color_override("font_outline_color", Color(0.05, 0.1, 0.05))
	_map_title.add_theme_constant_override("outline_size", 6)
	box.add_child(_map_title)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	for i in Sites.count():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(168, 84)
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(func() -> void:
			host.sfx.play("ui_click")
			_select(i))
		grid.add_child(b)
		_site_buttons.append(b)
	var detail_panel := PanelContainer.new()
	box.add_child(detail_panel)
	var dbox := VBoxContainer.new()
	detail_panel.add_child(dbox)
	_detail = _rich(Vector2(1000, 170))
	dbox.add_child(_detail)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	dbox.add_child(row)
	_start_button = _button(row, "Start this site", func() -> void: host.start_career_site(_selected), 200)
	_button(row, "Your pro", open_pro, 140)
	_button(row, "Save career...", func() -> void:
		close()
		host.menus.open_slots("save"), 160)
	_button(row, "Back to title", _back_to_title, 160)
	return _centered(box)


func open_map() -> void:
	var c = host.career
	_selected = int(c.run.index) if c.in_site() else c.unlocked
	_root.visible = true
	_new_page.visible = false
	_map_page.visible = true
	_refresh_map()


func _refresh_map() -> void:
	var c = host.career
	_map_title.text = "Career: %s, level %d%s" % [c.pro.name, int(c.pro.level),
		"   (career complete!)" if c.finished_career else ""]
	for i in Sites.count():
		var s := Sites.get_site(i)
		var b: Button = _site_buttons[i]
		var mark := "Open"
		if c.completed.has(s.id):
			mark = "Done"
		elif c.in_site() and int(c.run.index) == i:
			mark = "In progress"
		elif not c.site_open(i):
			mark = "Locked"
		b.text = "%d. %s\n%s\n%d holes, %s\n%s" % [i + 1, s.name, s.terrain_name, int(s.holes),
			Sites.event_kind_name(s.event.kind).to_lower(), mark]
		b.disabled = not c.site_open(i)
		b.modulate = Color(1, 1, 0.75) if i == _selected else Color.WHITE
	_select(_selected)


func _select(i: int) -> void:
	_selected = i
	var c = host.career
	for k in _site_buttons.size():
		_site_buttons[k].modulate = Color(1, 1, 0.75) if k == i else Color.WHITE
	var s := Sites.get_site(i)
	var ev: Dictionary = s.event
	var t := "[b]%d. %s[/b]  %s, %d holes, %d days, start with $%s\n%s\n\n" % [i + 1, s.name, s.terrain_name,
		int(s.holes), int(s.days), Sites._thousands(int(s.money) + (c.carry if not c.completed.has(s.id) else 0)), s.blurb]
	t += "[b]Goals[/b] (all three before day %d ends):\n" % int(s.days)
	for g in s.goals:
		t += "  %s\n" % Sites.goal_text(s, g)
	t += "[color=%s]Big moment: %s[/color] - %s" % [KIND_COLOR.get(ev.kind, "white"), Sites.event_kind_name(ev.kind), _event_blurb(ev)]
	_detail.text = t
	var here: bool = c.in_site() and int(c.run.index) == i
	_start_button.text = "Resume this site" if here else ("Replay this site" if c.completed.has(s.id) else "Start this site")
	_start_button.disabled = not c.site_open(i)


static func _event_blurb(ev: Dictionary) -> String:
	match ev.kind:
		"tournament":
			return "the %s comes to town on day %d. Touring pros, crowds, and your pro tees it up too. Purse $%s." % [
				ev.name, int(ev.day), Sites._thousands(int(ev.purse))]
		"celebrity":
			return "%s, %s, visits on day %d. Make sure the golfers are happy that day." % [ev.who, ev.blurb, int(ev.day)]
		"rival":
			return "%s down the road starts at %s stars and keeps improving. Out-rate them %d days running." % [
				ev.name, Sites._num(ev.start), int(ev.streak)]
	return ""


# --- Pro screen ----------------------------------------------------------------

func _build_dialogs() -> void:
	pro_dialog = AcceptDialog.new()
	pro_dialog.title = "Your pro"
	pro_dialog.ok_button_text = "Close"
	var box := VBoxContainer.new()
	pro_dialog.add_child(box)
	_pro_text = _rich(Vector2(380, 90))
	box.add_child(_pro_text)
	for s in Career.STATS:
		var row := HBoxContainer.new()
		box.add_child(row)
		var l := Label.new()
		l.custom_minimum_size.x = 260
		l.name = "L"
		row.add_child(l)
		var b := Button.new()
		b.text = "+"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			if host.career.spend_point(s):
				host.sfx.play("ui_click")
				host.career_changed()
				_refresh_pro())
		row.add_child(b)
		_pro_plus[s] = {"label": l, "button": b}
	add_child(pro_dialog)

	_message = AcceptDialog.new()
	_message.ok_button_text = "OK"
	_message_text = _rich(Vector2(460, 120))
	_message.add_child(_message_text)
	add_child(_message)
	_message.visibility_changed.connect(func() -> void:
		if not _message.visible and _message_then.is_valid():
			var cb := _message_then
			_message_then = Callable()
			cb.call_deferred())

	_choice = ConfirmationDialog.new()
	_choice_text = _rich(Vector2(460, 120))
	_choice.add_child(_choice_text)
	add_child(_choice)

	_end_dialog = ConfirmationDialog.new()
	_end_text = _rich(Vector2(460, 140))
	_end_dialog.add_child(_end_text)
	add_child(_end_dialog)


func open_pro() -> void:
	_refresh_pro()
	pro_dialog.popup_centered()


func _refresh_pro() -> void:
	var c = host.career
	var p: Dictionary = c.pro_stats()
	var lv := int(c.pro.level)
	var next := Career.xp_for_level(lv + 1)
	var xp_line := "max level" if lv >= Career.MAX_LEVEL else "%d / %d XP to level %d" % [int(c.pro.xp), next, lv + 1]
	_pro_text.text = "[b]%s[/b], level %d\n%s\nSkill points to spend: [b]%d[/b]\n\nPlay holes yourself (P), win tournaments and finish sites to earn XP." % [
		c.pro.name, lv, xp_line, int(c.pro.unspent)]
	for s in Career.STATS:
		var v: float = p[s]
		_pro_plus[s].label.text = "%s  %d / 100" % [s.capitalize(), roundi(v * 100.0)]
		_pro_plus[s].button.disabled = int(c.pro.unspent) <= 0 or v >= 1.0


# --- Career panel (while running a site) ------------------------------------------

## Builds the small career panel in the game's UI layer (left, under the toolbar).
func build_panel(ui_layer: CanvasLayer) -> void:
	panel = PanelContainer.new()
	panel.position = Vector2(6, host.TOP_H + 4)
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_panel_text = _rich(Vector2(300, 0))
	_panel_text.add_theme_font_size_override("normal_font_size", 12)
	_panel_text.add_theme_font_size_override("bold_font_size", 12)
	box.add_child(_panel_text)
	var row := HBoxContainer.new()
	box.add_child(row)
	for spec in [["Your pro", open_pro], ["Career map", func() -> void:
			if not host.busy:
				open_map()]]:
		var b := Button.new()
		b.text = spec[0]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(spec[1])
		row.add_child(b)


func refresh_panel() -> void:
	if panel == null:
		return
	var c = host.career
	panel.visible = c != null and c.in_site()
	if not panel.visible:
		return
	var s: Dictionary = c.site()
	var club = host.club
	var left: int = c.days_left(club)
	var t := "[b]%s[/b]  Day %d of %d" % [s.name, mini(int(club.day), int(c.run.deadline)), int(c.run.deadline)]
	if c.run.status == "playing":
		t += "  ([color=%s]%d left[/color])" % ["salmon" if left <= 7 else "white", maxi(0, left)]
	t += "\n"
	for k in s.goals.size():
		var g: Dictionary = s.goals[k]
		var done: bool = c.run.met[k]
		t += "%s %s%s\n" % ["[color=lime]+[/color]" if done else "-", Sites.goal_text(s, g), _progress(g, done)]
	var ev: Dictionary = s.event
	if not bool(c.run.event_done):
		match ev.kind:
			"tournament", "celebrity":
				t += "[color=%s]%s: day %d[/color]\n" % [KIND_COLOR[ev.kind], ev.name, int(c.run.event_day)]
			"rival":
				t += "[color=salmon]%s: %.2f stars, you lead %d of %d days[/color]\n" % [ev.name, float(c.run.rival_rep),
					int(c.run.rival_streak), int(ev.streak)]
	if int(c.run.bankrupt_days) > 0:
		t += "[color=salmon]In the red %d of %d days![/color]\n" % [int(c.run.bankrupt_days), Career.BANKRUPT_DAYS]
	if int(c.pro.unspent) > 0:
		t += "[color=gold]%s has %d skill point%s to spend[/color]\n" % [c.pro.name, int(c.pro.unspent),
			"" if int(c.pro.unspent) == 1 else "s"]
	_panel_text.text = t.strip_edges()


func _progress(g: Dictionary, done: bool) -> String:
	if done:
		return ""
	var club = host.club
	match g.kind:
		"holes":
			return "  (%d)" % club.playable_holes(host.course).size()
		"rep":
			return "  (%.2f)" % club.reputation
		"money":
			return "  ($%s)" % Sites._thousands(club.money)
		"members":
			return "  (%d)" % club.members.size()
	return ""


# --- Messages, win and fail ---------------------------------------------------------

## then: called once when the player closes the message.
func show_message(title: String, text: String, then: Callable = Callable()) -> void:
	_message_then = then
	_message.title = title
	_message_text.text = text
	_popup_when_free(_message)


## Shows the notes from a day's end (goals, events, warnings) in the log, and the
## win or fail dialog when the site ends.
func handle_notes(notes: Array) -> void:
	for n in notes:
		match n.kind:
			"goal":
				host._log("[color=gold]%s[/color]" % n.text)
			"event":
				host._log("[color=violet][b]%s[/b][/color]" % n.text)
			"warn":
				host._log("[color=orange]%s[/color]" % n.text)
	for n in notes:
		if n.kind == "won":
			_show_win()
			return
		if n.kind == "failed":
			_show_fail(n.text)
			return
	refresh_panel()


func _show_win() -> void:
	var c = host.career
	var name: String = c.site().name
	var club = host.club
	var reward: Dictionary = c.claim_win(club)
	host.sfx.play("crowd_cheer")
	var t := "[b]%s is complete![/b]\n\nYour pro earns %d XP%s." % [name, reward.xp,
		" and %d level%s" % [reward.levels, "" if reward.levels == 1 else "s"] if reward.levels > 0 else ""]
	if reward.carry > 0:
		t += "\n$%s of your bank comes with you to the next site." % Sites._thousands(reward.carry)
	if reward.last:
		t += "\n\n[color=gold][b]You've finished the career![/b] Crown Ridge is the finest course in the land, and you built it.[/color]"
	else:
		t += "\n\nNext up: [b]%s[/b]." % Sites.get_site(c.unlocked).name
	host.career_changed()
	_end_dialog.title = "Site complete"
	_end_text.text = t
	_end_dialog.ok_button_text = "Career map"
	_end_dialog.cancel_button_text = "Keep playing here"
	_connect_once(_end_dialog.confirmed, open_map)
	_popup_when_free(_end_dialog)


func _show_fail(reason: String) -> void:
	var c = host.career
	var i := int(c.run.index)
	host.sfx.play("crowd_groan")
	host.career_changed()
	_end_dialog.title = "Site failed"
	_end_text.text = "[b]%s failed.[/b]\n%s\n\nYour pro keeps every level they earned. Try the site again from fresh land?" % [
		c.site().name, reason]
	_end_dialog.ok_button_text = "Try again"
	_end_dialog.cancel_button_text = "Career map"
	_connect_once(_end_dialog.confirmed, func() -> void: host.start_career_site(i))
	_connect_once(_end_dialog.canceled, func() -> void:
		c.run = {}
		host.career_changed()
		open_map())
	_popup_when_free(_end_dialog)


## Pops d up once the day report and other popups are closed (only one popup
## can hold the screen at a time).
func _popup_when_free(d: Window) -> void:
	while _other_popup_open(d):
		await get_tree().create_timer(0.2).timeout
	d.popup_centered()


func _other_popup_open(d: Window) -> bool:
	for w in [host.day_report, host.goals_dialog, _message, _choice, pro_dialog]:
		if w != null and w != d and w.visible:
			return true
	return false


## Connects cb to sig for the next emit only, dropping any earlier one-shot handlers
## of this dialog.
func _connect_once(sig: Signal, cb: Callable) -> void:
	for d in [_end_dialog.confirmed, _end_dialog.canceled]:
		for conn in d.get_connections():
			d.disconnect(conn.callable)
	sig.connect(cb, CONNECT_ONE_SHOT)


# --- Tournament ------------------------------------------------------------------

## The tournament day has come: host it now (if the course is ready) or put it back.
func tournament_prompt() -> void:
	var c = host.career
	var ev: Dictionary = c.site().event
	var club = host.club
	if not c.tournament_ready(club, host.course):
		var day: int = c.postpone_event(club)
		host._update_money()
		refresh_panel()
		show_message(ev.name, "The [b]%s[/b] was due today, but the course doesn't have %d playable holes yet.\n\nThe organisers have put it back to [b]day %d[/b], and the papers noticed (%.1f stars)." % [
			ev.name, int(c.site().holes), day, Career.POSTPONE_REP])
		return
	for conn in _choice.confirmed.get_connections():
		_choice.confirmed.disconnect(conn.callable)
	for conn in _choice.canceled.get_connections():
		_choice.canceled.disconnect(conn.callable)
	var holes: Array = club.playable_holes(host.course)
	_choice.title = ev.name
	_choice_text.text = "[b]The %s is today![/b]\n%d touring pros are here and the gallery is filling up. Purse $%s: 50%% to the winner, then 25%% and 15%%.\n\nYou're in the field. Play your round yourself (all %d holes), or let it play out?" % [
		ev.name, Tournament.FIELD_SIZE, Sites._thousands(int(ev.purse)), holes.size()]
	_choice.ok_button_text = "Play my round"
	_choice.cancel_button_text = "Let it play out"
	_choice.confirmed.connect(func() -> void: _start_tournament(true), CONNECT_ONE_SHOT)
	_choice.canceled.connect(func() -> void: _start_tournament(false), CONNECT_ONE_SHOT)
	_choice.popup_centered()


func _start_tournament(play_it: bool) -> void:
	var c = host.career
	var ev: Dictionary = c.site().event
	var course = host.course
	var holes: Array = host.club.playable_holes(course)
	var total_par := 0
	for i in holes:
		total_par += course.par_of(i)
	var field: Array = Tournament.make_field(float(ev.field), host.rng)
	var field_scores: Array = []
	# The field goes out on the course; you're in the middle of the draw.
	var golfers: Array = []
	for f in field:
		var rounds: Array = []
		field_scores.append(Tournament.sim_round(course, holes, f.skill, host.rng, rounds))
		golfers.append({"name": f.name, "rounds": rounds})
	_tourney = {"field": field, "field_scores": field_scores, "holes": holes, "total_par": total_par}
	host.event_running = true
	if play_it:
		host._log("\n[b]%s[/b]: you're on the first tee, with the field out ahead and behind. Scores go up when you finish." % ev.name)
		# Half the field tees off before you; the rest are a little way back.
		var ahead: Array = golfers.slice(0, golfers.size() / 2)
		host.crowd.start({"golfers": ahead + golfers.slice(golfers.size() / 2)}, course)
		course.current = holes[0]
		host.play.start(c.pro_stats(), true)
	else:
		var rounds: Array = []
		var scores: Array = Tournament.sim_round(course, holes, Tournament.pro_sim_skill(c.pro_stats()), host.rng, rounds)
		golfers.insert(golfers.size() / 2, {"name": c.pro.name, "rounds": rounds, "look": c.pro.character})
		_tourney.you = scores
		host.set_clock(host.clock_resume)
		host._log("\n[b]%s[/b]: the field is out. Watch %s play, or speed the clock up." % [ev.name, c.pro.name])
		host.crowd.start({"golfers": golfers}, course)
		host._focus_hole(holes[0])


## The tournament crowd finished (let it play out): post the scores.
func on_crowd_finished() -> void:
	if _tourney.is_empty() or not _tourney.has("you"):
		return
	_finish_tournament(_tourney.you)


## Whether a big-moment dialog is up, so the clock should wait.
func holds_clock() -> bool:
	return _choice.visible or _message.visible or _end_dialog.visible or pro_dialog.visible


## Play mode ended (host forwards play.stopped). Holes you didn't finish count as
## a pick-up (the simulation's maximum).
func on_play_stopped(scores: Dictionary) -> void:
	if _tourney.is_empty():
		return
	var out: Array = []
	for i in _tourney.holes:
		out.append(int(scores.get(i, 10)))
	_finish_tournament(out)


func _finish_tournament(you_scores: Array) -> void:
	var c = host.career
	var ev: Dictionary = c.site().event
	var t := _tourney
	_tourney = {}
	host.event_running = false
	host.crowd.stop()
	var rows: Array = Tournament.leaderboard(t.field, t.field_scores, c.pro.name, you_scores, t.total_par, int(ev.purse))
	var res: Dictionary = c.finish_tournament(host.club, host.course, rows, t.holes)
	var s := "[b]%s: final leaderboard[/b]\n\n" % ev.name
	for r in rows:
		var line := "%2d. %s  %d (%s)%s" % [r.place, r.name, r.total, _vs(r.vs_par),
			"  $%s" % Sites._thousands(r.prize) if r.prize > 0 else ""]
		s += ("[color=gold][b]%s[/b][/color]\n" % line) if r.you else line + "\n"
	s += "\nYou finished [b]%s[/b]" % _ordinal(res.place)
	if res.prize > 0:
		s += " and won [b]$%s[/b]" % Sites._thousands(res.prize)
	s += ". Gate money $%s. Hosting: %+.2f stars%s.\nYour pro earns %d XP%s." % [Sites._thousands(res.gate), res.rep_change,
		"" if res.rep_change > 0 else " (the course was worn)", res.xp,
		" (level up!)" if res.levels > 0 else ""]
	host._log("[color=gold][b]%s: you finished %s.[/b][/color]" % [ev.name, _ordinal(res.place)])
	host.sfx.play("crowd_cheer" if res.place <= 3 else "cash_register")
	host.career_changed()
	show_message(ev.name, s, func() -> void:
		host.after_career_day(res.report)
		host.set_clock(host.clock_resume))


static func _vs(d: int) -> String:
	return "E" if d == 0 else "%+d" % d


static func _ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		suffix = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
	return "%d%s" % [n, suffix]
