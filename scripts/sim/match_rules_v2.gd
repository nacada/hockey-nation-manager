class_name MatchRulesV2
extends RefCounted

# Data-only rule definitions for the simplified v2 match engine.
# Keep state behavior here so tuning does not require rewriting simulator code.
# Important: the target design is badge-driven team influence, not attribute-weight rolls.

const STATES := [
	"faceoff",
	"loose_puck",
	"breakout",
	"turnover",
	"rush",
	"cycle",
	"chance",
	"shot",
	"high_danger_shot"
]

const RUSH_CLASSES := [
	"1-0",
	"2-0",
	"3-0",
	"1-1",
	"2-1",
	"3-1",
	"1-2",
	"2-2",
	"3-2",
	"3-3"
]

# Shared team rule profiles for the intended v2 model.
# These do not resolve through raw stats like speed/hand_eye/awareness.
# Instead, the engine should build aggregated badge totals and apply those
# totals as increases to state-specific outcomes.
const SHARED_TEAM_RULES := {
	"faceoff_control": {
		"resolution_model": "badge_total_increase",
		"badge_total_sources": ["draw_control", "puck_support", "board_battle", "net_drive"],
		"total_increases": {
			"clean_win": 0.30,
			"offensive_zone_settle": 0.24,
			"defensive_zone_clear": 0.24
		}
	},
	"loose_puck_recovery": {
		"resolution_model": "badge_total_increase",
		"badge_total_sources": ["loose_puck", "board_battle", "anticipation", "compete"],
		"total_increases": {
			"win_loose_puck": 1.0,
			"retain_pressure_after_recovery": 0.35
		}
	},
	"breakout_execution": {
		"resolution_model": "badge_total_increase",
		"badge_total_sources": ["transition_passing", "puck_support", "deking", "breakout_support"],
		"total_increases": {
			"rush": 0.30,
			"cycle": 0.10,
			"loose_puck": -0.12,
			"turnover": -0.18
		}
	},
	"turnover_counter": {
		"resolution_model": "badge_total_increase",
		"badge_total_sources": ["anticipation", "disruption", "transition_passing", "burner", "two_way_brain"],
		"total_increases": {
			"rush": 0.22,
			"chance": 0.08,
			"cycle": 0.12,
			"breakout": 0.10
		}
	},
	"rush_class_selection": {
		"resolution_model": "badge_total_increase",
		"badge_total_sources": ["transition_passing", "deking", "puck_support", "backpressure", "gap_control"],
		"total_increases": {
			"create_1v0": 0.30,
			"create_2v1": 0.26,
			"create_3v2": 0.22,
			"create_clean_odd_man": 0.24,
			"force_even_man_rush": -0.18,
			"force_backpressure": -0.22
		}
	},
	"cycle_pressure": {
		"resolution_model": "badge_total_increase",
		"badge_total_sources": ["board_battle", "puck_support", "deking", "net_drive", "quick_release"],
		"total_increases": {
			"goal": 0.10,
			"chance": 0.26,
			"cycle": 0.18,
			"loose_puck": -0.12,
			"breakout": -0.16,
			"turnover": -0.14
		}
	},
	"chance_finish": {
		"resolution_model": "badge_total_increase",
		"badge_total_sources": ["quick_release", "net_drive", "creator", "composure", "shot_disruption"],
		"total_increases": {
			"high_danger_shot": 0.14,
			"shot": 0.24,
			"cycle": 0.10,
			"breakout": -0.18
		}
	},
	"shot_finish": {
		"resolution_model": "badge_total_increase",
		"badge_total_sources": ["quick_release", "net_drive", "creator", "shot_disruption", "big_save", "puck_reader"],
		"total_increases": {
			"goal": 0.18,
			"save": 0.18,
			"rebound": 0.12
		}
	}
}

