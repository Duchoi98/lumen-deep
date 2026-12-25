extends "res://art.gd"

var rng = RandomNumberGenerator.new()
func roll(lo,hi):
	return rng.randi_range(lo,hi)

func _draw():
	rng.seed = 310
	b(0,0,Sim.W*T,Sim.H*T,0x122039)
	for focus in [Vector2i(26,15),Vector2i(8,15),Vector2i(44,10),Vector2i(31,28),Vector2i(21,7),Vector2i(42,23)]:
		glow(focus.x*T,focus.y*T,265,0x177b86,0.8)
	for layer in 3:
		for i in range(0,Sim.W*T,8):
			var x = i+roll(-4,4)
			var col = [0x1b4e64,0x183b53,0x142d46][layer]
			var height = roll(18,108)-layer*12
			var w = roll(5,17)
			for base in [17*T,31*T]:
				var h = height + int(24*sin(i*0.036+layer))+24
				if h > 13:
					poly(x,base,[0,0,0,-h+12,3,-h,w,-h+9,w,0],col)
					b(x+2,base-h+8,2,h/2,Color(0.24,0.7,0.8,0.08))
				var top = base-210-roll(0,20)
				var deep = maxi(17,roll(25,98)-layer*17)
				poly(x,top,[0,0,0,deep-8,w/2,deep+16,w,deep-16,w,0,w/2,-30],col)
	glow(631,340,153,0x51e0b6,0.21)
	glow(565,488,124,0x10617d,0.52)
	for i in 2800:
		b(roll(0,1296),roll(0,816),roll(1,2),1,Color(0.45,0.83,0.9,rng.randf_range(0.05,0.5)))
	# Shape each pocket before drawing the foreground rock.
	for p in sim.cells:
		var x = p.x*T
		var y = p.y*T
		rng.seed = p.x*713+p.y*1871
		if sim.air.has(p+Vector2i.DOWN):
			for i in 5:
				var h = roll(5,18)
				var xx = x+roll(0,20)
				poly(xx,y+23,[-3,0,1,h,4,h-4,6,0],0x101d35)
			if roll(0,3) != 0:
				vine(x+roll(2,20),y+21,roll(11,49))
		if sim.air.has(p+Vector2i.UP):
			for i in 9:
				var h = roll(2,9)
				b(x+roll(0,21),y-h,3,h,0x10233a)
			if sim.machines.has(p+Vector2i.UP) or sim.drops.has(p+Vector2i.UP):
				continue
			if p in [Vector2i(18,17),Vector2i(33,17),Vector2i(20,21),Vector2i(29,21)] or roll(1,8) == 1:
				crystals(x+12,y)
			elif roll(0,4) == 0:
				shrooms(x+12,y)
			else:
				fern(x+11,y)
	for p in sim.cells:
		draw_rock(p)
	for p in sim.machines:
		var x = p.x*T
		var y = p.y*T
		if sim.machines[p] == Sim.LADDER:
			ladder(x,y)
		if sim.machines[p] == Sim.FLOOR:
			b(x,y,T,T,0x101729)
			b(x+1,y+1,T-2,T-2,0x425069)
			b(x+2,y+5,T-4,16,0x20283e)
			b(x+1,y,T-2,2,0xa0c7c7)
			for n in range(3,19,5):
				pixel_line(x+n,y+16,x+n+4,y+10,0x566681,2)

