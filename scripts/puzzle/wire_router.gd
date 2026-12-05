@tool
extends RefCounted
# Keeps wires that run along the same line apart, so you can tell which goes where.
# Every wire (DoorWire, TurretWire) hands its paths in here each frame: points joined by
# straight horizontal / vertical runs. Runs in the same room that lie on top of each other
# (or within a pixel or two) are spread into side-by-side lanes LANE pixels apart. The
# lanes are ordered so that each wire leaves the bundle on the side it turns toward, and
# wires running together round corners keep the same order all the way, so they don't
# cross each other.
# Wires also go round any door in the room that isn't their own (keeping CLEARANCE pixels
# off it), so a wire never looks like it runs into a door it isn't wired to.
# Use it through a preload: const WireRouter := preload("res://scripts/puzzle/wire_router.gd")

const LANE := 5        # from one wire to the next in a bundle: a 4-pixel conduit (conduit.gd) and a 1-pixel gap
const CLEARANCE := 4   # a wire going round a door keeps this many pixels off it

static var _wires := {}    # owner's instance id -> {"room": room's instance id, "paths": its paths, "door": its door's gap}
static var _routed := {}   # owner's instance id -> its paths, moved into their lanes
static var _dirty := false


# One straight run of a wire.
class Run:
	var wire: int        # which wire of the room (index into its list)
	var k: int           # which run of that wire
	var id := -1         # index in the room's list of runs (-1: not in it)
	var dir := 1         # 1: the wire runs from lo to hi, -1: from hi to lo
	var axis: int        # 0: horizontal (runs along x), 1: vertical (along y), -1: neither (left alone)
	var at: float        # where it is across: y for a horizontal run, x for a vertical one
	var lo: float        # where it starts and ends along (lo < hi)
	var hi: float
	var turn_lo := 0     # which way the wire carries on at each end, across: -1 / 1, or 0 where it ends
	var turn_hi := 0
	var shift := 0.0     # how far it's moved across, into its lane
	var keep: Array[Rect2] = []   # the doors its wire goes round (see _keep_outs)

	func overlap(other: Run) -> float:
		return minf(hi, other.hi) - maxf(lo, other.lo)


## Hands in `owner`'s wire paths for this frame (cheap when nothing has moved). `door` is
## the gap (in world coordinates) of the door they run to: every other wire in the room
## goes round it. A door with no wires of its own still hands in its gap.
static func submit(owner: Node, paths: Array[PackedVector2Array], door := Rect2()) -> void:
	var id := owner.get_instance_id()
	var room := _room_of(owner)
	var old = _wires.get(id)
	if old != null and old["room"] == room and old["door"] == door and old["paths"] == paths:
		return
	_wires[id] = {"room": room, "paths": paths.duplicate(), "door": door}
	_dirty = true


## Forgets `owner`'s wires (call it when the owner leaves the tree).
static func remove(owner: Node) -> void:
	if _wires.erase(owner.get_instance_id()):
		_dirty = true


## `owner`'s paths moved apart from the other wires they share a line with, in the order
## they were handed in.
static func routed(owner: Node) -> Array:
	if _dirty:
		_route_all()
	return _routed.get(owner.get_instance_id(), [])


static func _room_of(node: Node) -> int:
	while node != null and not node is Room:
		node = node.get_parent()
	return 0 if node == null else node.get_instance_id()


static func _route_all() -> void:
	_dirty = false
	_routed.clear()
	# Each room on its own: wires never run between rooms.
	var rooms := {}   # room's id -> {"wires": [[owner id, path index, path], ...], "doors": [[owner id, gap], ...]}
	for id in _wires:
		var entry: Dictionary = _wires[id]
		var paths: Array = entry["paths"]
		var out: Array[PackedVector2Array] = []
		out.resize(paths.size())
		_routed[id] = out
		var room: Dictionary = rooms.get_or_add(entry["room"], {"wires": [], "doors": []})
		if entry["door"].has_area():
			room["doors"].append([id, entry["door"]])
		for i in paths.size():
			room["wires"].append([id, i, paths[i]])
	for room in rooms.values():
		_route_room(room["wires"], room["doors"])


