class_name Rng
## Bit-exact ports of the web build's seeded RNG (FNV-1a seed hash + mulberry32), so a seed such as
## "daily-2026-12-22" deals the same boards on web and mobile. JS works in 32-bit ints; GDScript ints
## are 64-bit, so every step is wrapped back to signed 32 bits.

const U32 := 0xFFFFFFFF

static func i32(x: int) -> int:
	x = x & U32
	return x - 0x100000000 if x >= 0x80000000 else x

static func u32(x: int) -> int:
	return x & U32

static func imul(a: int, b: int) -> int:
	return i32(i32(a) * i32(b))

## hashSeed(s): FNV-1a over UTF-16 code units, as JS charCodeAt(0) of each code point
static func hash_seed(s: String) -> int:
	var h := 2166136261
	for i in s.length():
		var c := s.unicode_at(i)
		if c > 0xFFFF: c = 0xD800 + ((c - 0x10000) >> 10)   # JS charCodeAt(0) of an astral char = high surrogate
		h = i32(h ^ c)
		h = imul(h, 16777619)
	return i32(h)

## one mulberry32 step: returns [new_state, value in 0..1)
static func next(state: int) -> Array:
	state = i32(state + 0x6D2B79F5)
	var t := state
	t = imul(t ^ (u32(t) >> 15), t | 1)
	t = i32(t ^ i32(t + imul(t ^ (u32(t) >> 7), t | 61)))
	return [state, float(u32(t ^ (u32(t) >> 14))) / 4294967296.0]
