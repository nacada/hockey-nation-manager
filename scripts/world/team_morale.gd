class_name TeamMorale
extends RefCounted
## Player morale and team chemistry.
##
## Morale (0-1, settled at 0.6) moves a little every month:
##   ice time: top line and starting goalie up, fourth line a bit down, press box down;
##   the team's place in the standings (top third up, bottom third down);
##   no team at 18+ wears on a player; it drifts back toward settled over time
##   (Content players settle higher); Hot-Headed players swing harder.
## Morale decides whether a player re-signs (PlayerMarket) and feeds chemistry.
##
## Chemistry (rating points added to a team's strength in league games, about -3 to +4):
##   seasons together (up to 4), leaders in the room (Bossy, Team Player), and mood.

const SETTLED := 0.6


static func monthly(pool: Array, ice: Dictionary, standing: Dictionary) -> void:
	for p in pool:
		var m := float(p.morale)
		var change := 0.0
		if String(p.current_team_name) == "":
			if int(p.age) >= 18:
				change -= 0.01
		else:
			var share := float(ice.get(int(p.id), 0.5))
			if share >= 0.99:
				change += 0.01
			elif share <= 0.16:
				change -= 0.03
			elif share <= 0.4:
				change -= 0.005
			var key := "%s|%s" % [String(p.current_league_id), String(p.current_team_name)]
			if standing.has(key):
				var place := float(standing[key])
				if place < 0.34:
					change += 0.015
				elif place > 0.66:
					change -= 0.015
		if p.has_character_trait("hot_headed"):
			change *= 1.5
		var target := 0.7 if p.has_character_trait("content") else SETTLED
		change += (target - m) * 0.05
		p.morale = clampf(m + change, 0.05, 0.95)


## Where each team sits in its league right now (0 = top, 1 = bottom), keyed "league|team name".
static func standings_places(registry: Dictionary, seasons: Dictionary) -> Dictionary:
	var out := {}
	for lid in seasons.keys():
		var s: Dictionary = seasons[lid]
		var order := LeagueSystem.standings_order(s)
		for i in range(order.size()):
			var t := LeagueSystem.team(registry, String(order[i]))
			if not t.is_empty():
				out[LeagueSystem.sim_key(t)] = float(i) / float(maxi(1, order.size() - 1))
	return out


## Chemistry bonus (rating points) for a roster.
static func chemistry(players: Array) -> float:
	if players.is_empty():
		return 0.0
	var seasons := 0.0
	var mood := 0.0
	var leaders := 0
	for p in players:
		seasons += minf(4.0, float(p.team_seasons))
		mood += float(p.morale)
		if p.has_character_trait("bossy") or p.has_character_trait("team_player"):
			leaders += 1
	seasons /= float(players.size())
	mood /= float(players.size())
	return clampf(seasons * 0.5 + minf(3.0, float(leaders)) * 0.4 + (mood - SETTLED) * 5.0, -3.0, 4.0)
