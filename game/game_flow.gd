class_name GameFlow
extends RefCounted
## Shared game-flow states (sent as ints over the EventBus).

enum State { MENU, PLAYING, PAUSED, GAME_OVER }
