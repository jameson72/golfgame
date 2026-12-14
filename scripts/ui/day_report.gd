## A pop-up that shows the end-of-day report from club.simulate_day().
extends AcceptDialog

const GolferTypes = preload("res://scripts/sim/golfer_types.gd")
const HoleTraits = preload("res://scripts/sim/hole_traits.gd")

var text: RichTextLabel


func _ready() -> void:
	title = "End of day"
	ok_button_text = "Close"
	text = RichTextLabel.new()
	text.bbcode_enabled = true
	text.custom_minimum_size = Vector2(520, 460)
	text.fit_content = false
	add_child(text)


func show_report(r: Dictionary) -> void:
	title = "End of day %d" % r.day
	var s := ""
	if r.closed:
		s += "[b]The course was closed.[/b]\n%s\n" % r.reason
		if r.get("members", 0) > 0 or r.get("quit", 0) > 0:
			s += "Members: %d" % r.members
			if r.quit > 0:
				s += ", [color=salmon]%d cancelled[/color]" % r.quit
			s += "\n"
		s += "\n"
	else:
		s += "[b]%d golfers played[/b]" % r.visitors
		if r.turned_away > 0:
			s += ", %d turned away by the price" % r.turned_away
		s += ".\n"
		var parts: Array = []
		for id in r.by_type:
			if r.by_type[id] > 0:
				parts.append("%s %d" % [GolferTypes.get_type(id).name, r.by_type[id]])
		if not parts.is_empty():
			s += ", ".join(parts) + "\n"
		if r.get("members_played", 0) > 0:
			s += "%d of them were members.\n" % r.members_played
		s += "Average happiness: %d / 100\n" % roundi(r.avg_satisfaction)
		if r.get("joined", 0) > 0 or r.get("quit", 0) > 0 or r.get("members", 0) > 0:
			s += "Members: %d" % r.members
			if r.joined > 0:
				s += ", [color=lightgreen]%d joined[/color]" % r.joined
			if r.quit > 0:
				s += ", [color=salmon]%d cancelled[/color]" % r.quit
			s += "\n"
		s += "Pace of play: %s\n\n" % pace_text(r.get("avg_wait_per_hole", 0.0))
	s += "[b]Money[/b]\n"
	s += "Green fees  [color=lightgreen]+$%s[/color]\n" % _money(r.get("fees", r.income))
	if r.get("dues", 0) > 0:
		s += "Membership dues  [color=lightgreen]+$%s[/color]\n" % _money(r.dues)
	if r.get("shop_income", 0) > 0:
		s += "Clubhouse, shop and food  [color=lightgreen]+$%s[/color]\n" % _money(r.shop_income)
	var wages: int = r.get("wages", 0)
	s += "Upkeep  [color=salmon]-$%s[/color]\n" % _money(r.upkeep - wages)
	if wages > 0:
		s += "Staff wages  [color=salmon]-$%s[/color]\n" % _money(wages)
	var col := "lightgreen" if r.profit >= 0 else "salmon"
	s += "Profit  [color=%s]%s$%s[/color]   Balance %s\n" % [col, "+" if r.profit >= 0 else "-", _money(absi(r.profit)), money_text(r.money)]
	s += "Reputation: %s (%.1f stars)\n\n" % [stars(r.reputation), r.reputation]

	if not r.hole_stats.is_empty():
		s += "[b]Holes[/b]\n"
		var best := signature_hole(r.hole_stats)
		for h in r.hole_stats:
			s += "Hole %d (par %d): avg %.1f, rated %s" % [h.hole, h.par, h.avg_strokes, stars(h.rating)]
			if h.hole == best:
				s += " [color=gold]signature hole[/color]"
			var traits: Array = h.get("traits", [])
			if not traits.is_empty():
				s += "  [i]%s[/i]" % ", ".join(PackedStringArray(HoleTraits.names(traits)))
			var notes: Array = []
			if h.water_share >= 0.1:
				notes.append("%d%% found water" % roundi(h.water_share * 100.0))
			if h.sand_share >= 0.2:
				notes.append("%d%% found sand" % roundi(h.sand_share * 100.0))
			if h.get("condition", 100.0) < 75.0:
				notes.append("worn, condition %d%%" % roundi(h.condition))
			if h.three_putt_share >= 0.15:
				notes.append("%d%% three-putted" % roundi(h.three_putt_share * 100.0))
			if not notes.is_empty():
				s += "  [color=gray](%s)[/color]" % ", ".join(notes)
			s += "\n"
		s += "\n"

	for g in r.get("goals", []):
		s += "[color=gold]Goal reached: %s. Reward $%s.[/color]\n\n" % [g.text, _money(g.reward)]
	var tip := tip_for(r)
	if tip != "":
		s += "[color=khaki]Tip: %s[/color]\n\n" % tip

	if not r.feed.is_empty():
		s += "[b]What golfers said[/b]\n"
		for f in r.feed:
			s += "[i]\"%s\"[/i]%s\n" % [f[0], "  x%d" % f[1] if f[1] > 1 else ""]
		s += "\n"

	if not r.golfers.is_empty():
		s += "[b]Golfers[/b]\n"
		for g in r.golfers:
			var d: int = g.total - g.par_total
			s += "%s, %s: %d (%s), happiness %d\n" % [
				g.name, GolferTypes.get_type(g.type).name, g.total,
				("%+d" % d) if d != 0 else "E", g.satisfaction]
	text.text = s
	popup_centered()


