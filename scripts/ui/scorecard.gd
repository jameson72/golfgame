## The scorecard strip: one column per hole with yards, par, the last golfer's
## score and the average from the last batch of simulated golfers.
extends PanelContainer

var grid: GridContainer


func _ready() -> void:
	grid = GridContainer.new()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 2)
	add_child(grid)


## yards, pars: Array[int] per hole. scores: Array of int or null.
## averages: Array of float or null. current: highlighted hole.
func refresh(yards: Array, pars: Array, scores: Array, averages: Array, current: int) -> void:
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	var n := yards.size()
	grid.columns = n + 2

	var total_yards := 0
	var total_par := 0
	var total_score := 0
	var all_scored := true
	var total_avg := 0.0
	var all_avg := true
	for i in n:
		total_yards += yards[i]
		total_par += pars[i]
		if scores[i] == null:
			all_scored = false
		else:
			total_score += scores[i]
		if averages[i] == null:
			all_avg = false
		else:
			total_avg += averages[i]

	_row("Hole", n, func(i): return str(i + 1), "Total", current)
	_row("Yards", n, func(i): return str(yards[i]), str(total_yards), current)
	_row("Par", n, func(i): return str(pars[i]), str(total_par), current)
	_row("Score", n, func(i): return _score_text(scores[i], pars[i]),
		(str(total_score) if all_scored else "-"), current)
	reset_size.call_deferred()
	_row("Average", n, func(i): return ("%.1f" % averages[i]) if averages[i] != null else "-",
		(("%.1f" % total_avg) if all_avg else "-"), current)


func _score_text(s, par: int) -> String:
	if s == null:
		return "-"
	var d: int = s - par
	if d < 0:
		return "%d (%d)" % [s, d]
	if d > 0:
		return "%d (+%d)" % [s, d]
	return str(s)


func _row(title: String, n: int, cell: Callable, total: String, current: int) -> void:
	var head := Label.new()
	head.text = title
	head.add_theme_color_override("font_color", Color(0.75, 0.85, 0.75))
	grid.add_child(head)
	for i in n:
		var l := Label.new()
		l.text = cell.call(i)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(44, 0)
		if i == current:
			l.add_theme_color_override("font_color", Color(1, 0.95, 0.5))
		grid.add_child(l)
	var t := Label.new()
	t.text = total
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.custom_minimum_size = Vector2(50, 0)
	grid.add_child(t)
