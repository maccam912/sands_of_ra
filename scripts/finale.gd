extends RefCounted
## Resolve once on the completed board. Playback can skip every animation
## without changing the award, the player's turn count or the winning replay.

const Board := preload("res://scripts/board.gd")
const BLASTS := [Board.BURST, Board.COLUMN, Board.SEEKER, Board.ROW]


static func resolve(board: Board) -> Array:
	var waves := []
	if not board.won():
		return waves
	var left := board.left()
	var hits := {}
	var fired := []
	var sites: Array[int] = []
	for i in board.cells.size():
		if board.cells[i] < 0:
			continue
		sites.append(i)
		if board.cells[i] >= 10:
			# Even overlapping powers each fire once, including on the last turn.
			board._fire(hits, fired, i, board.cells[i] / 10)
	if not fired.is_empty():
		waves.append(_wave(board, hits, fired, [], left))
	if left == 0:
		return waves

	# Deal launch sites without replacement using the board's saved stream.
	# Extra moves extend the volleys, never the length of the celebration.
	for i in sites.size() - 1:
		var j := board._rng.randi_range(i, sites.size() - 1)
		var tmp := sites[i]
		sites[i] = sites[j]
		sites[j] = tmp
	var volleys := []
	for i in 3:
		var sources: Array[int] = []
		volleys.append(sources)
	for i in left:
		# Keep the first few shots together, then spread larger awards evenly.
		var volley := i / 4 if i < 12 else i % 3
		var at := i % sites.size()
		var sources: Array[int] = volleys[volley]
		if i >= sites.size() and sources.size() < sites.size():
			while sites[at] in sources:
				at = (at + 1) % sites.size()
		sources.append(sites[at])
	for sources: Array[int] in volleys:
		if sources.is_empty():
			continue
		var affected := {}
		var events := []
		for i in sources.size():
			board._fire(affected, events, sources[i], BLASTS[i % BLASTS.size()])
		left -= sources.size()
		waves.append(_wave(board, affected, events, sources, left))
	return waves


static func _wave(board: Board, hits: Dictionary, fired: Array, sources: Array[int], left: int) -> Dictionary:
	var before := board.cells.duplicate()
	for i in hits:
		board.cells[i] = Board.EMPTY
	var falls := board._refill()
	var shuffled := _settle(board, falls, before)
	# Normal base points, with no cascade multiplier for automatic play.
	board.score += hits.size() * 20 + fired.size() * 30
	return {
		"bonus": true, "spent": sources.size(), "left": left, "sources": sources,
		"before": before, "hits": hits.keys(), "created": {}, "forge": {}, "fired": fired,
		"falls": falls, "after": board.cells.duplicate(), "sand": board.sand.duplicate(),
		"goals": board.goals.duplicate(true), "score": board.score, "shuffled": shuffled, "combo": "",
	}


static func _settle(board: Board, falls: Array, before: Array[int]) -> bool:
	# End the show without a free cascade. Repair a landing match by changing
	# an incoming gem first. Only touch a survivor if gravity itself made a run.
	var stuck := false
	for incoming in [true, false]:
		for fall in falls:
			if (fall[0] < 0) != incoming:
				continue
			var dest: int = fall[1]
			if not board._matches_at(dest):
				continue
			var old := board.cells[dest]
			for step in range(1, board.colors):
				board.cells[dest] = (old + step) % board.colors
				if not board._matches_at(dest):
					break
			if board._matches_at(dest):
				board.cells[dest] = old
				stuck = true
	if stuck and not board._groups().is_empty():
		# A crossing can forbid every other color. The original colors at
		# just the landing sites are a known match-free arrangement.
		for fall in falls:
			board.cells[fall[1]] = before[fall[1]] % 10
	if board._has_move():
		return false
	# Rare deadlock. Try one incoming jewel before asking for a fresh deal.
	for fall in falls:
		if fall[0] >= 0:
			continue
		var dest: int = fall[1]
		var old := board.cells[dest]
		for step in range(1, board.colors):
			board.cells[dest] = (old + step) % board.colors
			if not board._matches_at(dest) and board._has_move():
				return false
		board.cells[dest] = old
	board._deal()
	while board.cells.max() >= 10:
		board._deal()
	return true
