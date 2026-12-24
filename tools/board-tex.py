#!/usr/bin/env python3
"""Generate Dungeon Swipe board backgrounds (bg/board-<art>.png) through a local ComfyUI (SDXL).

The board image is drawn behind the grid with background-size: cover and darkened by --floorDim,
so it is one top-down picture, not a repeating tile. Output is 256x256 PNG like the other boards.

Usage: python3 tools/board-tex.py <art> [seed-offset ...]
  With several offsets it writes bg/board-<art>-<offset>.png variants to pick from;
  with one (or none) it writes bg/board-<art>.png directly.
Env: COMFY (default http://127.0.0.1:8188), DS_RAW (raw 1024px renders, default /tmp/dswipe-raw).
"""
import json, os, subprocess, sys, time, urllib.parse, urllib.request

COMFY = os.environ.get("COMFY", "http://127.0.0.1:8188")
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "bg")
RAW = os.environ.get("DS_RAW", "/tmp/dswipe-raw")

STYLE = ("{scene}, flat top-down orthographic view looking straight down, game board background texture, "
         "stylized hand-painted 2d mobile game art, soft even lighting, low contrast, evenly filled to every edge, no focal point")
NEG = ("text, letters, watermark, logo, border, frame, grid, ui, perspective, horizon, sky, characters, people, fish, creatures, "
       "photo, photorealistic, blurry, vignette, dark corners, cobblestones, bricks, stone tiles")

BOARDS = {
    3: "a shallow tropical seabed seen through clear turquoise water, rippling caustic light patterns, soft white sand, "
       "scattered small pink and orange coral clusters, purple sea fans, sea shells and green seaweed along the edges, teal and aqua tones",
}


PICKED = {3: 11}   # seed offsets of hand-picked variants, used when no offset is given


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
        "7": {"class_type": "SaveImage", "inputs": {"images": ["6", 0], "filename_prefix": prefix}},
    }


def generate(art, offset, dst):
    seed = 777000 + art * 7919 + offset
    pid = post("/prompt", {"prompt": workflow(STYLE.format(scene=BOARDS[art]), seed, f"dungeonswipe/board-{art}")})["prompt_id"]
    while True:
        hist = json.loads(get(f"/history/{pid}"))
        if pid in hist:
            entry = hist[pid]
            if entry.get("status", {}).get("status_str") == "error":
                raise RuntimeError(f"board-{art}: ComfyUI error {entry['status']}")
            img = entry["outputs"]["7"]["images"][0]
            break
        time.sleep(2)
    q = urllib.parse.urlencode({"filename": img["filename"], "subfolder": img["subfolder"], "type": img["type"]})
    raw = os.path.join(RAW, f"board-{art}-{offset}.png")
    with open(raw, "wb") as f:
        f.write(get(f"/view?{q}"))
    subprocess.run(["sips", "-z", "256", "256", raw, "--out", dst], check=True, capture_output=True)


def main():
    os.makedirs(RAW, exist_ok=True)
    art = int(sys.argv[1])
    offsets = [int(o) for o in sys.argv[2:]] or [PICKED.get(art, 0)]
    for o in offsets:
        dst = os.path.join(OUT, f"board-{art}.png" if len(offsets) == 1 else f"board-{art}-{o}.png")
        t = time.time()
        generate(art, o, dst)
        print(f"{os.path.basename(dst)}: {time.time() - t:.0f}s", flush=True)


if __name__ == "__main__":
    main()
