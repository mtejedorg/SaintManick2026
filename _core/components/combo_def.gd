class_name ComboDef
extends Resource

@export var combo_name: String = "Basic Combo"
@export var input_chain: Array[String] = []
@export var stun_time: float = 0.5

## Base damage the final hit of the route deals.
## (Route-specific values replace the generic light/heavy damage once the full
## input_chain matches — see player_state_attack.gd.)
@export var damage: float = 20.0
## Duration (seconds) the final hit's active/recovery window lasts.
@export var duration: float = 0.5
@export var knockback: float = 8.0
## Uniform scale applied to the katana hitbox for this route's final hit (crowd-control
## routes like the Sweeper widen it).
@export var hitbox_scale: Vector3 = Vector3.ONE
@export var is_launcher: bool = false
@export var is_guard_breaking: bool = false
## T2: only the routes that should genuinely shatter a boss/enemy shield (currently just
## Battery Ram) set this true. Every other route pressures shields via DamageInfo's
## shield_damage_multiplier instead of zeroing them outright.
@export var is_shield_breaker: bool = false
## Ability meter cost to perform this route's finishing hit. 0 = free (all current routes
## are free basic inputs per GDD §3.3 — reserved for future paid routes).
@export var meter_cost: float = 0.0

@export_group("Route identity (AA-M1, D43)")
## Sweeper: ability meter gained for every enemy this finisher hits beyond the first (0 = off).
@export var meter_per_extra_target: float = 0.0
## Launcher: how long (s) a launched target stays airborne_vulnerable, and what the next hit on
## it multiplies by (0 / 1.0 = off). The flag lives on EnemyCombatComponent, cleared on landing.
@export var launch_vulnerable_seconds: float = 0.0
@export var launch_vulnerable_multiplier: float = 1.0
## Tri-Cut: the only route whose hits (every hit of its chain, a whiff included) can be cancelled
## into a dash/roll for free anywhere in their recovery.
@export var free_cancel_any_hit: bool = false
## Battery Ram commits: no free dodge cancel after its finisher, and the last
## commit_recovery_seconds of the finisher are a vulnerable window (Nick takes
## commit_vulnerability_multiplier x damage, low rim cue). 0 / 1.0 = off.
@export var commits: bool = false
@export var commit_recovery_seconds: float = 0.0
@export var commit_vulnerability_multiplier: float = 1.0
