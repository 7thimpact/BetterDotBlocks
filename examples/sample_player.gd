extends CharacterBody2D
# Sample CharacterBody2D controller for testing BetterDotBlocks round-trip editing.

const GRAVITY_PIXELS_PER_SECOND_SQUARED: float = 980.0
const PATROL_STEP_COUNT: int = 3
const IDLE_SPEED_PIXELS_PER_SECOND: float = 0.0

@export var move_speed_pixels_per_second: float = 220.0
@export var jump_velocity_pixels_per_second: float = -380.0

var patrol_distance_pixels: float = 0.0
var is_auto_jump_queued: bool = false


func _ready() -> void:
	for step_index: int in range(PATROL_STEP_COUNT):
		patrol_distance_pixels = float(step_index) * move_speed_pixels_per_second
	is_auto_jump_queued = true
	print("Sample player ready")


func _physics_process(delta_seconds: float) -> void:
	var vertical_speed_pixels_per_second: float = GRAVITY_PIXELS_PER_SECOND_SQUARED * delta_seconds
	if not is_on_floor():
		velocity = Vector2(IDLE_SPEED_PIXELS_PER_SECOND, vertical_speed_pixels_per_second)
		move_and_slide()
		return
	if is_auto_jump_queued:
		vertical_speed_pixels_per_second = jump_velocity_pixels_per_second
		is_auto_jump_queued = false
	velocity = Vector2(move_speed_pixels_per_second, vertical_speed_pixels_per_second)
	move_and_slide()
