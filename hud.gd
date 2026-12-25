extends "res://art.gd"

const WHITE = 0xf2f4ef
const GOLD = 0xffc35c
const GRAY = 0xa1b5c8
const MINT = 0x68e2c5
const RED = 0xff8975
const INK = 0x0d1625
const PANEL = 0x132033
const LINE = 0x35475f
const Research = Sim.Research
const HINTS = [
	"Drag across dirt, rock or minerals. Requires matching dig level.",
	"Drag vertically to connect levels. Costs 2 kg fiber per tile.",
	"Drag horizontally to bridge a gap. Costs 2 kg stone per tile.",
	"",
	"",
	"",
	"Cancel orders or dismantle structures. Right-click cancels 1 tile.",
	"Sleeps three. Stores 40 kg materials and 4 food units (300 kcal each).",
	"",
	"Cut reeds or pick fruit. Mark a loose pile to prioritize hauling."
]
var game
var buttons = {}
var font = SystemFont.new()
var bold = SystemFont.new()
var mouse = Vector2.ZERO

func _ready():
	font.font_names = PackedStringArray(["Segoe UI","DejaVu Sans","Arial"])
	bold.font_names = font.font_names
	bold.font_weight = 700

func label(x,y,s,size=16,c=WHITE,strong=false,center=false):
	var f = bold if strong else font
	var width = f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x if center else 0.0
	draw_string(f,Vector2(roundf(x-width/2),y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,ink(c))

func box(r,fill=INK,stroke=LINE,radius=10,border=1):
	var style = StyleBoxFlat.new()
	style.bg_color = ink(fill)
	style.set_corner_radius_all(radius)
	style.border_color = ink(stroke)
	style.set_border_width_all(border)
	draw_style_box(style,r)

func button(id,r,title="",chosen=false,size=16):
	buttons[id] = r
	var hot = r.has_point(mouse)
	box(r,GOLD if chosen else (0x30445d if hot else 0x1c2b40),GOLD if chosen or hot else LINE,7)
	if title != "":
		label(r.get_center().x,r.get_center().y+size*0.35,title,size,INK if chosen else WHITE,true,true)

func target(p):
	for key in buttons:
		if buttons[key].has_point(p):
			return key
	return ""

func blocked(p):
	var ir: Rect2 = inspector_rect()
	return p.y <= 76 or Rect2(18,94,305,164).has_point(p) or supplies_rect().has_point(p) or bar_rect().has_point(p) or tab_bar_rect().has_point(p) or (ir.size.x > 0 and ir.has_point(p)) or target(p) != "" or not Rect2(0,0,1440,900).has_point(p)

func _draw():
	if game == null:
		return
	sim = game.sim
	buttons.clear()
	mouse = game.pointer_pos() if game.modal == "" else Vector2(-1,-1)
	top_bar()
	objectives()
	supplies()
	tools()
	button("air",Rect2(1234,94,182,42),"O₂   Air overlay    O",game.actors.overlay,15)
	if game.actors.overlay:
		box(Rect2(1234,142,182,36))
		label(1246,166,"Low",14,RED,true)
		for i in 72:
			b(1282+i,157,1,7,Color("e64759").lerp(Color("49cbfa"),i/71.0))
		label(1363,166,"High",14,0x69dcff,true)
	kin_summary()
	inspector_panel()
	button("help",Rect2(24,834,107,44),"?   Guide")
	button("center",Rect2(1280,834,136,44),"⌖   Recenter")
	if game.modal != "":
		dialog()
	elif game.timer > 0:
		toast(game.message,675)
	else:
		context()

func top_bar():
	b(0,0,1440,76,INK)
	b(0,74,1440,2,LINE)
	glow(41,38,34,0x2cffbd,0.24)
	gem(31,45,7,0x288f94,0x50d4ba,0xc1fff1)
	gem(53,44,6,0x288f94,0x50d4ba,0xc1fff1)
	gem(42,40,11,0x208689,0x59e4c2,0xc1fff1)
	label(76,46,"LUMEN",22,WHITE,true)
	label(157,46,"DEEP",22,MINT,true)
	for x in [236,1032]:
		b(x,17,1,42,LINE)
	var values = [str(sim.crew.size()),str(roundi(sim.oxygen()*100))+"%",str(sim.stock()),"%d kg"%sim.stock_of("Fiber"),"%d kg"%sim.stock_of("Stone"),str(sim.rp)]
	var words = ["Kin","Oxygen","Food kcal","Fiber","Stone","Research"]
	for i in 6:
		var x = [260,370,505,626,747,894][i]
		if i == 3:
			for dx in [-6,0,6]:
				pixel_line(x+14,48,x+14+dx,29,0xe2a84c,2)
				b(x+13+dx,26,4,8,0xffdc7d)
			b(x+9,40,12,2,0xf48942)
		elif i == 5:
			draw_circle(Vector2(x+14,34),9,ink(GOLD),false,3,true)
			b(x+9,46,11,3,GOLD)
			b(x+11,51,7,2,GOLD)
			b(x+13,32,3,8,GOLD)
		else:
			resource(3 if i == 4 else i,x+14,38)
		label(x+39,30,words[i],14,GRAY,true)
		var warn = (i == 1 and sim.oxygen() < 0.35) or (i == 2 and sim.stock() < 300)
		label(x+39,56,values[i],21,RED if warn else WHITE,true)
	buttons["research_top"] = Rect2(881,8,150,58)
	label(1056,36,"Cycle %02d"%(1+int(sim.elapsed/Sim.CYCLE)),18,WHITE,true)
	b(1057,47,78,5,LINE)
	b(1057,47,roundi(78*fmod(sim.elapsed,Sim.CYCLE)/Sim.CYCLE),5,GOLD)
	for i in 4:
		var x = 1156+i*48
		button("speed"+str(i),Rect2(x,18,42,40),["","1×","2×","4×"][i],game.speed == i)
		if i == 0:
			for dx in [15,23]:
				b(x+dx,31,4,14,INK if game.speed == 0 else WHITE)
	button("menu",Rect2(1372,18,44,40))
	for y in [31,37,43]:
		b(1384,y,20,2,WHITE)

func resource(i,x,y):
	match i:
		0:
			b(x-10,y-13,5,9,GOLD)
			b(x+5,y-13,5,9,GOLD)
			b(x-10,y-6,20,13,0xef9551)
			b(x-7,y-12,14,3,GOLD)
			b(x-7,y+1,14,7,0xffe4b8)
			b(x-5,y-4,3,6,INK)
			b(x+2,y-4,3,6,INK)
			b(x-1,y+2,3,2,INK)
		1:
			for d in [[-4,3,8],[6,-7,5],[9,7,3]]:
				draw_circle(Vector2(x+d[0],y+d[1]),d[2],ink(0x60cffa),false,2.5,true)
			b(x-8,y,3,3,WHITE)
		2:
			poly(x,y,[-11,-4,1,-6,10,-3,7,7,1,12,-7,8],0xf47b59)
			b(x-6,y-2,4,3,0xffce88)
			pixel_line(x,y-5,x+5,y-11,0xa6db63,3)
			b(x-6,y-11,6,4,0x6fb85f)
		3:
			poly(x,y,[-12,3,-6,-8,4,-10,12,2,8,9,-9,9],0x8191ad)
			poly(x,y,[-12,3,-6,-8,4,-10,2,-2],0xc1ccdc)
			poly(x,y,[2,-2,12,2,8,9,-2,9],0x55687c)
		4: gem(x,y+5,8,0xc06426,0xffae2e,0xffed91)
		5: poly(x,y,[-1,-12,9,-12,2,-2,10,-2,-6,14,-2,3,-10,3],GOLD)

func supplies_rect():
	return Rect2(22,265,300,154 if sim != null and sim.demand > 0 else 127)

func supplies():
	var rect = supplies_rect()
	box(rect,Color(0.045,0.082,0.14,0.96),LINE,12)
	label(40,289,"STORAGE",13,GRAY,true)
	label(162,289,"LOOSE",12,GRAY,true,true)
	label(224,289,"STORED",12,GRAY,true,true)
	label(287,289,"FREE",12,GRAY,true,true)
	var names = ["Fiber","Dirt","Stone"]
	for i in names.size():
		var y = 313+i*22
		var loose = sim.ground_kg(names[i])
		label(40,y,names[i],15,WHITE)
		label(162,y,"%d kg"%loose,14,GOLD if loose else GRAY,true,true)
		var stored = sim.nest_stock(names[i])
		var free = sim.stock_of(names[i])
		label(224,y,"%d kg"%stored,14,WHITE if stored else GRAY,true,true)
		label(287,y,"%d kg"%free,14,MINT if free else GRAY,true,true)
	var fy = 313 + names.size()*22
	var loose_u = sim.loose_food_units()
	var stored_u = sim.stored_food_units_total()
	var total_u = loose_u + stored_u
	label(40,fy,"Sunberry",15,WHITE)
	label(162,fy,"%d u"%loose_u,14,GOLD if loose_u else GRAY,true,true)
	label(224,fy,"%d u"%stored_u,14,WHITE if stored_u else GRAY,true,true)
	label(287,fy,"%d u"%total_u,14,MINT if total_u else GRAY,true,true)
	if rect.size.y > 128:
		b(40,387,263,1,LINE)
		label(40,408,"Power",14,GRAY,true)
		label(239,408,"%d / %d kW"%[sim.demand,sim.capacity],15,RED if sim.demand > sim.capacity else MINT,true,true)

func objectives():
	box(Rect2(22,94,300,162),Color(0.045,0.082,0.14,0.96),LINE,12)
	var ok = [sim.materials.has("Fiber"),sim.stock_of("Fiber") >= 4 or sim.built_nest or sim.jobs.values().any(func(j): return j.kind == Sim.NEST),sim.built_nest]
	var tasks = ["Cut two golden reed clumps","Gather 4 kg of fiber","Build a Simple nest (3)"]
	if sim.ground_kg("Fiber") > 0:
		tasks[1] = "Have 4 kg of free fiber"
	var title = "FIRST SHELTER"
	if sim.built_nest:
		title = "STONE TOOLS"
		tasks = ["Gather a gray stone pile","Study leverage","Invent a stone pick"]
		ok = [sim.materials.has("Stone"),sim.known.has("Leverage"),sim.known.has("Stone pick")]
	if sim.known.has("Stone pick"):
		title = "EXPAND THE SETTLEMENT"
		tasks = ["Have two simple nests","Build a woven ladder","Build a stone floor"]
		ok = sim.settlement_goals()
	if sim.won:
		title = "SETTLEMENT ESTABLISHED"
	label(42,122,title,16,GOLD,true)
	label(274,122,"%d/3"%ok.count(true),15,MINT,true)
	for i in 3:
		var y = 149+26*i
		box(Rect2(43,y-12,14,14),MINT if ok[i] else PANEL,MINT if ok[i] else 0x60748a,4)
		if ok[i]:
			pixel_line(46,y-6,49,y-3,INK,2)
			pixel_line(49,y-3,54,y-9,INK,2)
		label(67,y,tasks[i],16,MINT if ok[i] else WHITE)
	button("research",Rect2(37,213,270,34),"Research    •    %d RP      R"%sim.rp,false,15)
	if game.speed == 0:
		toast("PAUSED    /    Space to resume",100)
	elif sim.elapsed < 8:
		toast("Cut reeds with Gather (1). Builders use loose or stored materials.",100,MINT)
	elif sim.oxygen()<0.35 or sim.stock() < 300 or sim.demand>sim.capacity:
		var alert = "Power shortage   /   Check power"
		if sim.stock()<300: alert = "Low fruit supply   /   Check the grove"
		if sim.oxygen()<0.35: alert = "Low oxygen   /   Return to the grove"
		toast(alert,100,RED)

func tab_bar_rect():
	return Rect2(720-124,740,248,30)

func bar_rect():
	var items = sim.toolbar_for(game.bar_tab) if sim != null else []
	var w = maxi(3, items.size())*108+20
	return Rect2(720-w/2,774,w,112)

func tools():
	var tabs = tab_bar_rect()
	button("tab/actions",Rect2(tabs.position.x,tabs.position.y,120,30),"Actions",game.bar_tab == "actions",14)
	button("tab/buildings",Rect2(tabs.position.x+128,tabs.position.y,120,30),"Buildings",game.bar_tab == "buildings",14)
	var rect = bar_rect()
	box(rect,INK,LINE,14)
	var items = sim.toolbar_for(game.bar_tab)
	var start_w = items.size()*108 - 4
	var x = 720 - start_w/2
	for i in items:
		var on = game.tool == i
		var assigning = game.assigning_tool == i
		button("tool"+str(i),Rect2(x,786,104,88),"",on or assigning)
		var slot_txt = "#?" if assigning else game.slot_label_for_tool(i)
		label(x+10,806,slot_txt,13,0x855123 if (on or assigning) else (GOLD if slot_txt != "" else GRAY),true)
		label(x+52,861,Sim.TOOLS[i],16,INK if (on or assigning) else WHITE,true,true)
		draw_set_transform(Vector2(x+28,792),0,Vector2(2,2))
		icon(i)
		draw_set_transform(Vector2.ZERO)
		x += 108
	if game.modal != "":
		return
	if game.assigning_tool >= 0:
		toast("Press 1-9 or 0 to assign %s   •   Backspace to clear   •   Esc to cancel"%Sim.TOOLS[game.assigning_tool],704,GOLD)
		return
	var id = target(mouse)
	var current = int(id.trim_prefix("tool")) if id.begins_with("tool") else game.tool
	if current < 0:
		toast("Left-click any tile to inspect (click again to cycle)   •   Pick a tool below to order",704)
		return
	var cost = "    •    "+sim.price(current) if sim.cost_amount(current) > 0 else ""
	var hint = HINTS[current]
	if current == Sim.HARVEST and sim.ground_kg("Fiber") > 0:
		hint = "Loose fiber is ready to build with. Mark it to move it into storage."
	if current == Sim.DIG:
		hint = "Drag to dig   •   Bare paws level 0   •   Stone pick level 1"
	if id.begins_with("tool"):
		hint += "   •   Right-click to assign number (1-9, 0)"
	toast(hint+cost,704)

func icon(i):
	match i:
		Sim.HARVEST:
			for d in [-6,0,6]:
				pixel_line(11,21,11+d,5,0x594030,3)
				b(11+d,3,3,8,0x985822)
				b(11+d,3,2,6,0xffecb2)
			b(7,15,11,3,0x995124)
		Sim.NEST:
			b(2,11,20,8,0x8c472e)
			b(4,10,16,6,0x4c3031)
			for dx in range(2,21,4):
				pixel_line(dx,18,dx+3,14,0xffcd7e,2)
			b(10,6,5,7,0xfff8cf)
		0:
			if not sim.known.has("Stone pick"):
				for dx in [4,10,16]:
					b(dx,5 if dx != 10 else 2,5,6,0x874c34)
				b(5,13,15,6,0x874c34)
				b(8,10,9,11,0x874c34)
				return
			pixel_line(4,20,17,7,INK,3)
			pixel_line(4,19,16,7,0xae6235,2)
			pixel_line(5,19,16,8,0xf2a763)
			poly(0,0,[4,4,11,3,17,5,21,10,22,16,17,12,12,8],INK)
			poly(0,0,[6,4,11,4,17,6,20,10,21,14,17,10,12,7],0xe5f2f5)
			b(13,6,3,3,0x668499)
		1:
			for dx in [5,16]:
				b(dx,3,3,19,0xbf6b41)
				b(dx,3,1,19,0xffcd82)
			for y in [5,11,17]:
				b(5,y,14,2,0xffc077)
		2:
			b(2,7,20,11,0x47596f)
			b(2,6,20,3,0xb9d3da)
			b(3,10,18,6,0x243347)
			for x in [4,10,16]:
				pixel_line(x,14,x+2,11,0x85a2b6,2)
		3:
			b(3,6,18,15,0x955635)
			b(4,4,16,3,0xf6ac4c)
			b(5,8,14,11,INK)
			b(2,20,20,2,0x78919d)
			poly(0,0,[12,6,17,6,13,12,17,12,9,20,11,14,7,14],0xffdf64)
		4:
			b(3,4,18,17,0x489eab)
			b(5,6,14,13,INK)
			for k in 4:
				var v = Vector2(5,1).rotated(k*PI/2)
				pixel_line(11,11,11+roundi(v.x),11+roundi(v.y),0x94f6ec,3)
			b(11,11,3,3,WHITE)
		5:
			b(4,14,16,7,0x9f5c43)
			b(2,13,20,3,0xf3b176)
			b(11,7,2,7,0x548852)
			b(5,5,6,5,0x7aca64)
			b(3,4,6,3,0xb7ef71)
			b(13,7,6,4,0x4baf62)
			b(15,5,5,4,0x8ee979)
			b(8,10,4,4,0xff6f55)
		6:
			for j in [0,1]:
				pixel_line(5,5+12*j,17,17-12*j,0x913840,4)
				pixel_line(5,5+12*j,17,17-12*j,0xff8875,3)

func toast(s,y,c=WHITE):
	var w = bold.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+40
	box(Rect2(720-w/2,y,w,35),Color(0.043,0.08,0.13,0.96),LINE,9)
	label(720,y+23,s,15,c,true,true)

func inspector_rect() -> Rect2:
	if game == null or game.modal != "":
		return Rect2()
	var info: Dictionary = game.current_inspection()
	if info.is_empty():
		return Rect2()
	var rows: Array = info.item.get("rows", [])
	var has_cycle: bool = int(info.total) > 1
	var h: float = 68.0 + rows.size() * 23.0 + (24.0 if has_cycle else 8.0)
	return Rect2(1106, 822 - h, 310, h)

func inspector_panel() -> void:
	if game == null or game.modal != "":
		return
	var info: Dictionary = game.current_inspection()
	if info.is_empty():
		return
	var item: Dictionary = info.item
	var rows: Array = item.get("rows", [])
	var total: int = int(info.total)
	var idx: int = int(info.index)
	var rect: Rect2 = inspector_rect()
	box(rect, Color(0.045, 0.082, 0.14, 0.96), MINT, 12)
	var x := rect.position.x
	var y := rect.position.y
	label(x + 16, y + 24, str(item.get("tag", "")).to_upper(), 11, MINT, true)
	label(x + 16, y + 46, str(item.get("title", "")), 18, GOLD if item.get("kind", "") == "glimmer" else WHITE, true)
	button("inspect_close", Rect2(x + rect.size.x - 34, y + 10, 24, 24), "×", false, 15)
	if total > 1:
		button("inspect_prev", Rect2(x + rect.size.x - 118, y + 10, 24, 24), "<", false, 13)
		label(x + rect.size.x - 76, y + 27, "%d/%d"%[idx + 1, total], 12, WHITE, true, true)
		button("inspect_next", Rect2(x + rect.size.x - 60, y + 10, 24, 24), ">", false, 13)
	b(x + 16, y + 56, rect.size.x - 32, 1, LINE)
	for i in rows.size():
		var ry := y + 76 + i * 23
		label(x + 16, ry, str(rows[i][0]), 14, GRAY)
		var val_str := str(rows[i][1])
		var val_w := bold.get_string_size(val_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		label(x + rect.size.x - 16 - val_w, ry, val_str, 14, WHITE, true)
	if total > 1:
		label(x + 16, y + rect.size.y - 12, "Left-click tile again to cycle (%d items)"%total, 12, GRAY)

func context():
	if Rect2(496,5,124,64).has_point(mouse):
		toast("Fruit   ·   %s   ·   %d kcal"%[Sim.fruit_mass(sim.stock()),sim.stock()],144)
		return
	var p = game.cell(mouse)
	if blocked(mouse):
		return
	if game.drag != null:
		var ds := "%d cells"%game.actors.selection.size()
		var dw := bold.get_string_size(ds, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24
		var dx := clampf(mouse.x + 20, 12, 1426 - dw)
		var dy := minf(mouse.y + 22, 858)
		box(Rect2(dx, dy, dw, 32), INK, LINE, 6)
		label(dx + 12, dy + 21, ds, 14, WHITE, true)
		return
	var items: Array = game.inspect_items(p)
	if items.is_empty():
		return
	if items.size() == 1:
		var it: Dictionary = items[0]
		var hover_lines: Array = it.get("hover_lines", [])
		if not hover_lines.is_empty():
			var title_s := str(it.title)
			var max_w := bold.get_string_size(title_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			for ln in hover_lines:
				max_w = maxf(max_w, font.get_string_size(str(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
			var width := max_w + 26.0
			var height := 28.0 + hover_lines.size() * 20.0 + 8.0
			var x := clampf(mouse.x + 20.0, 12.0, 1426.0 - width)
			var y := clampf(mouse.y + 22.0, 82.0, 886.0 - height)
			if y + height > 692.0 and x < 1070.0 and x + width > 370.0:
				y = maxf(82.0, mouse.y - height - 16.0)
			box(Rect2(x, y, width, height), Color(0.045, 0.082, 0.14, 0.96), LINE, 8)
			label(x + 12, y + 20, title_s, 14, WHITE, true)
			b(x + 10, y + 27, width - 20, 1, LINE)
			for i in hover_lines.size():
				label(x + 12, y + 44 + i * 20, str(hover_lines[i]), 13, WHITE)
			return
		var s := "%s   ·   %s"%[it.title, it.summary]
		var warning: bool = bool(it.get("warning", false))
		var width = bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24
		var x = clampf(mouse.x + 20, 12, 1426 - width)
		var y = minf(mouse.y + 22, 858)
		if y > 692 and x < 1070 and x + width > 370:
			y = mouse.y - 48
		box(Rect2(x, y, width, 32), INK, LINE, 6)
		label(x + 12, y + 21, s, 14, GOLD if warning else WHITE, true)
		return
	var header := "%d items   ·   Click to cycle"%items.size()
	var max_w: float = bold.get_string_size(header, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var lines: Array = []
	var sel_same: bool = (game.selected_cell != null and game.selected_cell == p)
	for i in items.size():
		var it: Dictionary = items[i]
		var prefix := "▸ " if (sel_same and game.selected_index == i) else "  "
		var line := "%s%s  ·  %s"%[prefix, it.title, it.summary]
		lines.append([line, sel_same and game.selected_index == i, bool(it.get("warning", false))])
		max_w = maxf(max_w, bold.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
	var width: float = max_w + 26.0
	var height: float = 28.0 + lines.size() * 21.0 + 8.0
	var x: float = clampf(mouse.x + 20.0, 12.0, 1426.0 - width)
	var y: float = clampf(mouse.y + 22.0, 82.0, 886.0 - height)
	if y + height > 692.0 and x < 1070.0 and x + width > 370.0:
		y = maxf(82.0, mouse.y - height - 16.0)
	box(Rect2(x, y, width, height), Color(0.045, 0.082, 0.14, 0.96), LINE, 8)
	label(x + 12, y + 19, header, 12, MINT, true)
	b(x + 10, y + 26, width - 20, 1, LINE)
	for i in lines.size():
		var row = lines[i]
		var col = GOLD if row[2] else (MINT if row[1] else WHITE)
		label(x + 12, y + 44 + i * 21, row[0], 13, col, row[1])

func kin_summary():
	var x = 1130
	var y = 187 if game.actors.overlay else 148
	var n = mini(3,sim.crew.size())
	var rect = Rect2(x,y,286,91+n*36)
	buttons["population"] = rect
	box(rect,Color(0.045,0.082,0.14,0.96),GOLD if rect.has_point(mouse) else LINE,12)
	label(x+16,y+26,"GLIMMERS    %d"%sim.crew.size(),15,MINT,true)
	label(x+155,y+26,"Eggs  %d"%sim.eggs.size(),14,GOLD,true)
	box(Rect2(x+243,y+8,26,24),PANEL,LINE,5)
	label(x+256,y+25,"P",14,WHITE,true,true)
	for i in n:
		var c = sim.crew[i]
		var yy = y+51+i*36
		var tint = game.actors.COATS[c.color]
		label(x+16,yy,c.name,15,tint,true)
		label(x+96,yy,"%d kcal"%c.kcal,14,WHITE,true)
		label(x+182,yy,sim.state_of(c),14,RED if c.kcal <= Sim.HUNGRY else MINT,true)
		b(x+16,yy+7,252,4,LINE)
		b(x+16,yy+7,int(252*c.kcal/Sim.MAX_KCAL),4,tint)
	var yy = y+36+n*36
	var prod_kcal: int = sim.food_production_per_cycle()
	var cur_kcal: int = sim.demand_kcal_per_cycle(false)
	var hatch_kcal: int = sim.demand_kcal_per_cycle(true)
	var mature_kcal: int = sim.mature_demand_kcal_per_cycle()
	var support: int = sim.supported()
	var forecast = "%d->%d / %d kcal/cyc"%[cur_kcal,hatch_kcal,prod_kcal] if not sim.eggs.is_empty() else "%d / %d kcal/cyc  •  Feeds %d"%[cur_kcal,prod_kcal,support]
	var f_col = RED if hatch_kcal > prod_kcal else (GOLD if mature_kcal > prod_kcal else GRAY)
	label(x+16,yy+17,forecast,14,f_col,true)
	var msg = "View lives and 24h schedule"
	if not sim.eggs.is_empty():
		msg = "Next hatch in %ds   ·   Open nest"%ceili((sim.eggs[0].hatch-sim.ticks)*Sim.STEP)
	label(x+16,yy+38,msg,14,GOLD if not sim.eggs.is_empty() else GRAY)

func population():
	box(Rect2(226,118,988,664),PANEL,LINE,18,2)
	label(264,166,"Life in the nest",28,GOLD,true)
	label(557,164,"%d living      %d eggs      %d hatched      %d lost"%[sim.crew.size(),sim.eggs.size(),sim.born,sim.deaths],17,WHITE,true)
	button("back",Rect2(1072,137,102,42),"Back   P")
	var prod_kcal: int = sim.food_production_per_cycle()
	var cur_kcal: int = sim.demand_kcal_per_cycle(false)
	var hatch_kcal: int = sim.demand_kcal_per_cycle(true)
	label(264,202,"Adults: 1,200 kcal/cyc  ·  Hatchlings (<4 cyc): 600 kcal/cyc  ·  Demand %d (%d after hatch) / %d produced (feeds %d adults)."%[cur_kcal,hatch_kcal,prod_kcal,sim.supported()],14,GRAY)
	var xs = [264,348,438,506,584,672,798,946,1020,1092]
	var headers = ["Name","Age / %d"%(Sim.LIFESPAN/Sim.DAY),"Kcal","Stamina","Carry","Tool","Status","Work","Egg","Laid"]
	for i in xs.size():
		label(xs[i],248,headers[i],14,MINT,true)
	for i in 7:
		var id = game.page*7+i
		if id >= sim.crew.size(): break
		var c = sim.crew[id]
		var y = 285+i*38
		b(264,y-25,910,1,LINE)
		var status = sim.state_of(c)
		if sim.well_fed(c):
			status += "  %ds"%ceili((c.fed_until-sim.ticks)*Sim.STEP)
		var stam_pct = roundi(100*float(c.get("stamina",1.0)))
		var carry_kg = sim.carrying_kg(c)
		var carry_txt = "%d/%d kg"%[carry_kg, sim.carry_cap(c)]
		var tool_txt = sim.tool_label(c)
		var row = [c.name,"%.1f"%(c.age/float(Sim.DAY)),str(c.kcal),"%d%%"%stam_pct,carry_txt,tool_txt,status,"%d%%"%roundi(100*sim.productivity(c)),"%d%%"%int(c.fertility*100/Sim.EGG_COST),str(c.offspring)]
		for j in xs.size():
			if j == 5:
				button("equip/"+str(id),Rect2(xs[j],y-19,112,26),tool_txt,tool_txt != "None",13)
				continue
			var tint = game.actors.COATS[c.color] if j == 0 else WHITE
			if j == 3:
				tint = RED if stam_pct <= 20 else (GOLD if stam_pct < 65 else MINT)
			elif j == 4:
				tint = GOLD if carry_kg > 0 else GRAY
			elif j == 6:
				tint = RED if c.kcal <= Sim.HUNGRY else MINT
			label(xs[j],y,row[j],15,tint,j == 0)
	if game.page > 0:
		button("prev",Rect2(265,531,110,34),"Previous",false,14)
	if (game.page+1)*7 < sim.crew.size():
		button("next",Rect2(388,531,90,34),"Next",false,14)
	label(268,521,"Spoiled    %s   ·   %d kcal"%[Sim.fruit_mass(sim.spoiled),sim.spoiled],14,GRAY)
	if not sim.eggs.is_empty():
		var first = sim.eggs[0]
		label(552,554,"%s’s egg hatches in %ds."%[first.parent,ceili((first.hatch-sim.ticks)*Sim.STEP)],17,GOLD,true)
	b(264,568,910,1,LINE)
	label(264,602,"Daily schedule (24h)",17,WHITE,true)
	button("brush/0",Rect2(455,580,116,32),"Work / Auto",game.schedule_brush == Sim.SCHED_WORK,14)
	button("brush/1",Rect2(579,580,74,32),"Eat",game.schedule_brush == Sim.SCHED_EAT,14)
	button("brush/2",Rect2(661,580,86,32),"Sleep",game.schedule_brush == Sim.SCHED_SLEEP,14)
	button("preset/auto",Rect2(790,580,104,32),"Auto 20%",false,13)
	button("preset/balanced",Rect2(902,580,132,32),"1 Meal + Sleep",false,13)
	button("preset/feast",Rect2(1042,580,132,32),"2 Meals + Sleep",false,13)
	var now_block: int = sim.current_block()
	var fills = [0x22344c, 0xd98a2b, 0x5c6bc0]
	var strokes = [LINE, GOLD, 0x9fa8da]
	var tags = ["W", "E", "S"]
	for h in Sim.SCHEDULE_BLOCKS:
		var bx = 264 + h * 38
		var rect = Rect2(bx, 624, 35, 34)
		buttons["sched/" + str(h)] = rect
		var mode: int = sim.block_mode(h)
		var hot = rect.has_point(mouse)
		var border_col = MINT if h == now_block else (WHITE if hot else strokes[mode])
		box(rect, fills[mode], border_col, 5, 2 if h == now_block else 1)
		label(bx + 17.5, 646, tags[mode], 14, INK if mode == Sim.SCHED_EAT else WHITE, true, true)
		if h % 3 == 0:
			label(bx + 17.5, 675, "%02d"%h, 12, MINT if h == now_block else GRAY, h == now_block, true)
	label(264,704,"Click or drag blocks to paint. Work / Auto eats at 20% hunger (to 1,440 kcal) and sleeps at 20% stamina.",15,WHITE)
	label(264,730,"Eat blocks feast to 1,800 kcal for Well fed (+25% work, 2x eggs, +25% burn). Sleep blocks rest at nests.",15,WHITE)
	label(264,756,"Each food unit holds 300 kcal. Simple nests store 4 food units and spoil half as fast as loose fruit.",15,GRAY)

func research():
	box(Rect2(122,57,1196,786),PANEL,LINE,18,2)
	label(161,108,"Research",32,GOLD,true)
	label(382,106,"%d RP available"%sim.rp,22,MINT,true)
	label(625,105,"%d actions   •   %d kg fiber   •   %d kg stone"%[sim.actions,sim.stock_of("Fiber"),sim.stock_of("Stone")],17,WHITE,true)
	button("back",Rect2(1163,76,116,43),"Back   R")
	label(162,145,"Actions earn 1 RP each. Discovering a new mineral adds 2 RP once. Dirt, fiber and fruit have no discovery bonus.",17,GRAY)
	label(162,186,"THEORIES",16,MINT,true)
	label(730,186,"INVENTIONS",16,GOLD,true)
	for side in 2:
		var column = Research.THEORIES if side == 0 else Research.INVENTIONS
		var x = 160 if side == 0 else 728
		var y = 201
		for subject in column:
			var entry = column[subject]
			var done = sim.known.has(subject)
			var reason = Research.missing(sim,subject)
			var ready = reason == ""
			box(Rect2(x,y,550,78),INK,0x376d65 if done else LINE,9)
			label(x+15,y+24,subject,17,MINT if done else WHITE,true)
			label(x+15,y+46,entry[3],14,GRAY)
			var hint = reason if not ready else ("Study this theory" if side == 0 else "Invent now")
			if done: hint = "Learned"
			label(x+15,y+66,hint,13,MINT if done or ready else 0xe5b682,true)
			if ready:
				button("learn/"+subject,Rect2(x+439,y+16,95,45),"%d RP"%entry[0],true)
			else:
				label(x+482,y+39,"Done" if done else "%d RP"%entry[0],16,MINT if done else GRAY,true,true)
			y += 84
	box(Rect2(160,551,550,231),INK,LINE,10)
	label(179,581,"FIELD NOTES",15,GOLD,true)
	var notes = ["Cut golden reeds for 2 kg fiber. Native bushes grow 600 kcal / 30s each.",
		"Starting nest sleeps 3 and stores 40 kg materials + 4 food units (300 kcal each).",
		"Builders follow the shortest total worker -> source -> site haul route.",
		"Equip or unequip tools per Glimmer in P. Stone pick enables level 1 digging."]
	for i in notes.size():
		label(179,612+i*27,notes[i],15,WHITE)
	label(179,732,"Discovered",14,MINT,true)
	label(179,758,"  •  ".join(sim.materials.keys()) if not sim.materials.is_empty() else "Nothing yet",15,GRAY)
	label(161,817,"Research spends RP immediately. Building costs are separate. Stone pick unlocks level 1 digging for the nest.",15,GRAY)

func keybinds():
	box(Rect2(340,176,760,540),PANEL,LINE,18,2)
	label(380,228,"Shortcuts",28,GOLD,true)
	label(380,256,"System keys only. Assign 1-9 or 0 directly on the toolbar.",15,GRAY)
	button("back",Rect2(958,196,102,42),"Back")
	for idx in game.BIND_ORDER.size():
		var id = game.BIND_ORDER[idx]
		var col = idx / 3
		var row = idx % 3
		var bx = 380 + col * 356
		var by = 296 + row * 60
		label(bx, by + 25, game.BIND_LABELS[id], 16, WHITE, true)
		var waiting = game.rebinding == id
		var btn_text = "Press key..." if waiting else game.key_label_for(id)
		button("bind/" + id, Rect2(bx + 180, by, 140, 38), btn_text, waiting, 15)
	box(Rect2(380,492,680,104),INK,LINE,10)
	label(402,522,"Toolbar Numbers (1-9, 0)",16,GOLD,true)
	label(402,550,"Right-click any action or building button on the toolbar (or hover + Ctrl+number)",15,WHITE)
	label(402,576,"to pin it to a number key. Press Backspace while assigning to clear its number.",15,GRAY)
	button("keys_reset",Rect2(380,626,210,44),"Reset defaults",false,15)
	label(610,653,"Saved automatically for future sessions.",14,GRAY)

func dialog():
	buttons.clear()
	mouse = get_global_mouse_position()
	b(0,0,1440,900,Color(0.01,0.035,0.08,0.75))
	if game.modal == "research":
		research()
		return
	if game.modal == "population":
		population()
		return
	if game.modal == "keys":
		keybinds()
		return
	if game.modal == "settings":
		return
	box(Rect2(427,188,586,524),PANEL,LINE,18,2)
	var title = {"menu":"Pause Menu","help":"Field guide","lost":"The nest fell silent","won":"The grove is growing","restart":"Start a new nest?"}[game.modal]
	label(720,250,title,30,GOLD,true,true)
	if game.modal == "menu":
		button("back",Rect2(523,286,394,52),"Resume",true)
		button("save",Rect2(523,350,394,50),"Save Game   F5")
		button("settings",Rect2(523,412,394,50),"Settings")
		button("help",Rect2(523,474,394,50),"Field Guide   H")
		button("main_menu",Rect2(523,536,394,50),"Return to Main Menu")
		button("quit",Rect2(523,598,394,50),"Exit Game")
	elif game.modal == "help":
		var lines = [
			"Actions & Buildings tabs hold tools. Right-click a button to assign 1-9 or 0.",
			"3 native bushes grow 600 kcal / 30s each (feeds 6 adults at 1,200 kcal/cyc).",
			"Hatchlings (<4 cyc) eat 600 kcal/cyc & carry 5 kg; adults carry 10 kg.",
			"Nests sleep 3 and store 40 kg mats + 4 food units (300 kcal each, 2x fresh).",
			"Builders reserve Free stock and haul via shortest worker->source->site path.",
			"Dig level 0 with paws, 1 with Stone pick (toggle per Glimmer in P).",
			"Closer workers can take untaken jobs; unreachable orders wait until open.",
			"P: 24h schedule (Auto eats/sleeps at 20%; Eat blocks grant Well fed).",
			"Right-click cancels 1 tile  •  Right-drag or WASD pans  •  Scroll zooms.",
			"R research  •  Space pause  •  O air  •  Esc Pause Menu"]
		for i in lines.size():
			label(450,302+i*27,lines[i],15,MINT if i<3 else WHITE,i<3)
		button("back",Rect2(554,602,332,48),"Back to the nest",true)
	else:
		var win = game.modal == "won"
		var lost = game.modal == "lost"
		var text = "Your Glimmers built a second nest, a ladder and a stone floor." if win else (sim.lost if lost else "Unsaved progress will be lost.")
		label(720,350,text,19,WHITE,true,true)
		if win:
			label(720,394,"Your colony is thriving. Keep digging and expanding your nest.",17,MINT,false,true)
		if lost:
			label(720,394,"Your last playable save has been preserved.",15,MINT,false,true)
			button("load",Rect2(535,456,370,50),"Load Last Save",true)
			button("main_menu",Rect2(535,522,370,50),"Return to Main Menu")
			button("new",Rect2(535,588,370,50),"New Colony")
		else:
			button("back",Rect2(535,474,370,50),"Continue" if win else "Cancel",true)
			button("restart" if win else "new",Rect2(535,540,370,50),"New nest",not win)
	if game.timer>0:
		toast(game.message,734)