# Temporary compatibility layer for the current simulator.
# The live test simulator still reads stat-weight profiles directly.
# Remove this once state resolution is moved over to badge-total logic.
const TEAM_ROLL_PROFILES := {
	"faceoff_control": {
		"hand_eye": 0.34,
		"awareness": 0.26,
		"strength": 0.20,
		"compete": 0.20,
		"creativity": 0.10
	},
	"loose_puck_recovery": {
		"speed": 0.30,
		"hand_eye": 0.20,
		"awareness": 0.20,
		"compete": 0.30
	},
	"breakout_execution": {
		"speed": 0.18,
		"hand_eye": 0.10,
		"awareness": 0.26,
		"creativity": 0.16,
		"compete": 0.08,
		"strength": 0.06
	},
	"turnover_counter": {
		"speed": 0.24,
		"hand_eye": 0.12,
		"awareness": 0.24,
		"creativity": 0.18,
		"compete": 0.12,
		"strength": 0.10
	}
}

# These definitions explain how a state is resolved in generic terms.
const STATE_RULES := {
	"faceoff": {
		"repeat_allowed": true,
		"created_by": ["opening_faceoff", "goal", "stoppage"],
		"shared_team_rule": "faceoff_control",
		"featured_player": {
			"selection": "centers_only"
		},
		"next_state_inputs": ["zone", "winner_side_context"]
	},
	"loose_puck": {
		"repeat_allowed": true,
		"created_by": ["failed_breakout", "failed_rush", "failed_cycle", "board_battle", "save_rebound"],
		"shared_team_rule": "loose_puck_recovery",
		"featured_player": {
			"selection": "weighted_after_team_win",
			"winner_roles": ["forward", "defender"],
			"selected_player_bias_applies_to_next_state": true
		},
		"next_state_inputs": ["zone", "winner_side_context", "winner_role"]
	},
	"breakout": {
		"repeat_allowed": true,
		"created_by": ["defensive_recovery", "neutral_recovery", "clean_defensive_possession"],
		"shared_team_rule": "breakout_execution",
		"featured_player": {
			"selection": "weighted_from_recovering_side",
			"defending_recovery_prefers": ["LD", "RD", "C"],
			"attacking_recovery_prefers": ["LW", "C", "RW"]
		},
		"new_puck_carrier": {
			"selection": "badge_total_choice",
			"badge_total_sources": ["transition_passing", "deking", "puck_support"],
			"total_increases": {
				"transition_passing": 0.55,
				"deking": 0.25,
				"puck_support": 0.20
			}
		},
		"outcomes": ["rush", "cycle", "loose_puck", "turnover"]
	},
	"turnover": {
		"repeat_allowed": false,
		"created_by": ["breakout", "rush", "cycle"],
		"shared_team_rule": "turnover_counter",
		"featured_player": {
			"selection": "turnover_recovering_side",
			"prefers": ["C", "LW", "RW", "LD", "RD"]
		},
		"next_state_inputs": ["turnover_source_state"],
		"outcomes": ["breakout", "rush", "cycle", "chance"]
	},
	"rush": {
		"repeat_allowed": true,
		"created_by": ["breakout", "neutral_recovery", "turnover_counter", "loose_puck_counter"],
		"shared_team_rule": "breakout_execution",
		"rush_class_marker": true,
		"rush_classes": RUSH_CLASSES,
		"rush_class_selection_rule": "rush_class_selection",
		"rush_class_selection": {
			"selection": "weighted_rush_class_choice",
			"base_table": "RUSH_CLASS_SELECTION_WEIGHTS",
			"badge_totals_modify_selection": true
		},
		"class_resolution": "same_state_with_class_specific_outcomes",
		"featured_player": {
			"selection": "current_carrier_or_advancing_forward",
			"supports_extra_attackers": true
		},
		"outcomes": ["goal", "chance", "cycle", "loose_puck", "turnover"]
	},
	"cycle": {
		"repeat_allowed": true,
		"created_by": ["rush", "breakout", "loose_puck", "set_offense"],
		"shared_team_rule": "cycle_pressure",
		"featured_player": {
			"selection": "current_carrier_or_rotated_support",
			"rotate_carrier_allowed": true,
			"prefers": ["C", "LW", "RW", "LD", "RD"]
		},
		"new_puck_carrier": {
			"selection": "badge_total_choice",
			"badge_total_sources": ["puck_support", "deking", "transition_passing", "quick_release"],
			"total_increases": {
				"puck_support": 0.35,
				"deking": 0.20,
				"transition_passing": 0.25,
				"quick_release": 0.20
			}
		},
		"outcomes": ["goal", "chance", "cycle", "loose_puck", "breakout", "turnover"]
	},
	"chance": {
		"repeat_allowed": true,
		"created_by": ["rush", "cycle", "broken_play_recovery"],
		"shared_team_rule": "chance_finish",
		"featured_player": {
			"selection": "current_carrier_or_best_finisher",
			"prefers": ["C", "LW", "RW"]
		},
		"outcomes": ["high_danger_shot", "shot", "cycle", "breakout"]
	},
	"shot": {
		"repeat_allowed": false,
		"created_by": ["chance", "cycle", "set_play"],
		"shared_team_rule": "shot_finish",
		"featured_player": {
			"selection": "current_carrier_or_best_finisher",
			"prefers": ["C", "LW", "RW"]
		},
		"outcomes": ["goal", "save", "rebound"]
	},
	"high_danger_shot": {
		"repeat_allowed": false,
		"created_by": ["chance", "rush", "cycle", "net_front_scramble"],
		"shared_team_rule": "shot_finish",
		"featured_player": {
			"selection": "current_carrier_or_best_finisher",
			"prefers": ["C", "LW", "RW"]
		},
		"outcomes": ["goal", "save", "rebound"]
	}
}