static func _route_room(wires: Array, doors: Array) -> void:
	# The same order every time, so lanes don't swap from one frame to the next.
	wires.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var points: Array[PackedVector2Array] = []
	var runs_of: Array = []   # each wire's runs, in order
	var runs: Array[Run] = [] # every run in the room
	for w in wires.size():
		var keep := _keep_outs(doors, wires[w][0])
		var pts := _simplify(wires[w][2])
		for attempt in 4:   # going round one door can take a wire into another
			var before := pts
			for area in keep:
				pts = _simplify(_around(pts, area))
			if pts == before:
				break
		points.append(pts)
		var mine: Array[Run] = []
		for k in pts.size() - 1:
			var run := _make_run(pts, k)
			run.wire = w
			run.k = k
			run.keep = keep
			mine.append(run)
			if run.axis >= 0:
				run.id = runs.size()
				runs.append(run)
		runs_of.append(mine)
	_lay_lanes(runs, _orders(runs, runs_of))
	for w in wires.size():
		_routed[wires[w][0]][wires[w][1]] = _moved(points[w], runs_of[w])


# The path without repeated points or corners that carry straight on.
static func _simplify(path: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in path:
		var last := out.size() - 1
		if last >= 0 and out[last] == p:
			continue
		if last >= 1 and (out[last] - out[last - 1]).normalized().is_equal_approx((p - out[last]).normalized()):
			out[last] = p
			continue
		out.append(p)
	return out


# Where the wires of `owner` mustn't go: every other door's gap, with CLEARANCE round it.
# (For a wire's first pixel row / column: its second row, just below / right of it, has to
# stay clear too.) Doors whose areas touch are taken as one, so wires don't squeeze between.
static func _keep_outs(doors: Array, owner: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for door in doors:
		if door[0] == owner:
			continue
		var gap: Rect2 = door[1]
		var area := Rect2(gap.position - Vector2.ONE * (CLEARANCE + 1), gap.size + Vector2.ONE * (CLEARANCE * 2 + 1))
		area = Rect2(area.position.floor(), Vector2.ZERO).expand(area.end.ceil())
		var i := 0
		while i < out.size():
			if out[i].intersects(area, true):
				area = area.merge(out[i])
				out.remove_at(i)
				i = 0
			else:
				i += 1
		out.append(area)
	return out


# `path` going round `area` wherever it would cut through it, along the ring of pixels just
# outside it, the shorter way round. If the path starts or ends in the clearance round the
# door (a trigger right beside another door), it goes round with no clearance; if it starts
# or ends on the door itself, it's left as it is.
static func _around(path: PackedVector2Array, area: Rect2) -> PackedVector2Array:
	if path.size() < 2:
		return path
	var first := path[0]
	var last := path[path.size() - 1]
	if area.has_point(first) or area.has_point(last):
		area = area.grow(-CLEARANCE)
		if area.has_point(first) or area.has_point(last):
			return path
	var out := PackedVector2Array([first])
	var inside := false
	var entry := Vector2.ZERO   # where it went in, while it's inside
	for k in path.size() - 1:
		var p := path[k]
		var q := path[k + 1]
		var cut := _cut(p, q, area)
		if cut.is_empty():
			out.append(q)
			continue
		var step := (q - p).sign()
		if not inside:
			entry = cut[0] - step   # the last pixel before going in
			out.append(entry)
			inside = true
		if area.has_point(q):
			continue   # still inside: this corner goes
		var exit: Vector2 = cut[1] + step   # the first pixel after coming out
		out.append_array(_ring(entry, exit, area))
		out.append(exit)
		out.append(q)
		inside = false
	return out


# The part of the straight run p→q inside `area`: [first point in, last point in], or []
# if it misses.
static func _cut(p: Vector2, q: Vector2, area: Rect2) -> Array:
	var lo := p.min(q).max(area.position)
	var hi := p.max(q).min(area.end - Vector2.ONE)
	if lo.x > hi.x or lo.y > hi.y:
		return []
	if q.x < p.x or q.y < p.y:
		return [hi, lo]
	return [lo, hi]


# The corners to go through from `a` to `b` (both on the ring of pixels just outside
# `area`), going round the shorter way.
static func _ring(a: Vector2, b: Vector2, area: Rect2) -> PackedVector2Array:
	var left := area.position.x - 1.0
	var top := area.position.y - 1.0
	var right := area.end.x
	var bottom := area.end.y
	var w := right - left
	var h := bottom - top
	var total := 2.0 * (w + h)
	var corners := [Vector2(left, top), Vector2(right, top), Vector2(right, bottom), Vector2(left, bottom)]
	var corner_at := [0.0, w, w + h, 2.0 * w + h]   # how far clockwise round the ring each corner is
	var from := _ring_at(a, left, top, right, bottom)
	var clockwise := fposmod(_ring_at(b, left, top, right, bottom) - from, total)
	var go_clockwise := clockwise <= total - clockwise
	var span := clockwise if go_clockwise else total - clockwise
	var passed := []
	for i in 4:
		var d := fposmod(corner_at[i] - from, total) if go_clockwise else fposmod(from - corner_at[i], total)
		if d > 0.0 and d < span:
			passed.append([d, corners[i]])
	passed.sort_custom(func(x, y): return x[0] < y[0])
	var out := PackedVector2Array()
	for corner in passed:
		out.append(corner[1])
	return out


# How far clockwise round the ring `p` is, from its top left corner.
static func _ring_at(p: Vector2, left: float, top: float, right: float, bottom: float) -> float:
	var w := right - left
	var h := bottom - top
	if p.y == top:
		return p.x - left
	if p.x == right:
		return w + p.y - top
	if p.y == bottom:
		return w + h + right - p.x
	return 2.0 * w + h + bottom - p.y


# The run from pts[k] to pts[k + 1], and which way the wire turns at each end of it.
static func _make_run(pts: PackedVector2Array, k: int) -> Run:
	var run := Run.new()
	var p := pts[k]
	var q := pts[k + 1]
	if p.y == q.y:
		run.axis = 0
	elif p.x == q.x:
		run.axis = 1
	else:
		run.axis = -1
		return run
	var across := 1 - run.axis
	run.at = p[across]
	run.lo = minf(p[run.axis], q[run.axis])
	run.hi = maxf(p[run.axis], q[run.axis])
	var turn_p := 0 if k == 0 else int(signf(pts[k - 1][across] - p[across]))
	var turn_q := 0 if k + 2 >= pts.size() else int(signf(pts[k + 2][across] - q[across]))
	if p[run.axis] <= q[run.axis]:
		run.turn_lo = turn_p
		run.turn_hi = turn_q
	else:
		run.dir = -1
		run.turn_lo = turn_q
		run.turn_hi = turn_p
	return run


# Which side of each other runs that lie together go: > 0 to put a after b across (below /
# right of it), keyed Vector2i(a.id, b.id) with a.id < b.id.
# Two wires running together for a while, round corners and all, keep the same order all
# the way along: one stays on the same side of the other (its left or right, as the first
# one travels). That side comes from where they part: each should leave on the side it
# turns off to. When nothing says, it's the left.
static func _orders(runs: Array[Run], runs_of: Array) -> Dictionary:
	var pairs := {}   # Vector2i(a.id, b.id) -> [a, b], for runs lying on top of each other
	for i in runs.size():
		for j in range(i + 1, runs.size()):
			var a := runs[i]
			var b := runs[j]
			if a.axis == b.axis and a.overlap(b) >= 1.0 and absf(a.at - b.at) < LANE:
				pairs[Vector2i(i, j)] = [a, b]
	# Pairs that carry on into each other round a corner (both wires turning there) are
	# one stretch the two wires share.
	var stretch := {}
	for key in pairs:
		stretch[key] = key
	var find := func(key: Vector2i) -> Vector2i:
		while stretch[key] != key:
			key = stretch[key]
		return key
	for key in pairs:
		var a: Run = pairs[key][0]
		var b: Run = pairs[key][1]
		if a.wire == b.wire:
			continue
		for next_a in _beside(a, runs_of):
			for next_b in _beside(b, runs_of):
				var other := Vector2i(next_a.id, next_b.id)
				if pairs.has(other):
					stretch[find.call(other)] = find.call(key)
	# Add up which side each stretch's partings want the second wire on
	var lean := {}
	for key in pairs:
		var a: Run = pairs[key][0]
		var b: Run = pairs[key][1]
		var root: Vector2i = find.call(key)
		lean[root] = lean.get(root, 0) - _side(a, b) * _left(a)
	var out := {}
	for key in pairs:
		var a: Run = pairs[key][0]
		var b: Run = pairs[key][1]
		if a.wire == b.wire:
			out[key] = _side(a, b)   # a wire doubling back on itself
			continue
		var left: int = signi(lean[find.call(key)])
		out[key] = -(left if left != 0 else 1) * _left(a)
	return out


# The runs just before and after `run` in its wire.
static func _beside(run: Run, runs_of: Array) -> Array[Run]:
	var mine: Array = runs_of[run.wire]
	var out: Array[Run] = []
	for k in [run.k - 1, run.k + 1]:
		if k >= 0 and k < mine.size() and mine[k].id >= 0:
			out.append(mine[k])
	return out


# Which way across is to the left of a wire going along `run`.
static func _left(run: Run) -> int:
	return -run.dir if run.axis == 0 else run.dir


# Groups runs that lie along the same line into bundles and gives each run in a bundle its
# own lane. A bundle that spreads out into another run (or bundle) beside it takes that in
# too, until no two runs are left too close.
static func _lay_lanes(runs: Array[Run], orders: Dictionary) -> void:
	var n := runs.size()
	var parent: Array[int] = []
	for i in n:
		parent.append(i)
	var find := func(i: int) -> int:
		while parent[i] != i:
			parent[i] = parent[parent[i]]
			i = parent[i]
		return i
	var merged := true
	while merged:
		merged = false
		for i in n:
			for j in range(i + 1, n):
				var a := runs[i]
				var b := runs[j]
				if a.axis != b.axis or a.overlap(b) < 1.0:
					continue
				if absf((a.at + a.shift) - (b.at + b.shift)) >= LANE:
					continue
				var ra: int = find.call(i)
				var rb: int = find.call(j)
				if ra != rb:
					parent[rb] = ra
					merged = true
		if not merged:
			break
		var bundles := {}
		for i in n:
			var root: int = find.call(i)
			if not bundles.has(root):
				bundles[root] = []
			bundles[root].append(runs[i])
		for root in bundles:
			if bundles[root].size() > 1:
				_spread(bundles[root], orders)


# Puts the runs of one bundle side by side, centred on where they were (or as near as it
# can without pushing one of them closer to a door it goes round).
static func _spread(bundle: Array, orders: Dictionary) -> void:
	var score := {}
	for run in bundle:
		score[run] = 0
	for i in bundle.size():
		for j in range(i + 1, bundle.size()):
			var a: Run = bundle[i]
			var b: Run = bundle[j]
			if a.overlap(b) < 1.0:
				continue
			var side: int
			if orders.has(Vector2i(a.id, b.id)):
				side = orders[Vector2i(a.id, b.id)]
			elif orders.has(Vector2i(b.id, a.id)):
				side = -orders[Vector2i(b.id, a.id)]
			else:
				side = _side(a, b)   # only came together once spread out
			score[a] += side
			score[b] -= side
	var sum := 0.0
	for run in bundle:
		sum += run.at
	var middle := floorf(sum / bundle.size())
	var order := bundle.duplicate()
	order.sort_custom(func(a: Run, b: Run) -> bool:
		if score[a] != score[b]:
			return score[a] < score[b]
		if a.at != b.at:
			return a.at < b.at
		return a.wire < b.wire)
	for i in order.size():
		var run: Run = order[i]
		run.shift = middle + floorf((i - (order.size() - 1) / 2.0) * LANE) - run.at
	# Slide the whole bundle across, as little as it takes, so that no run in it ends up
	# inside a door's keep-out area it was clear of.
	var low := -INF
	var high := INF
	for run: Run in bundle:
		var pos := run.at + run.shift
		var across := 1 - run.axis
		for area in run.keep:
			if run.hi < area.position[run.axis] or run.lo >= area.end[run.axis]:
				continue   # not alongside it
			if run.at < area.position[across]:
				high = minf(high, area.position[across] - 1.0 - pos)
			elif run.at >= area.end[across]:
				low = maxf(low, area.end[across] - pos)
	var slide := clampf(0.0, low, high) if low <= high else 0.0
	for run: Run in bundle:
		run.shift += slide


# Which side of run b run a should be on, judging only by where they part: 1 further along
# across (below / right of b), -1 before it (above / left), 0 can't tell. Where one wire
# leaves the other's run it should be on the side it turns to, so it doesn't cross the
# other one on its way out.
static func _side(a: Run, b: Run) -> int:
	var v := 0
	if a.lo > b.lo:
		v += a.turn_lo
	if a.hi < b.hi:
		v += a.turn_hi
	if b.lo > a.lo:
		v -= b.turn_lo
	if b.hi < a.hi:
		v -= b.turn_hi
	if a.lo == b.lo:
		v += signi(a.turn_lo - b.turn_lo)
	if a.hi == b.hi:
		v += signi(a.turn_hi - b.turn_hi)
	return signi(v)


# The path with every run moved into its lane: each corner moves with both runs that meet
# there, and each end moves with its run.
static func _moved(pts: PackedVector2Array, runs: Array[Run]) -> PackedVector2Array:
	if runs.is_empty():
		return pts
	var out := PackedVector2Array([pts[0] + _offset(runs[0])])
	for k in range(1, runs.size()):
		var a := runs[k - 1]
		var b := runs[k]
		if a.axis != b.axis:
			out.append(pts[k] + _offset(a) + _offset(b))
		else:
			# Doubles back along the same line: a short step across between the two lanes
			out.append(pts[k] + _offset(a))
			if b.shift != a.shift:
				out.append(pts[k] + _offset(b))
	out.append(pts[pts.size() - 1] + _offset(runs[runs.size() - 1]))
	return out


static func _offset(run: Run) -> Vector2:
	if run.axis == 0:
		return Vector2(0, run.shift)
	if run.axis == 1:
		return Vector2(run.shift, 0)
	return Vector2.ZERO
