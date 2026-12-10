# -*- coding: utf-8 -*-
"""
Génération décors Éveil via ComfyUI — workflow « qwen text to img » de
l'utilisateur (Qwen Image 2.1 : UNet chatrlabs_qwen_image21_step90000,
CLIP qwen3vl_8b type qwen_image, VAE qwen_image_2.1, ModelSamplingAuraFlow
shift 3, KSampler er_sde/simple 35 steps cfg 5 — repris tels quels depuis
tools/comfy/wf_qwen_t2i.json).

Usage :
  python tools/comfy/gen_decor.py --nom tuile_roche --w 2048 --h 2048 --prompt "..."
  python tools/comfy/gen_decor.py --nom ciel_aube --w 2048 --h 1152 --prompt "..." [--dry]

Sortie : ComfyUI-Shared/output/escalade_decor/<nom>_00001_.png
Règle d'arrêt (utilisateur) : en cas d'erreur / bruit / dérive → S'ARRÊTER.
"""
import argparse
import json
import random
import sys
import time
import urllib.request

COMFY = "http://127.0.0.1:8188"

# Prompt négatif : §3 de prompts-da.md (réutilisable) + négatif du workflow user.
NEGATIF = (
    "photorealistic, 3D render, generic fantasy art, muddy colors, "
    "unreadable silhouettes, excessive bloom, overexposed lighting, "
    "cluttered composition, random details, flat backgrounds, "
    "poorly defined platforms, excessive particle effects, UI covering "
    "the screen, copied characters, copied environments, recognizable "
    "copyrighted designs, logos, text, watermark, low contrast gameplay "
    "elements, low quality, bad anatomy, extra limbs, missing limbs, "
    "photographic grain"
)


def build_graph(prompt: str, seed: int, w: int, h: int, prefix: str) -> dict:
    return {
        "62": {"class_type": "CLIPLoader", "inputs": {
            "clip_name": "qwen3vl_8b_int8_convrot.safetensors",
            "type": "qwen_image", "device": "default"}},
        "63": {"class_type": "VAELoader", "inputs": {
            "vae_name": "qwen_image_2.1_vae_bf16.safetensors"}},
        "66": {"class_type": "UNETLoader", "inputs": {
            "unet_name": "chatrlabs_qwen_image21_step90000_bf16.safetensors",
            "weight_dtype": "default"}},
        "69": {"class_type": "ModelSamplingAuraFlow", "inputs": {
            "model": ["66", 0], "shift": 3, "sampling": "flow"}},
        "67": {"class_type": "CLIPTextEncode", "inputs": {
            "clip": ["62", 0], "text": prompt}},
        "71": {"class_type": "CLIPTextEncode", "inputs": {
            "clip": ["62", 0], "text": NEGATIF}},
        "68": {"class_type": "EmptySD3LatentImage", "inputs": {
            "width": w, "height": h, "batch_size": 1}},
        "70": {"class_type": "KSampler", "inputs": {
            "model": ["69", 0], "positive": ["67", 0], "negative": ["71", 0],
            "latent_image": ["68", 0], "seed": seed, "steps": 35, "cfg": 5,
            "sampler_name": "er_sde", "scheduler": "simple", "denoise": 1.0}},
        "65": {"class_type": "VAEDecode", "inputs": {"samples": ["70", 0], "vae": ["63", 0]}},
        "9": {"class_type": "SaveImage", "inputs": {
            "images": ["65", 0], "filename_prefix": prefix}},
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--nom", required=True)
    ap.add_argument("--prompt", required=True)
    ap.add_argument("--w", type=int, default=2048)
    ap.add_argument("--h", type=int, default=2048)
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--dry", action="store_true")
    args = ap.parse_args()

    seed = args.seed if args.seed else random.randrange(1, 2**52)
    graph = build_graph(args.prompt, seed, args.w, args.h, f"escalade_decor/{args.nom}")
    if args.dry:
        print(json.dumps(graph, indent=1, ensure_ascii=False))
        return

    req = urllib.request.Request(
        f"{COMFY}/prompt",
        data=json.dumps({"prompt": graph, "client_id": "bionic-escalade"}).encode("utf-8"),
        headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            pid = json.loads(resp.read().decode("utf-8")).get("prompt_id")
    except urllib.error.HTTPError as e:
        print("ERREUR /prompt HTTP", e.code)
        print(e.read().decode("utf-8", "replace")[:4000])
        sys.exit(3)
    if not pid:
        print("Réponse inattendue")
        sys.exit(6)
    print(f"« {args.nom} » en file : {pid} (seed {seed})")

    t0 = time.time()
    while time.time() - t0 < 3600:
        time.sleep(10)
        try:
            with urllib.request.urlopen(f"{COMFY}/history/{pid}", timeout=30) as r:
                hist = json.loads(r.read().decode("utf-8"))
        except Exception:
            print("Serveur injoignable — règle d'arrêt : vérifier ComfyUI.")
            sys.exit(8)
        if pid in hist:
            h = hist[pid]
            st = h.get("status", {})
            if st.get("status_str") == "error":
                print("ERREUR execution :", json.dumps(st)[:2000])
                sys.exit(4)
            outs = [(i.get("subfolder", ""), i.get("filename"))
                    for n in h.get("outputs", {}).values() for i in n.get("images", [])]
            print("Produit :", outs)
            if not outs:
                sys.exit(7)
            return
    print("TIMEOUT")
    sys.exit(5)


if __name__ == "__main__":
    main()