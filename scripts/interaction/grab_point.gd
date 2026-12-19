@tool
class_name GrabPoint
extends Marker3D
## Optional grab point on a Grabbable. When a hand grabs within snap distance the
## object is aligned so this node matches the palm frame:
## -Z along the fingers, +Y out of the back of the hand (the palm faces -Y).

## Primary points (e.g. a pistol grip) are preferred over secondary ones (a handguard).
@export var primary := true
