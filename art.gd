extends Node2D

const Sim = preload("res://colony.gd")
const T = 24
var sim
var palette = {}
var halo: GradientTexture2D

func _init():
	halo = GradientTexture2D.new()
	halo.width = 128
	halo.height = 128
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5,0.5)
	halo.fill_to = Vector2(1,0.5)
	halo.gradient = Gradient.new()
	halo.gradient.offsets = PackedFloat32Array([0,0.33,0.7,1])
	halo.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.5),Color(1,1,1,0.1),Color(1,1,1,0)])

func ink(c):
	if c is Color:
		return c
	if not palette.has(c):
		palette[c] = Color.hex((c<<8)+255)
	return palette[c]

func b(x,y,w,h,c):
	draw_rect(Rect2(roundf(x),roundf(y),w,h),ink(c))

func poly(x,y,points,c):
	var pts = PackedVector2Array()
	for i in range(0,points.size(),2):
		pts.push_back(Vector2(x+points[i],y+points[i+1]))
	draw_colored_polygon(pts,ink(c))

func glow(x,y,r,c,a):
	draw_texture_rect(halo,Rect2(x-r,y-r,2*r,2*r),false,Color(ink(c),a))

func pixel_line(x,y,u,v,c,width=1):
	var n = maxi(abs(x-u),abs(y-v))
	for i in n+1:
		var k = float(i)/maxi(n,1)
		b(lerpf(x,u,k),lerpf(y,v,k),width,width,c)

func ladder(x,y):
	for dx in [3,18]:
		b(x+dx-1,y,5,24,0x101421)
		b(x+dx,y,3,24,0x9c563f)
		b(x+dx,y,1,24,0xf5b66f)
	for i in [2,10,18]:
		b(x+4,y+i,16,4,0x121b2a)
		b(x+4,y+i,16,2,0xcf8355)
		b(x+6,y+i,12,1,0xffd38a)

func gem(x,y,s,c1,c2,c3):
	poly(x,y,[-s,0,-s,-s,0,-s*2,s,-s,s,0,0,s],c1)
	poly(x,y,[-s,-s,0,-s*2,0,0,-s,0],c2)
	poly(x,y,[-s,-s,0,-s*2,s,-s,0,-s+1],c3)
	b(x-s,y-s,1,s,c3)