# Transition tables for loose puck.
# winner_side_context is relative to the team that had possession before the puck became loose.
const LOOSE_PUCK_TRANSITIONS := {
	"offensive_zone": {
		"attacking_forward": {
			"chance": 0.40,
			"cycle": 0.40,
			"loose_puck": 0.20
		},
		"attacking_defender": {
			"cycle": 0.55,
			"chance": 0.20,
			"loose_puck": 0.25
		},
		"defending_forward": {
			"rush": 0.50,
			"breakout": 0.30,
			"loose_puck": 0.20
		},
		"defending_defender": {
			"breakout": 0.50,
			"rush": 0.25,
			"loose_puck": 0.25
		}
	},
	"neutral_zone": {
		"attacking_forward": {
			"rush": 0.55,
			"breakout": 0.20,
			"loose_puck": 0.25
		},
		"attacking_defender": {
			"rush": 0.45,
			"breakout": 0.30,
			"loose_puck": 0.25
		},
		"defending_forward": {
			"rush": 0.60,
			"breakout": 0.20,
			"loose_puck": 0.20
		},
		"defending_defender": {
			"rush": 0.45,
			"breakout": 0.35,
			"loose_puck": 0.20
		}
	},
	"defensive_zone": {
		"attacking_forward": {
			"chance": 0.25,
			"cycle": 0.50,
			"loose_puck": 0.25
		},
		"attacking_defender": {
			"cycle": 0.55,
			"chance": 0.15,
			"loose_puck": 0.30
		},
		"defending_forward": {
			"rush": 0.50,
			"breakout": 0.30,
			"loose_puck": 0.20
		},
		"defending_defender": {
			"breakout": 0.55,
			"rush": 0.25,
			"loose_puck": 0.20
		}
	}
}

const FACEOFF_ZONE_TRANSITIONS := {
	"neutral": {
		"attacking_win": {
			"next_state": "breakout",
			"next_zone": "neutral",
			"reason": "Neutral-zone faceoff win starts a breakout"
		},
		"defending_win": {
			"next_state": "breakout",
			"next_zone": "neutral",
			"reason": "Neutral-zone faceoff win starts a breakout"
		}
	},
	"offensive": {
		"attacking_win": {
			"next_state": "cycle",
			"next_zone": "attacking_high",
			"reason": "Offensive-zone faceoff win settles into cycle pressure"
		},
		"defending_win": {
			"next_state": "breakout",
			"next_zone": "neutral",
			"reason": "Defensive draw win pushes play out into breakout"
		}
	},
	"defensive": {
		"attacking_win": {
			"next_state": "cycle",
			"next_zone": "attacking_high",
			"reason": "Attacking-side draw win holds the zone and creates cycle pressure"
		},
		"defending_win": {
			"next_state": "breakout",
			"next_zone": "neutral",
			"reason": "Defensive-zone draw win starts a breakout"
		}
	}
}

