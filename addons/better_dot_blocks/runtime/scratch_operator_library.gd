@tool
class_name BetterDotBlocksOperatorLibrary
extends RefCounted
## Static math and string operations supporting Scratch and PenguinMod Operators preset blocks.

const MINIMUM_TRIGONOMETRIC_RATIO: float = -1.0
const MAXIMUM_TRIGONOMETRIC_RATIO: float = 1.0
const DECIMAL_LOGARITHM_BASE: float = 10.0
const BINARY_LOGARITHM_BASE: float = 2.0
const FIRST_ONE_BASED_INDEX: int = 1


static func sin_deg(angle_degrees: float) -> float:
	return sin(deg_to_rad(angle_degrees))


static func cos_deg(angle_degrees: float) -> float:
	return cos(deg_to_rad(angle_degrees))


static func tan_deg(angle_degrees: float) -> float:
	return tan(deg_to_rad(angle_degrees))


static func asin_deg(sine_ratio: float) -> float:
	var clamped_ratio: float = clampf(
		sine_ratio,
		MINIMUM_TRIGONOMETRIC_RATIO,
		MAXIMUM_TRIGONOMETRIC_RATIO
	)
	return rad_to_deg(asin(clamped_ratio))


static func acos_deg(cosine_ratio: float) -> float:
	var clamped_ratio: float = clampf(
		cosine_ratio,
		MINIMUM_TRIGONOMETRIC_RATIO,
		MAXIMUM_TRIGONOMETRIC_RATIO
	)
	return rad_to_deg(acos(clamped_ratio))


static func atan_deg(tangent_ratio: float) -> float:
	return rad_to_deg(atan(tangent_ratio))


static func log10(positive_number: float) -> float:
	return log(positive_number) / log(DECIMAL_LOGARITHM_BASE)


static func log2(positive_number: float) -> float:
	return log(positive_number) / log(BINARY_LOGARITHM_BASE)


static func gcd(first_integer: int, second_integer: int) -> int:
	var remaining_first: int = absi(first_integer)
	var remaining_second: int = absi(second_integer)
	while remaining_second != 0:
		var remainder: int = remaining_first % remaining_second
		remaining_first = remaining_second
		remaining_second = remainder
	return remaining_first


static func lcm(first_integer: int, second_integer: int) -> int:
	if first_integer == 0 or second_integer == 0:
		return 0
	var common_divisor: int = gcd(first_integer, second_integer)
	return absi(first_integer / common_divisor) * absi(second_integer)


static func letters_from_to(
	source_text: String,
	start_one_based: int,
	end_one_based: int
) -> String:
	if source_text.is_empty():
		return ""
	var clamped_start_one_based: int = maxi(FIRST_ONE_BASED_INDEX, start_one_based)
	var clamped_end_one_based: int = mini(source_text.length(), end_one_based)
	if clamped_end_one_based < clamped_start_one_based:
		return ""
	var zero_based_start_index: int = clamped_start_one_based - FIRST_ONE_BASED_INDEX
	var character_slice_count: int = clamped_end_one_based - clamped_start_one_based + 1
	return source_text.substr(zero_based_start_index, character_slice_count)


## Closest stand-in for PenguinMod's "javascript ()" block: evaluates a GDScript expression,
## letting it call methods on base_instance. Returns null when the expression fails to parse or run.
static func evaluate_expression(expression_source: String, base_instance: Object = null) -> Variant:
	var expression: Expression = Expression.new()
	var parse_error: Error = expression.parse(expression_source)
	if parse_error != OK:
		push_warning("BetterDotBlocks: " + expression.get_error_text())
		return null
	var result: Variant = expression.execute([], base_instance, false)
	if expression.has_execute_failed():
		push_warning("BetterDotBlocks: " + expression.get_error_text())
		return null
	return result
