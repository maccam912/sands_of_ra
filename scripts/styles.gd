extends RefCounted
## A finish changes the light on the stones, the dust, the board and the sky.
## Voyage follows the route. The others keep the chosen location and its magic.
const NAME := ["Voyage", "Moon glass", "Sunstone", "Blue lotus", "Gilded hall", "River pearl", "Eclipse"]
const NOTE := ["Travel with the changing sky", "Shooting stars and silver dust", "Fire trails and copper sparks", "Drifting petals and jade light", "Gold leaf and amber sunbeams", "Rising bubbles and sea glass", "Orbiting stars and violet fire"]
const SCENE := [0, 2, 1, 3, 4, 6, 5]
const LIGHT := [Color("ffdb94"), Color("a2e9ff"), Color("ffac79"), Color("8ff4ce"), Color("ffe37d"), Color("82fcfa"), Color("e6a9ff")]
const STONE := [Color("17344d"), Color("192f5f"), Color("492536"), Color("103b39"), Color("3d2b29"), Color("0d4157"), Color("352253")]
const SKY := preload("res://assets/art/horizon.png")
const DUSK := preload("res://assets/art/dusk.png")
const MIRAGE := preload("res://assets/art/mirage.png")


static func scene(level: int, chosen: int) -> int:
	if chosen != 0:
		return SCENE[chosen]
	if level <= 0:
		return 0
	# Tour all seven paintings with no repeat on chapter boundaries.
	return [1,3,4,2,5,6,0][posmod(level-1+2*((level-1)/7),7)]


static func texture(id: int) -> Texture2D:
	return SKY if id == 0 else (DUSK if id < 4 else MIRAGE)


static func crop(id: int, size: Vector2, focus := 0.5) -> Rect2:
	var r := Rect2(Vector2.ZERO, SKY.get_size()) if id == 0 else Rect2(512*((id-1)%3)+3,1,506,1022)
	var extent := size / maxf(size.x/r.size.x,size.y/r.size.y)
	return Rect2(r.position+(r.size-extent)*Vector2(0.5,focus),extent)
