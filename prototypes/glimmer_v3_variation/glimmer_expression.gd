class_name GlimmerExpression
extends RefCounted
## Temporary emotional expression state for Glimmer V3.
## Strictly independent from permanent GlimmerAppearance configuration.
## Designed to support future independent blinking and smooth transitions without implementing animation yet.

enum ExpressionState {
	NEUTRAL = 0,
	HAPPY = 1,
	CURIOUS = 2,
	DETERMINED = 3,
	SAD = 4,
	FRIGHTENED = 5,
	SLEEPY = 6,
	SLEEPING = 7,
}

const EXPRESSION_NAMES := {
	ExpressionState.NEUTRAL: "Neutral",
	ExpressionState.HAPPY: "Happy",
	ExpressionState.CURIOUS: "Curious",
	ExpressionState.DETERMINED: "Determined",
	ExpressionState.SAD: "Sad",
	ExpressionState.FRIGHTENED: "Frightened",
	ExpressionState.SLEEPY: "Sleepy",
	ExpressionState.SLEEPING: "Sleeping",
}

const EXPRESSION_KEYS := {
	ExpressionState.NEUTRAL: "neutral",
	ExpressionState.HAPPY: "happy",
	ExpressionState.CURIOUS: "curious",
	ExpressionState.DETERMINED: "determined",
	ExpressionState.SAD: "sad",
	ExpressionState.FRIGHTENED: "frightened",
	ExpressionState.SLEEPY: "sleepy",
	ExpressionState.SLEEPING: "sleeping",
}

# Neutral, Happy, Determined, Sad, Sleepy, Sleeping preserved unchanged.
# Curious: gentle slight widening + large attentive glossy pupils + very small questioning mouth.
# Frightened: significantly widened eyes + contracted pupils + visible anatomical sclera + larger gasping mouth.
const EYE_PARAMS := {
	ExpressionState.NEUTRAL: {
		"eye_mode": "open",
		"upper_lid": 0.00, "lower_lid": 0.00, "lid_tilt": 0.00,
		"highlight_boost": 0.00, "startled_ring": 0.00,
		"scale_mult": Vector2(1.00, 1.00), "offset": Vector2(0.0, 0.0),
		"mouth_offset": Vector2(0.0, 0.0),
	},
	ExpressionState.HAPPY: {
		"eye_mode": "happy",
		"upper_lid": 0.00, "lower_lid": 0.00, "lid_tilt": 0.00,
		"highlight_boost": 0.00, "startled_ring": 0.00,
		"scale_mult": Vector2(1.02, 1.00), "offset": Vector2(0.0, -2.0),
		"mouth_offset": Vector2(0.0, -1.5),
	},
	ExpressionState.CURIOUS: {
		"eye_mode": "open",
		"upper_lid": 0.00, "lower_lid": 0.00, "lid_tilt": 0.00,
		"highlight_boost": 0.45, "startled_ring": 0.00,
		"scale_mult": Vector2(1.03, 1.07), "offset": Vector2(0.0, -2.0),
		"mouth_offset": Vector2(0.0, 1.0),
	},
	ExpressionState.DETERMINED: {
		"eye_mode": "open",
		"upper_lid": 0.32, "lower_lid": 0.16, "lid_tilt": 0.42,
		"highlight_boost": 0.08, "startled_ring": 0.00,
		"scale_mult": Vector2(1.02, 0.96), "offset": Vector2(0.0, 1.0),
		"mouth_offset": Vector2(0.0, -1.0),
	},
	ExpressionState.SAD: {
		"eye_mode": "open",
		"upper_lid": 0.34, "lower_lid": 0.06, "lid_tilt": -0.58,
		"highlight_boost": 0.32, "startled_ring": 0.00,
		"scale_mult": Vector2(0.99, 0.98), "offset": Vector2(0.0, 2.0),
		"mouth_offset": Vector2(0.0, 2.5),
	},
	ExpressionState.FRIGHTENED: {
		"eye_mode": "open",
		"upper_lid": 0.00, "lower_lid": 0.00, "lid_tilt": 0.00,
		"highlight_boost": 0.20, "startled_ring": 0.92,
		"scale_mult": Vector2(1.11, 1.18), "offset": Vector2(0.0, -3.5),
		"mouth_offset": Vector2(0.0, 4.0),
	},
	ExpressionState.SLEEPY: {
		"eye_mode": "open",
		"upper_lid": 0.58, "lower_lid": 0.12, "lid_tilt": -0.18,
		"highlight_boost": 0.00, "startled_ring": 0.00,
		"scale_mult": Vector2(1.00, 0.98), "offset": Vector2(0.0, 2.0),
		"mouth_offset": Vector2(0.0, 2.0),
	},
	ExpressionState.SLEEPING: {
		"eye_mode": "sleeping",
		"upper_lid": 0.00, "lower_lid": 0.00, "lid_tilt": 0.00,
		"highlight_boost": 0.00, "startled_ring": 0.00,
		"scale_mult": Vector2(1.00, 1.00), "offset": Vector2(0.0, 2.0),
		"mouth_offset": Vector2(0.0, 1.5),
	},
}


static func get_expression_name(state: ExpressionState) -> String:
	return EXPRESSION_NAMES.get(state, "Neutral")


static func get_expression_key(state: ExpressionState) -> String:
	return EXPRESSION_KEYS.get(state, "neutral")


static func get_eye_params(state: ExpressionState) -> Dictionary:
	return EYE_PARAMS.get(state, EYE_PARAMS[ExpressionState.NEUTRAL])
