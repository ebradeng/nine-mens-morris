extends Node2D

@onready var points: Node = %Points

# colors/sizes
@export var line_color := Color8(120,125,135)
@export var dot_fill  := Color8(25,27,31)
@export var dot_ring  := Color8(120,125,135)
@export var line_width := 2.0
@export var dot_radius := 7.0
@export var ring_width := 2.0

const MILLS := [
	[0,1,2],[3,4,5],[6,7,8],[15,16,17],[18,19,20],[21,22,23],
	[0,9,21],[3,10,18],[6,11,15],[8,12,17],[5,13,20],[2,14,23],
	[1,4,7],[16,19,22],[9,10,11],[12,13,14]
]

var _edges: Array = []

func _ready() -> void:
	set_notify_transform(true)        # so we receive TRANSFORM_CHANGED
	_build_unique_edges_from_mills()
	queue_redraw()

func _notification(what):
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		queue_redraw()

func _build_unique_edges_from_mills() -> void:
	var edge_set := {}                
	for t in MILLS:
		for i in range(t.size() - 1):
			var a: int = t[i]
			var b: int = t[i+1]
			var key := "%d_%d" % [min(a,b), max(a,b)]
			edge_set[key] = [a,b]
	_edges = edge_set.values()

#func _draw() -> void:
	#if points == null: return
#
	#for pair in _edges:
		#var a: int = pair[0]
		#var b: int = pair[1]
		#var pa := _to_local_point(a)
		#var pb := _to_local_point(b)
		#draw_line(pa, pb, line_color, line_width, true)
#
	#for i in range(24):
		#var p := _to_local_point(i)
		#draw_circle(p, dot_radius, dot_fill)
		#draw_arc(p, dot_radius, 0.0, TAU, 32, dot_ring, ring_width)

func _to_local_point(idx:int) -> Vector2:
	var n := points.get_node_or_null(str(idx))
	return to_local(n.global_position) if n else Vector2.ZERO
