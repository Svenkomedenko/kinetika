class_name Layers
extends RefCounted
## Physics layer bits. Names are defined under [layer_names] in project.godot.
##
## In Godot two bodies collide when either body's mask contains the other's layer,
## so a pair is kept apart only when neither mask contains the other.

const ENVIRONMENT := 1 << 0
const PLAYER_BODY := 1 << 1
const PLAYER_HAND := 1 << 2
const HELD := 1 << 3
const PROPS := 1 << 4
const ENEMY := 1 << 5
const ENEMY_RAGDOLL := 1 << 6
const PROJECTILE := 1 << 7
const TRIGGER := 1 << 8

## Hands touch the world, props, enemies and objects held by the other hand,
## but not the player's own body or the other hand.
const HAND_MASK := ENVIRONMENT | HELD | PROPS | ENEMY | ENEMY_RAGDOLL
## Loose props collide with everything except triggers.
const PROP_MASK := ENVIRONMENT | PLAYER_BODY | PLAYER_HAND | HELD | PROPS | ENEMY | ENEMY_RAGDOLL | PROJECTILE
## A held object does not push the player's body (prevents self-launching).
const HELD_MASK := ENVIRONMENT | PLAYER_HAND | HELD | PROPS | ENEMY | ENEMY_RAGDOLL | PROJECTILE
## Layers the grab query searches.
const GRAB_QUERY := HELD | PROPS | ENEMY_RAGDOLL
