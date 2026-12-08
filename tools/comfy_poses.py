# -*- coding: utf-8 -*-
"""Production des POSES du joueur Jacques via ComfyUI API (img2img depuis la reference).

Reference figee : captures/jacques_refs/ref_A_seed42001.png (seed 42001).
Workflow identique au T2I valide (voir docs/PROMPTS-SPRITES-JOUEUR.md §3 bis)
+ LoadImage -> VAEEncode -> KSampler denoise variable selon la pose.

Usage : python tools/comfy_poses.py [dossier_sortie] [poses_a_filtrer,...]
"""
import json, os, sys, time, uuid, urllib.request

BASE = "http://127.0.0.1:8188"
REF = r"C:\Users\FlowUP\Desktop\ia\mes-jeux\captures\jacques_refs\ref_A_seed42001.png"

SUFFIXE = ("same character design, strict side view facing right, full body, "
"hand-painted illustration, clean dark outline, soft top-right rim light, "
"muted dawn palette (deep greens, warm amber highlights), "
"plain flat light-gray background, no text, no watermark, no scenery")

NEG = ("photo, photorealistic, 3D render, pixel art, grain, noise, texture paper, "
"background, scenery, floor, shadow on ground, text, watermark, "
"multiple characters, extra limbs, deformed hands, blurry")

# (nom_fichier, descripteur_pose, denoise, seed)
POSES = [
    ("pose_idle",   "standing relaxed idle pose, weight on both feet, calm alert expression, scarf gently swaying in the wind", 0.35, 501),
    ("pose_run1",   "running cycle contact frame, front heel striking the ground, back leg extended, leaning forward, determined expression, cape and scarf streaming behind", 0.50, 502),
    ("pose_run2",   "running cycle passing frame, one leg lifted under the body, arms pumping, forward lean, cape and scarf streaming behind", 0.50, 503),
    ("pose_run3",   "running cycle push-off frame, back leg pushing strongly, front knee rising high, forward lean, cape and scarf streaming behind", 0.50, 504),
    ("pose_jump",   "jumping pose, knees tucked up, arms raised, ascending dynamically, joyful determined expression, cape and scarf lifted upward", 0.55, 505),
    ("pose_fall",   "falling pose, limbs loose and spread, hair and scarf lifted up above the head, wide eyes, cape fluttering upward", 0.55, 506),
    ("pose_dash",   "horizontal dash pose, body stretched forward almost parallel to the ground, one arm leading, cape and scarf stretched horizontally behind, dynamic motion", 0.55, 507),
    ("pose_hurt",   "hurt recoil pose, head thrown back, arms flailing, pained expression, scarf whipping around", 0.65, 508),
    ("pose_land",   "landing crouch pose, knees deeply bent, body compressed low, one hand touching the ground, dust-ready stance, scarf falling forward", 0.55, 509),
]


def upload_image(path):
    boundary = uuid.uuid4().hex
    fname = os.path.basename(path)
    with open(path, "rb") as f:
        data = f.read()
    body = (f"--{boundary}\r\nContent-Disposition: form-data; name=\"image\"; "
            f"filename=\"{fname}\"\r\nContent-Type: image/png\r\n\r\n").encode() + data + \
           f"\r\n--{boundary}--\r\n".encode()
    req = urllib.request.Request(BASE + "/upload/image", data=body,
                                 headers={"Content-Type": f"multipart/form-data; boundary={boundary}"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read())["name"]


def build_img2img(remote_name, prompt_pos, denoise, seed, prefix):
    return {
        "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "chatrlabs_qwen_image21_step90000_bf16.safetensors", "weight_dtype": "default"}},
        "2": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen3vl_8b_int8_convrot.safetensors", "type": "qwen_image", "device": "default"}},
        "3": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["1", 0], "shift": 3.0, "sampling": "flow"}},
        "9": {"class_type": "VAELoader", "inputs": {"vae_name": "qwen_image_2.1_vae_bf16.safetensors"}},
        "10": {"class_type": "LoadImage", "inputs": {"image": remote_name, "upload": "image"}},
        "11": {"class_type": "VAEEncode", "inputs": {"pixels": ["10", 0], "vae": ["9", 0]}},
        "5": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 0], "text": prompt_pos + ", " + SUFFIXE}},
        "6": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["2", 0], "text": NEG}},
        "8": {"class_type": "KSampler", "inputs": {"model": ["3", 0], "positive": ["5", 0], "negative": ["6", 0],
              "latent_image": ["11", 0], "seed": seed, "steps": 30, "cfg": 2.6,
              "sampler_name": "dpmpp_2m", "scheduler": "simple", "denoise": denoise}},
        "12": {"class_type": "VAEDecode", "inputs": {"samples": ["8", 0], "vae": ["9", 0]}},
        "13": {"class_type": "SaveImage", "inputs": {"images": ["12", 0], "filename_prefix": prefix}},
    }


def post(wf):
    req = urllib.request.Request(BASE + "/prompt", data=json.dumps({"prompt": wf}).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read())


def wait_history(pid, timeout_s=1200):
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
    import urllib.parse
    q = urllib.parse.urlencode({"filename": img["filename"], "subfolder": img.get("subfolder", ""),
                                "type": img.get("type", "output")})
    dest = os.path.join(outdir, img["filename"])
    with urllib.request.urlopen(BASE + "/view?" + q, timeout=60) as r:
        data = r.read()
    with open(dest, "wb") as f:
        f.write(data)
    return dest


if __name__ == "__main__":
    outdir = sys.argv[1] if len(sys.argv) > 1 else r"C:\Users\FlowUP\.lmstudio\scratchpads\u0\jacques_poses"
    filtre = sys.argv[2].split(",") if len(sys.argv) > 2 else None
    os.makedirs(outdir, exist_ok=True)
    # La reference est copiee a la main dans ComfyUI-Shared/input/jacques_ref.png
    # (= captures/jacques_refs/ref_A_seed42001.png = jacques_test_00001)
    remote = os.environ.get("JACQUES_REF", "jacques_ref.png")
    print("reference:", remote)
    todo = [p for p in POSES if (filtre is None or p[0] in filtre)]
    pids = []
    for nom, desc, denoise, seed in todo:
        wf = build_img2img(remote, desc, denoise, seed, nom)
        r = post(wf)
        if "error" in r:
            print("ERREUR", nom, ":", json.dumps(r["error"], ensure_ascii=False)[:600])
            continue
        pids.append((nom, r["prompt_id"]))
        print("envoye", nom)
    for nom, pid in pids:
        res = wait_history(pid)
        if res is None:
            print("TIMEOUT", nom)
            continue
        etat = res.get("status", {}).get("status_str")
        if etat != "success":
            print("ECHEC", nom, json.dumps(res.get("status", {}), ensure_ascii=False)[:400])
            continue
        for o in res.get("outputs", {}).values():
            for img in o.get("images", []):
                print("OK", nom, "->", download(img, outdir))
    print("FINI")