## A summary of several days (from "Run a week"): one line per day, totals,
## and the comments heard most often over the week.
func show_week(reports: Array, course) -> void:
	if reports.is_empty():
		return
	title = "Week ending day %d" % reports[-1].day
	text.text = week_text(reports, course)
	popup_centered()


static func week_text(reports: Array, course) -> String:
	var s := "[b]Day by day[/b]\n"
	var visitors := 0
	var profit := 0
	var feed := {}
	for r in reports:
		visitors += r.visitors
		profit += r.profit
		if r.closed:
			s += "Day %d: closed\n" % r.day
			continue
		var col := "lightgreen" if r.profit >= 0 else "salmon"
		s += "Day %d: %d golfers, happiness %d, pace %s, profit [color=%s]%s$%s[/color]\n" % [
			r.day, r.visitors, roundi(r.avg_satisfaction), pace_text(r.get("avg_wait_per_hole", 0.0)).split(",")[0],
			col, "+" if r.profit >= 0 else "-", _money(absi(r.profit))]
		for f in r.feed:
			feed[f[0]] = feed.get(f[0], 0) + f[1]
	var last: Dictionary = reports[-1]
	var col := "lightgreen" if profit >= 0 else "salmon"
	s += "\n[b]Week[/b]\n%d golfers, profit [color=%s]%s$%s[/color]\nBalance %s   Reputation %s (%.1f stars)\n\n" % [
		visitors, col, "+" if profit >= 0 else "-", _money(absi(profit)), money_text(last.money),
		stars(last.reputation), last.reputation]
	if course != null and course.holes.size() > 0:
		var conds: Array = []
		for i in course.holes.size():
			if course.hole_ready(i):
				conds.append("%d: %d%%" % [i + 1, roundi(course.holes[i].get("condition", 100.0))])
		s += "[b]Condition now[/b] (hole: %%)\n%s\n\n" % ", ".join(PackedStringArray(conds))
	if not feed.is_empty():
		s += "[b]Heard often this week[/b]\n"
		var keys: Array = feed.keys()
		keys.sort_custom(func(a, b): return feed[a] > feed[b] or (feed[a] == feed[b] and a < b))
		for k in keys.slice(0, 8):
			s += "[i]\"%s\"[/i]  x%d\n" % [k, feed[k]]
	return s


static func stars(v: float) -> String:
	var full := roundi(v)
	return "*".repeat(full) + "-".repeat(5 - full)


static func _money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out


## "$1,234" or "-$1,234".
static func money_text(v: int) -> String:
	return ("-$" if v < 0 else "$") + _money(v)


## Average tee wait per golfer per hole (replay seconds) as words. GUESS thresholds.
static func pace_text(wait_per_hole: float) -> String:
	if wait_per_hole < 1.3:
		return "brisk, hardly any waiting"
	if wait_per_hole < 3.3:
		return "steady, a little waiting on tees"
	if wait_per_hole < 6.7:
		return "slow, golfers queue on tees"
	return "crawling, long queues on tees"


## The best-rated hole number, if a course of 2+ holes has one rated 3.5 stars or
## more that stands out from the rest; otherwise -1. GUESS thresholds.
static func signature_hole(stats: Array) -> int:
	if stats.size() < 2:
		return -1
	var best: Dictionary = stats[0]
	for h in stats:
		if h.rating > best.rating:
			best = h
	if best.rating < 3.5:
		return -1
	for h in stats:
		if h != best and h.rating > best.rating - 0.25:
			return -1
	return best.hole


## One piece of advice from the day's numbers, or "". GUESS thresholds.
static func tip_for(r: Dictionary) -> String:
	if r.closed:
		return ""
	var worst := 100.0
	for h in r.hole_stats:
		worst = minf(worst, h.get("condition", 100.0))
	if worst < 60.0:
		return "the course is getting worn. Hire another greenskeeper."
	if r.get("avg_wait_per_hole", 0.0) >= 3.3:
		return "golfers are queuing on tees. A marshal or a cart barn would speed things up."
	if r.turned_away > r.visitors - r.get("members_played", 0):
		return "more golfers left at the price than played. Try a lower fee."
	if r.avg_satisfaction >= 75.0 and r.turned_away == 0 and r.visitors > 0:
		return "everyone is happy and nobody balked at the price. You could charge more."
	return ""