func draw_rock(p):
	rng.seed = p.x*2951+p.y*4771
	var x = p.x*T
	var y = p.y*T
	var kind = sim.cells[p]
	var edge = false
	for d in Sim.DIRECTIONS:
		if sim.air.has(p+d):
			edge = true
	var band = sin(p.x*0.39+p.y*0.72)+cos(p.x*0.83-p.y*0.21)
	var light = band > 0.4
	var base = [0x34304c,0x39334f,0x302d49,0x403751] if light else [0x27273f,0x2a2b46,0x302e4c,0x2c2a46]
	if edge:
		base = [0x554260,0x584561,0x52415c,0x483c5a]
	if kind == Sim.SUN:
		base = [0x573645,0x643945,0x513043,0x734342]
	if kind == Sim.DIRT:
		base = [0x905036,0x7c4937,0xa35f40,0x88462f]
	if kind == Sim.BEDROCK:
		base = [0x111529,0x1e2037,0x171c32,0x1c1f31]
	b(x,y,T,T,0x17192f)
	var mid = roll(7,17)
	var top = roll(7,14)
	var k = roll(1,5)
	poly(x,y,[0,2,3,0,mid,0,mid+2,top-2,mid-3,top+2,0,top+1],base[roll(0,3)])
	poly(x,y,[mid+1,0,22,0,24,3,24,top+4,mid+3,top-2],base[roll(0,3)])
	poly(x,y,[0,top+2,mid-3,top+3,mid+k,23,2,24,0,22],base[roll(0,3)])
	poly(x,y,[mid-2,top+2,mid+3,top,24,top+5,24,23,mid+k+1,24],base[roll(0,3)])
	b(x+2,y+2,mid-3,1,Color(0.85,0.67,0.87,0.13))
	b(x+1,y+top+3,mid-5,1,Color(0.85,0.67,0.87,0.11))
	for i in 8:
		b(x+roll(1,20),y+roll(2,22),roll(1,3),roll(1,2),Color(0.07,0.05,0.17,0.34))
	if kind == Sim.SUN:
		glow(x+12,y+12,20,0xff913b,0.32)
		for g in [[6,10,3],[15,8,3],[12,16,4],[19,18,2],[5,19,2]]:
			gem(x+g[0],y+g[1],g[2],0xb85728,0xf49327,0xffdf6e)
	if kind == Sim.DIRT:
		for g in [[4,12,4],[13,9,6],[10,18,4],[19,16,3]]:
			b(x+g[0],y+g[1],g[2],3,0x543635)
			b(x+g[0],y+g[1]-1,g[2]-1,2,0xffbd79)
	if kind == Sim.CORE:
		b(x+2,y+2,20,20,0x221633)
		for i in [3,17]:
			b(x+i,y+3,4,2,0xc785fc)
			b(x+i,y+19,4,2,0xc785fc)
		gem(x+12,y+15,6,0x724ce8,0xcb89ff,0xf9dcff)
		glow(x+12,y+12,26,0xc149ff,0.5)
	if sim.air.has(p+Vector2i.DOWN):
		b(x,y+21,T,3,0x11182b)
		for i in range(0,23,4):
			b(x+i,y+20,4,roll(2,6),0x191b33)
	if sim.air.has(p+Vector2i.LEFT):
		b(x,y,3,T,0x16182e)
		b(x+2,y+1,1,T-3,0x79607a)
	if sim.air.has(p+Vector2i.RIGHT):
		b(x+21,y,3,T,0x16182e)
		b(x+20,y+2,1,19,0x79607a)
	if sim.air.has(p+Vector2i.UP):
		b(x,y-1,T,6,0x152537)
		for i in range(0,24,3):
			var h = roll(3,8)
			b(x+i,y,3,h,0x1a4248)
			b(x+i,y-1,3,h-2,0x23736b)
			b(x+i,y-1,3,roll(1,3),0x64bd87)
			if roll(0,1):
				b(x+i,y-roll(2,4),1,4,0x6add97)

func vine(x,y,length):
	for i in length:
		var xx = x+int(sin(i*0.24)*1.6)
		b(xx,y+i,2,1,0x102837)
		if i % 5 == 1:
			var dx = 1 if i%2 else -3
			b(xx+dx,y+i,4,2,0x236055)
			b(xx+dx+1,y+i+2,2,1,0x399876)
		if i%17 == 6:
			glow(xx,y+i,11,0x5effbc,0.6)
			b(xx,y+i,2,3,0x76f4ac)

func fern(x,y):
	for i in 7:
		var dx = roll(-11,11)
		var h = roll(4,13)
		pixel_line(x,y-1,x+dx,y-h,0x125053,2)
		pixel_line(x+dx/2,y-h/2,x+dx,y-h,0x288476,2)
		b(x+dx,y-h,2,1,0x56c791)

func crystals(x,y):
	glow(x,y-14,42,0x12eadb,0.4)
	for g in [[-7,12,3],[6,16,4],[0,23,5]]:
		var xx = x+g[0]
		var h = g[1]+roll(-3,5)
		var w = g[2]
		poly(xx,y,[-w,0,-w,-h+5,0,-h,w,-h+5,w,0],0x117586)
		poly(xx,y,[-w,0,-w,-h+5,0,-h,1,0],0x2bd2c0)
		poly(xx,y,[-w,-h+5,0,-h,w,-h+5,0,-h+8],0xb4ffdf)
		b(xx-w,y-h+5,1,h-5,0x78ffeb)
	fern(x,y)

func shrooms(x,y):
	for dx in [-6,4]:
		var h = roll(7,13)
		b(x+dx,y-h,2,h,0xebae9a)
		b(x+dx-5,y-h,12,3,0xa14669)
		b(x+dx-3,y-h-3,8,4,0xf87179)
		b(x+dx-2,y-h-3,3,1,0xffda92)