# Breakout state outcome weights.
# We can later let on-ice tags multiply these base values.
const BREAKOUT_OUTCOME_WEIGHTS := {
	"defender_led": {
		"rush": 0.34,
		"cycle": 0.18,
		"loose_puck": 0.22,
		"turnover": 0.26
	},
	"forward_led": {
		"rush": 0.46,
		"cycle": 0.18,
		"loose_puck": 0.18,
		"turnover": 0.18
	}
}

const CYCLE_OUTCOME_WEIGHTS := {
	"forward_led": {
		"shot": 0.32,
		"chance": 0.28,
		"cycle": 0.20,
		"loose_puck": 0.08,
		"breakout": 0.07,
		"turnover": 0.05
	},
	"defender_led": {
		"shot": 0.30,
		"chance": 0.18,
		"cycle": 0.28,
		"loose_puck": 0.10,
		"breakout": 0.08,
		"turnover": 0.06
	}
}

const CHANCE_OUTCOME_WEIGHTS := {
	"forward_led": {
		"high_danger_shot": 0.22,
		"shot": 0.56,
		"cycle": 0.12,
		"breakout": 0.10
	},
	"defender_led": {
		"high_danger_shot": 0.14,
		"shot": 0.56,
		"cycle": 0.14,
		"breakout": 0.16
	}
}

const SHOT_OUTCOME_WEIGHTS := {
	"goal": 0.18,
	"save": 0.56,
	"rebound": 0.26
}

const HIGH_DANGER_SHOT_OUTCOME_WEIGHTS := {
	"goal": 0.30,
	"save": 0.38,
	"rebound": 0.32
}

const TURNOVER_OUTCOME_WEIGHTS := {
	"breakout": {
		"breakout": 0.38,
		"rush": 0.42,
		"cycle": 0.14,
		"chance": 0.06
	},
	"rush": {
		"breakout": 0.56,
		"rush": 0.18,
		"cycle": 0.20,
		"chance": 0.06
	},
	"cycle": {
		"breakout": 0.34,
		"rush": 0.32,
		"cycle": 0.22,
		"chance": 0.12
	},
	"chance": {
		"breakout": 0.50,
		"rush": 0.16,
		"cycle": 0.22,
		"chance": 0.12
	},
	"default": {
		"breakout": 0.45,
		"rush": 0.30,
		"cycle": 0.17,
		"chance": 0.08
	}
}

# Rush classes all share the same state definition.
# The class marker changes only the outcome odds.
const RUSH_CLASS_OUTCOME_WEIGHTS := {
	"1-0": {
		"shot": 0.24,
		"high_danger_shot": 0.20,
		"chance": 0.46,
		"cycle": 0.06,
		"loose_puck": 0.04,
		"turnover": 0.11
	},
	"2-0": {
		"shot": 0.24,
		"high_danger_shot": 0.24,
		"chance": 0.42,
		"cycle": 0.05,
		"loose_puck": 0.04,
		"turnover": 0.12
	},
	"3-0": {
		"shot": 0.24,
		"high_danger_shot": 0.28,
		"chance": 0.38,
		"cycle": 0.04,
		"loose_puck": 0.03,
		"turnover": 0.13
	},
	"1-1": {
		"shot": 0.24,
		"high_danger_shot": 0.06,
		"chance": 0.42,
		"cycle": 0.16,
		"loose_puck": 0.08,
		"turnover": 0.12
	},
	"2-1": {
		"shot": 0.24,
		"high_danger_shot": 0.10,
		"chance": 0.40,
		"cycle": 0.12,
		"loose_puck": 0.07,
		"turnover": 0.14
	},
	"3-1": {
		"shot": 0.24,
		"high_danger_shot": 0.14,
		"chance": 0.40,
		"cycle": 0.10,
		"loose_puck": 0.06,
		"turnover": 0.14
	},
	"1-2": {
		"shot": 0.24,
		"high_danger_shot": 0.03,
		"chance": 0.28,
		"cycle": 0.18,
		"loose_puck": 0.12,
		"turnover": 0.16
	},
	"2-2": {
		"shot": 0.24,
		"high_danger_shot": 0.04,
		"chance": 0.30,
		"cycle": 0.18,
		"loose_puck": 0.11,
		"turnover": 0.15
	},
	"3-2": {
		"shot": 0.24,
		"high_danger_shot": 0.08,
		"chance": 0.34,
		"cycle": 0.16,
		"loose_puck": 0.09,
		"turnover": 0.14
	},
	"3-3": {
		"shot": 0.24,
		"high_danger_shot": 0.05,
		"chance": 0.32,
		"cycle": 0.18,
		"loose_puck": 0.10,
		"turnover": 0.15
	}
}

