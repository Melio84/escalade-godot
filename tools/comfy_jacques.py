# -*- coding: utf-8 -*-
"""Driver ComfyUI API — variantes de reference de Jacques (sprites joueur)."""
import json, os, sys, time, urllib.request

BASE = "http://127.0.0.1:8188"

POS = ("2D game character illustration, young Jacques, 15-year-old boy climber, "
"slight and wiry build, realistic 1:5 head-to-body ratio, small and nimble, "
"wearing a short moss-green cape with hood, dark trousers, coiled climbing rope at the belt, "
"flowing red-orange scarf in the wind, messy chestnut brown hair, fair skin, "
"strict side view facing right, neutral standing pose, full body, "
"hand-painted illustration, clean dark outline, soft top-right rim light, "
"muted dawn palette (deep greens, warm amber highlights), readable silhouette at small size, "
"plain flat light-gray background, no text, no watermark, no scenery")

NEG = ("photo, photorealistic, 3D render, pixel art, grain, noise, texture paper, "
"background, scenery, floor, shadow on ground, text, watermark, "
"multiple characters, extra limbs, deformed hands, blurry")


def build_workflow(seed):
    return {
        "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "qwen_image_2.1_int8_convrot.safetensors", "weight_dtype": "default"}},
        "2": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen3.5_9b_qwen_image_2.1_pe_t2i.int8_convrot.safetensors", "type": "qwen_image", "device": "default"}},
        "3": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["1", 0], "shift": 3.1}},
        "4": {"class_type": "VAELoader", "inputs": {"vae_name": "qwen_image_2.1_vae_bf16.safetensors"}},
        "5": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 0], "text": POS}},
        "6": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 0], "text": NEG}},
        "7": {"class_type": "EmptySD3LatentImage", "inputs": {"width": 1024, "height": 1024, "batch_size": 1}},
        "8": {"class_type": "KSampler", "inputs": {"model": ["3", 0], "positive": ["5", 0], "negative": ["6", 0],
              "latent_image": ["7", 0], "seed": seed, "steps": 40, "cfg": 4.0,
              "sampler_name": "euler", "scheduler": "simple", "denoise": 1.0}},
        "9": {"class_type": "VAEDecode", "inputs": {"samples": ["8", 0], "vae": ["4", 0]}},
        "10": {"class_type": "SaveImage", "inputs": {"images": ["9", 0], "filename_prefix": "jacques_ref"}},
    }


def post_prompt(wf):
    req = urllib.request.Request(BASE + "/prompt", data=json.dumps({"prompt": wf}).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read())


def wait_history(pid, timeout_s):
    t0 = time.time()
    while time.time() - t0 < timeout_s:
        try:
            with urllib.request.urlopen(BASE + "/history/" + pid, timeout=15) as r:
                h = json.loads(r.read())
            if pid in h:
                return h[pid]
        except Exception:
            pass
        time.sleep(5)
    return None


def download(img, outdir):
    q = urllib.parse.urlencode({"filename": img["filename"], "subfolder": img.get("subfolder", ""),
                                "type": img.get("type", "output")})
    dest = os.path.join(outdir, img["filename"])
    with urllib.request.urlopen(BASE + "/view?" + q, timeout=60) as r:
        data = r.read()
    with open(dest, "wb") as f:
        f.write(data)
    return dest


if __name__ == "__main__":
    import urllib.parse
    outdir = sys.argv[1] if len(sys.argv) > 1 else r"C:\Users\FlowUP\.lmstudio\scratchpads\u0\jacques"
    seeds = [int(s) for s in sys.argv[2].split(",")] if len(sys.argv) > 2 else [101]
    os.makedirs(outdir, exist_ok=True)
    pids = []
    for s in seeds:
        r = post_prompt(build_workflow(s))
        if "error" in r:
            print("ERREUR envoi:", json.dumps(r["error"])[:800])
            sys.exit(1)
        pids.append((s, r["prompt_id"]))
        print("envoye seed", s, "->", r["prompt_id"])
    for s, pid in pids:
        res = wait_history(pid, 1200)
        if res is None:
            print("TIMEOUT seed", s)
            continue
        st = res.get("status", {}).get("status_str", "?")
        msgs = res.get("status", {}).get("messages", [])
        if st != "success":
            print("ECHEC seed", s, st, json.dumps(msgs)[:1500])
            continue
        for node, o in res.get("outputs", {}).items():
            for img in o.get("images", []):
                p = download(img, outdir)
                print("OK seed", s, "->", p)
    print("FINI")