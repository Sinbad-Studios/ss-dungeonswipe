#!/usr/bin/env python3
"""Generate Dungeon Swipe world scene art (chapter-card dioramas) through a local ComfyUI.

Usage: python3 tools/world-scenes.py [art ...]
  art: world art ids 0-9 (WORLDS[n].art in index.html). With none, generates every missing scene.
Needs ComfyUI at $COMFY (default http://127.0.0.1:8188) with sd_xl_base_1.0 and the BiRefNet RMBG node.
Raw 1024px renders go to $DS_RAW (default /tmp/dswipe-raw); final 512px transparent webp go to icons/world-<art>.webp.
Seeds are fixed per art id; set DS_SEED_OFFSET to reroll a weak result.
"""
import json, os, subprocess, sys, time, urllib.request, urllib.parse

COMFY = os.environ.get("COMFY", "http://127.0.0.1:8188")
GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(GAME, "icons")
RAW = os.environ.get("DS_RAW", "/tmp/dswipe-raw")

STYLE = ("miniature diorama of {scene}, built on a small square floating stone slab base, isometric three-quarter view, "
         "cute stylized hand-painted 2d mobile game illustration, chapter select art, soft warm lighting, bold readable shapes, "
         "vibrant saturated colors, clean edges, centered, single object, plain pure white background")
NEG = ("text, letters, words, numbers, watermark, signature, logo, characters, people, person, monsters, creatures, animals, "
       "frame, border, ui, photo, photorealistic, realistic, cropped, cut off, multiple objects, duplicate, blurry, noisy, "
       "dark muddy colors, gradient background, scenery background, landscape horizon")

SCENES = {
    0: "a torchlit stone dungeon archway with an iron portcullis, hanging chains, two glowing wall torches, mossy grey bricks",
    1: "an icy crypt entrance with frost covered stone pillars, a sealed tomb door, sharp blue ice crystals, pale blue glow",
    2: "a volcanic dwarven forge with a big iron anvil, glowing lava channels, a stone furnace, orange ember sparks",
    3: "sunken underwater ruins, a broken stone archway with a trident carving, pink coral, a giant purple clam, a starfish, teal water glow",
    4: "a murky swamp islet with giant spotted mushrooms, a crooked dead tree, green bubbling bog water, drifting green mist",
    5: "a wide square paved brass plaza tile with a small stout clockwork tower in the middle, a round clock face on the tower, big golden gears half sunk into the floor, copper steam pipes along the edges puffing little steam clouds",
    6: "a tiny garden world with giant flowers and tall grass blades, a huge dew drop, a ladybug sized wooden door in a flower stem",
    7: "a wide square rocky clifftop tile with windswept grass, a short round grey stone watchtower with a pointed blue roof in the middle, a metal lightning rod on top with a yellow lightning bolt striking it, a small dark storm cloud hovering just above, a few puddles",
    8: "a magical library floor tile of purple flagstones with a glowing rune circle, a tall wooden bookcase full of books on the back corner, three levitating open spellbooks floating in mid air above the tile, glowing magic sparkles, a lit candle",
    9: "a dark obsidian throne on a cracked slab, glowing purple void rifts, floating rocks, tiny stars and cosmic dust",
}


PICKED = {8: 303}   # seed offsets of hand-picked rerolls, so a full regenerate reproduces them


def post(path, body):
    req = urllib.request.Request(COMFY + path, data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req).read())


def get(path):
    return urllib.request.urlopen(COMFY + path).read()


def workflow(prompt, seed, prefix):
    return {
        "1": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": "sd_xl_base_1.0.safetensors"}},
        "2": {"class_type": "CLIPTextEncode", "inputs": {"text": prompt, "clip": ["1", 1]}},
        "3": {"class_type": "CLIPTextEncode", "inputs": {"text": NEG, "clip": ["1", 1]}},
        "4": {"class_type": "EmptyLatentImage", "inputs": {"width": 1024, "height": 1024, "batch_size": 1}},
        "5": {"class_type": "KSampler", "inputs": {"model": ["1", 0], "positive": ["2", 0], "negative": ["3", 0],
              "latent_image": ["4", 0], "seed": seed, "steps": 28, "cfg": 7.0,
              "sampler_name": "dpmpp_2m", "scheduler": "karras", "denoise": 1.0}},
        "6": {"class_type": "VAEDecode", "inputs": {"samples": ["5", 0], "vae": ["1", 2]}},
        "7": {"class_type": "BiRefNetRMBG", "inputs": {"image": ["6", 0], "model": "BiRefNet_toonout",
              "sensitivity": 1.0, "mask_blur": 0, "mask_offset": 0, "invert_output": False,
              "refine_foreground": True, "background": "Alpha", "background_color": "#222222"}},
        "8": {"class_type": "SaveImage", "inputs": {"images": ["7", 0], "filename_prefix": prefix}},
    }


def generate(art):
    name = f"world-{art}"
    seed = 424242 + art * 7919 + int(os.environ.get("DS_SEED_OFFSET", PICKED.get(art, 0)))
    prompt = STYLE.format(scene=SCENES[art])
    pid = post("/prompt", {"prompt": workflow(prompt, seed, f"dungeonswipe/{name}")})["prompt_id"]
    while True:
        hist = json.loads(get(f"/history/{pid}"))
        if pid in hist:
            entry = hist[pid]
            if entry.get("status", {}).get("status_str") == "error":
                raise RuntimeError(f"{name}: ComfyUI error {entry['status']}")
            img = entry["outputs"]["8"]["images"][0]
            break
        time.sleep(2)
    q = urllib.parse.urlencode({"filename": img["filename"], "subfolder": img["subfolder"], "type": img["type"]})
    raw = os.path.join(RAW, f"{name}.png")
    with open(raw, "wb") as f:
        f.write(get(f"/view?{q}"))
    dst = os.path.join(OUT, f"{name}.webp")
    subprocess.run(["cwebp", "-quiet", "-q", "86", "-alpha_q", "100", "-resize", "512", "512", raw, "-o", dst], check=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(RAW, exist_ok=True)
    only = [int(a) for a in sys.argv[1:]]
    for art in sorted(SCENES):
        if only and art not in only:
            continue
        if not only and os.path.exists(os.path.join(OUT, f"world-{art}.webp")):
            continue
        t = time.time()
        generate(art)
        print(f"world-{art}: {time.time() - t:.0f}s", flush=True)


if __name__ == "__main__":
    main()
