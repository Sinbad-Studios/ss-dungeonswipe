#!/usr/bin/env python3
"""Generate the gear chest icons (icons/chest-<id>.webp closed, icons/chest-<id>-open.webp open) through a local ComfyUI.

Usage: python3 tools/chest-icons.py            write the picked icons
       python3 tools/chest-icons.py --try 0 1  render candidates 0 and 1 of everything to $DS_RAW, for picking
Needs ComfyUI at $COMFY (default http://127.0.0.1:8188) with Ming Image 0.2 (design) and the BiRefNet RMBG node.
Closed and open share a seed and a description, so they come out as the same chest.
"""
import json, os, subprocess, sys, time, urllib.parse, urllib.request

COMFY = os.environ.get("COMFY", "http://127.0.0.1:8188")
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "icons")
RAW = os.environ.get("DS_RAW", "/tmp/dswipe-raw")
SIZE = 768

STYLE = ("Hand-painted cartoon mobile game art, chunky rounded shapes, thin dark brown outline, soft painted shading with "
         "bright highlights, visible hand-painted texture, warm rich saturated colours. A single game item icon: ")
ONE = (" Seen from the front and slightly above, turned a little to the left. One object only, whole object visible, centered, fills 80% of the "
       "frame, readable at tiny size, on a plain flat pure white background. No text, no frame, no ground shadow, no coins.")
CHESTS = {
    "common": "a small chunky wooden treasure chest with a rounded lid, warm brown planks with carved wood grain, wide worn iron bands with round rivets and one big golden lock plate on the front",
    "rare": "a small chunky treasure chest with a rounded lid, rich sapphire blue enamel panels, wide polished gold bands and corner caps with round rivets and one big golden lock plate with a blue gem on the front",
}
STATES = {"": ", the lid firmly closed.", "-open": ", the lid wide open and tilted back, the inside empty and glowing with warm golden light."}
PICKED = {"common": 0, "rare": 0}   # candidate numbers of the art in the game


def post(path, body):
    req = urllib.request.Request(COMFY + path, data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req).read())


def get(path):
    return urllib.request.urlopen(COMFY + path).read()


def workflow(text, seed, prefix):
    return {
        "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "ming_image_0.2_design_bf16.safetensors", "weight_dtype": "default"}},
        "2": {"class_type": "ModelSamplingFlux", "inputs": {"model": ["1", 0], "max_shift": 1.15, "base_shift": 0.5, "width": SIZE, "height": SIZE}},
        "3": {"class_type": "CLIPLoader", "inputs": {"clip_name": "ming_image_0.2_ling_mini_2.0_int8_convrot.safetensors", "type": "qwen_image", "device": "default"}},
        "4": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["3", 0], "text": text}},
        "5": {"class_type": "VAELoader", "inputs": {"vae_name": "ming_image_vae_bf16.safetensors"}},
        "6": {"class_type": "BasicScheduler", "inputs": {"model": ["2", 0], "scheduler": "simple", "steps": 12, "denoise": 1.0}},
        "7": {"class_type": "KSamplerSelect", "inputs": {"sampler_name": "euler"}},
        "8": {"class_type": "RandomNoise", "inputs": {"noise_seed": seed}},
        "9": {"class_type": "BasicGuider", "inputs": {"model": ["2", 0], "conditioning": ["4", 0]}},
        "10": {"class_type": "EmptyLatentImage", "inputs": {"width": SIZE, "height": SIZE, "batch_size": 1}},
        "11": {"class_type": "SamplerCustomAdvanced", "inputs": {"noise": ["8", 0], "guider": ["9", 0], "sampler": ["7", 0], "sigmas": ["6", 0], "latent_image": ["10", 0]}},
        "12": {"class_type": "VAEDecode", "inputs": {"samples": ["11", 0], "vae": ["5", 0]}},
        "13": {"class_type": "SplitImageWithAlpha", "inputs": {"image": ["12", 0]}},
        "14": {"class_type": "BiRefNetRMBG", "inputs": {"image": ["13", 0], "model": "BiRefNet_toonout", "sensitivity": 1.0, "mask_blur": 0, "mask_offset": 0,
               "invert_output": False, "refine_foreground": True, "background": "Alpha", "background_color": "#222222"}},
        "15": {"class_type": "SaveImage", "inputs": {"images": ["14", 0], "filename_prefix": prefix}},
    }


def render(items):
    jobs = []
    for cid, n in items:
        for state, how in STATES.items():
            name = f"chest-{cid}{state}-{n}"
            jobs.append((cid + state, name, post("/prompt", {"prompt": workflow(STYLE + CHESTS[cid] + how + ONE, 4107 + n * 101, f"dungeonswipe/{name}")})["prompt_id"]))
    t = time.time()
    for key, name, pid in jobs:
        while pid not in (hist := json.loads(get(f"/history/{pid}"))):
            time.sleep(1)
        if hist[pid]["status"]["status_str"] == "error":
            raise RuntimeError(f"{name}: {hist[pid]['status']}")
        img = hist[pid]["outputs"]["15"]["images"][0]
        raw = os.path.join(RAW, f"{name}.png")
        with open(raw, "wb") as f:
            f.write(get("/view?" + urllib.parse.urlencode({k: img[k] for k in ("filename", "subfolder", "type")})))
        print(raw, f"{time.time() - t:.0f}s", flush=True)
        yield key, raw


def main():
    os.makedirs(RAW, exist_ok=True)
    if sys.argv[1:2] == ["--try"]:
        list(render([(c, int(n)) for n in sys.argv[2:] for c in CHESTS]))
        return
    for key, raw in render(list(PICKED.items())):
        subprocess.run(["cwebp", "-quiet", "-q", "88", "-alpha_q", "100", "-resize", "256", "256", raw, "-o", os.path.join(OUT, f"chest-{key}.webp")], check=True)


if __name__ == "__main__":
    main()