# This roll happens after `rush` is chosen but before the rush outcome is resolved.
# Badge totals from players on the ice should push the rush toward cleaner odd-man
# advantages or toward more defended/even-man entries.
const RUSH_CLASS_SELECTION_WEIGHTS := {
	"1-0": 0.03,
	"2-0": 0.05,
	"3-0": 0.02,
	"1-1": 0.12,
	"2-1": 0.20,
	"3-1": 0.08,
	"1-2": 0.07,
	"2-2": 0.16,
	"3-2": 0.17,
	"3-3": 0.10
}

# Placeholder hook for future badge/tag tuning.
# Example: a skater with fast_skating_4 can boost rush weights more than breakout.
const TAG_OUTCOME_MODIFIERS := {
	"fast_skating": {
		"rush": 0.08
	},
	"transition_passing": {
		"breakout": 0.08
	},
	"deking": {
		"rush": 0.05,
		"cycle": 0.03
	},
	"board_battle": {
		"cycle": 0.07,
		"loose_puck": -0.03
	}
}

func get_state_rule(state_id: String) -> Dictionary:
	return STATE_RULES.get(state_id, {})

func get_shared_team_rule(rule_id: String) -> Dictionary:
	return SHARED_TEAM_RULES.get(rule_id, {})

func get_team_roll_profile(profile_id: String) -> Dictionary:
	return TEAM_ROLL_PROFILES.get(profile_id, {})

func get_loose_puck_transition(zone: String, winner_context_key: String) -> Dictionary:
	var zone_rules: Dictionary = LOOSE_PUCK_TRANSITIONS.get(zone, {})
	return zone_rules.get(winner_context_key, {})

func get_faceoff_transition(zone_key: String, winner_context_key: String) -> Dictionary:
	var zone_rules: Dictionary = FACEOFF_ZONE_TRANSITIONS.get(zone_key, {})
	return zone_rules.get(winner_context_key, {})

func get_breakout_outcome_weights(featured_role_key: String) -> Dictionary:
	return BREAKOUT_OUTCOME_WEIGHTS.get(featured_role_key, {})

func get_cycle_outcome_weights(featured_role_key: String) -> Dictionary:
	return CYCLE_OUTCOME_WEIGHTS.get(featured_role_key, {})

func get_chance_outcome_weights(featured_role_key: String) -> Dictionary:
	return CHANCE_OUTCOME_WEIGHTS.get(featured_role_key, {})

func get_shot_outcome_weights(state_id: String) -> Dictionary:
	return HIGH_DANGER_SHOT_OUTCOME_WEIGHTS.duplicate(true) if state_id == "high_danger_shot" else SHOT_OUTCOME_WEIGHTS.duplicate(true)

func get_turnover_outcome_weights(source_state: String) -> Dictionary:
	return TURNOVER_OUTCOME_WEIGHTS.get(source_state, TURNOVER_OUTCOME_WEIGHTS["default"])

func get_rush_class_outcome_weights(rush_class: String) -> Dictionary:
	return RUSH_CLASS_OUTCOME_WEIGHTS.get(rush_class, {})

func get_rush_class_selection_weights() -> Dictionary:
	return RUSH_CLASS_SELECTION_WEIGHTS.duplicate(true)

func get_tag_outcome_modifier(tag_id: String) -> Dictionary:
	return TAG_OUTCOME_MODIFIERS.get(tag_id, {})
