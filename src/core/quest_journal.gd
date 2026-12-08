class_name QuestJournal
extends RefCounted

static func owns_plot(state: Dictionary) -> bool:
	for plot: Dictionary in state.market.plots.values():
		if plot.owner==state.self.id:
			return true
	return false

static func entries(state: Dictionary) -> Array[Dictionary]:
	var log: Dictionary = state.self.get("quest_log",{})
	var prefs: Dictionary = log.get("entries",{})
	var rows: Array[Dictionary] = []
	if state.self.has("held_slot"):
		rows.append({"id":"plot","category":"guide","title":"圈定家园","detail":"在灰帆岛选择一片空地，领取自己的第一块地皮。地皮保护设施并可继续扩建。","done":owns_plot(state),"priority":2})
	var lesson: int = int(state.self.get("frontier_lesson",FrontierGuide.COMPLETE))
	for i: int in range(FrontierGuide.COMPLETE):
		if i>lesson:
			break
		rows.append({"id":"lesson_%d" % i,"category":"guide","title":FrontierGuide.LESSONS[i][0],
			"detail":FrontierGuide.instruction(i,state),"done":lesson>i})
	var story: Dictionary = state.get("campaign",{})
	if story.get("active",false):
		var unlocked: int = mini(int(story.chapter)+1,VoyageCampaign.CHAPTERS.size())
		for i: int in range(unlocked):
			var stage: Array = VoyageCampaign.CHAPTERS[i]
			rows.append({"id":"chapter_%d" % i,"category":"main","title":stage[0],"detail":stage[1],
				"done":int(story.chapter)>i,"goals":story.get("goals",[]) if int(story.chapter)==i else []})
	for id: String in state.market.orders:
		var order: Dictionary = ConfigDB.entry("npcs",id)
		if order.is_empty():
			continue
		var delivered: int = int(state.market.get("order_progress",{}).get(id,0))
		var product: Dictionary = ConfigDB.entry("items",str(order.item_id))
		rows.append({"id":"order_%s/%d" % [id,int(state.clock.day)],"category":"daily","title":order.name,
			"detail":"向商会交付 %s · %d/%d" % [product.name,mini(delivered,int(order.count)),int(order.count)],"done":delivered>=int(order.count)})
	for id: String in prefs:
		var saved: Dictionary = prefs[id].get("saved",{})
		if id.begins_with("order_") and not id.ends_with("/%d" % int(state.clock.day)) and not saved.is_empty():
			rows.append(saved.duplicate())
	for row: Dictionary in rows:
		var preference: Dictionary = prefs.get(row.id,{})
		row.priority = int(preference.get("priority",row.get("priority",0)))
		row.archived = bool(preference.get("archived",false)) and bool(row.done)
		row.tracked = log.get("tracking","")==row.id and not row.done
	rows.sort_custom(func(a: Dictionary,b: Dictionary)->bool:
		if a.tracked!=b.tracked:
			return a.tracked
		if a.done!=b.done:
			return not a.done
		return int(a.priority)>int(b.priority))
	return rows

static func update(state: Dictionary,args: Dictionary) -> String:
	var player: Dictionary = state.self
	var log: Dictionary = player.get("quest_log",{"tracking":"","entries":{}})
	var id: String = str(args.get("id",""))
	var prefs: Dictionary = log.entries
	for old: String in prefs.keys():
		if old.begins_with("order_") and not old.ends_with("/%d" % int(state.clock.day)) and not prefs[old].has("saved"):
			prefs.erase(old)
	for row: Dictionary in entries(state):
		if row.id!=id:
			continue
		var preference: Dictionary = prefs.get(id,{})
		match str(args.get("mode","")):
			"track":
				if row.done:
					return "任务已完成"
				log.tracking = "" if log.tracking==id else id
			"archive":
				if not row.done:
					return "任务完成后可归档"
				preference.archived = not bool(row.archived)
				if id.begins_with("order_"):
					preference.saved = row.duplicate()
			"priority":
				preference.priority = clampi(int(args.get("priority",0)),0,2)
			_:
				return ""
		if not preference.is_empty():
			prefs[id] = preference
			if prefs.size()>80:
				prefs.erase(prefs.keys()[0])
		player.quest_log = log
		return "任务手册已更新"
	return "任务已失效或尚未解锁"

static func marker(state: Dictionary) -> Dictionary:
	if state.zone.has("interior"):
		return {}
	var track: String = str(state.self.get("quest_log",{}).get("tracking",""))
	if track.begins_with("order_") and track.ends_with("/%d" % int(state.clock.day)) and state.zone.id==ZoneManager.HOME:
		for fixture: Dictionary in state.zone.buildings.values():
			if str(fixture.kind)=="noticeboard":
				return {"pos":IslandPlayer.point(fixture),"name":"商会交付"}
		var capital: Dictionary = state.zone.get("capital",{})
		if not capital.is_empty():
			return {"pos":IslandPlayer.point(capital),"name":"潮汐城"}
	if track=="chapter_%d" % int(state.get("campaign",{}).get("chapter",-1)):
		return VoyageCampaign.marker(state)
	if state.zone.id==ZoneManager.HOME and (track.is_empty() or track=="plot") and not owns_plot(state):
		return {"pos":WorldMap.spawn_point(state.zone),"name":"选择地皮"}
	var onboarding: Dictionary = FrontierGuide.marker(state)
	return VoyageCampaign.marker(state) if onboarding.is_empty() else onboarding
