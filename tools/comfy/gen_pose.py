# -*- coding: utf-8 -*-
"""
Génération de poses Jacques via ComfyUI (workflow « image to image with prompt »,
MiniMax H3 img2img + Prompt Enhancer Qwen3.5).

Rejoue le graphe de l'utilisateur via l'API HTTP locale (127.0.0.1:8188),
avec les réglages visibles sur ses captures du 2026-12-10 :
  - KSampler : steps 11, cfg 1.8, euler, simple, denoise 1.00, seed randomisée
  - Resize « scale total pixels » : 8 MP (réglage live de l'utilisateur)
  - Prompt Enhancer activé (le prompt passé est une instruction courte ;
    il est enrichi automatiquement par Qwen3.5 9B)

Usage :
  python tools/comfy/gen_pose.py --pose runA_contact --prompt "..." [--dry]
  python tools/comfy/gen_pose.py --list   # affiche le graphe API construit

Sortie : fichier PNG dans ComfyUI-Shared/output/jacques_poses/<prefix>_00001_.png
Règle d'arrêt (utilisateur) : en cas d'erreur / bruit / dérive, S'ARRÊTER.
"""
import argparse
import json
import random
import subprocess
import sys
import time
import urllib.request

COMFY = "http://127.0.0.1:8188"
ANCHOR_SRC = r"C:/Users/FlowUP/AppData/Local/Comfy-Desktop/ComfyUI-Shared/output/jacques_idle test_00001_.png"
ANCHOR_NAME = "jacques_anchor_idle.png"
OUT_DIR = r"C:/Users/FlowUP/AppData/Local/Comfy-Desktop/ComfyUI-Shared/output"

# Textes système/tâche du Prompt Enhancer : repris tels quels depuis le
# workflow sauvegardé de l'utilisateur (nodes 36 et 39 de wf_img2img.json).
_wf = json.load(open(r"C:/Users/FlowUP/Desktop/ia/mes-jeux/escalade-godot/tools/comfy/wf_img2img.json", encoding="utf-8"))
_BY_ID = {n["id"]: n for n in _wf["nodes"]}
SYSTEM_PROMPT = _BY_ID[36]["widgets_values"][0]
TASK_PROMPT = _BY_ID[39]["widgets_values"][0]


def build_graph(user_prompt: str, seed: int, filename_prefix: str,
                megapixels: float = 8, enable_pe: bool = True) -> dict:
    return {
        "29": {"class_type": "UNETLoader", "inputs": {
            "unet_name": "minimax_h3_image_pruned_int8_convrot.safetensors",
            "weight_dtype": "default"}},
        "30": {"class_type": "CLIPLoader", "inputs": {
            "clip_name": "qwen3vl_32b_minimax_h3_int8_convrot.safetensors",
            "type": "minimax", "device": "default"}},
        "31": {"class_type": "VAELoader", "inputs": {
            "vae_name": "minimax_h3_image_vae_fp16.safetensors"}},
        "35": {"class_type": "CLIPLoader", "inputs": {
            "clip_name": "qwen3.5_9b_w4a8_gptq.safetensors",
            "type": "minimax", "device": "default"}},
        "36": {"class_type": "PrimitiveStringMultiline", "inputs": {"value": SYSTEM_PROMPT}},
        "39": {"class_type": "PrimitiveStringMultiline", "inputs": {"value": TASK_PROMPT}},
        "43": {"class_type": "PrimitiveStringMultiline", "inputs": {"value": user_prompt}},
        "61": {"class_type": "PrimitiveBoolean", "inputs": {"value": enable_pe}},
        "45": {"class_type": "LoadImage", "inputs": {"image": ANCHOR_NAME}},
        "56": {"class_type": "ResizeImageMaskNode", "inputs": {
            "input": ["45", 0], "resize_type": "scale total pixels",
            "resize_type.megapixels": megapixels, "scale_method": "area"}},
        "48": {"class_type": "ResizeImageMaskNode", "inputs": {
            "input": ["56", 0], "resize_type": "scale to multiple",
            "resize_type.multiple": 32, "scale_method": "area"}},
        "50": {"class_type": "GetImageSize", "inputs": {"image": ["48", 0]}},
        "40": {"class_type": "StringReplace", "inputs": {
            "string": ["39", 0], "find": "{input text}", "replace": ["43", 0]}},
        "34": {"class_type": "TextGenerateV2", "inputs": {
            "clip": ["35", 0], "prompt": ["40", 0], "system_prompt": ["36", 0],
            "images.image1": ["48", 0],
            "max_length": 8196, "sampling_mode": "on",
            "sampling_mode.temperature": 1.0, "sampling_mode.top_k": 20,
            "sampling_mode.top_p": 0.95, "sampling_mode.min_p": 0.0,
            "sampling_mode.repetition_penalty": 1.0,
            "sampling_mode.presence_penalty": 0.0, "sampling_mode.seed": 0,
            "thinking": True, "use_default_template": True, "mtp": "auto"}},
        "44": {"class_type": "JsonExtractString", "inputs": {
            "json_string": ["34", 0], "key": "expanded_caption"}},
        "41": {"class_type": "ComfySwitchNode", "inputs": {
            "switch": ["61", 0], "on_false": ["43", 0], "on_true": ["44", 0]}},
        "37": {"class_type": "PreviewAny", "inputs": {"source": ["41", 0]}},
        "32": {"class_type": "MiniMaxH3ImageConditioning", "inputs": {
            "clip": ["30", 0], "prompt": ["37", 0],
            "width": ["50", 0], "height": ["50", 1],
            "vae": ["31", 0], "images.image_1": ["48", 0]}},
        "33": {"class_type": "ConditioningZeroOut", "inputs": {"conditioning": ["32", 0]}},
        "38": {"class_type": "KSampler", "inputs": {
            "model": ["29", 0], "seed": seed, "steps": 11, "cfg": 1.8,
            "sampler_name": "euler", "scheduler": "simple",
            "positive": ["32", 0], "negative": ["33", 0],
            "latent_image": ["32", 1], "denoise": 1.0}},
        "42": {"class_type": "VAEDecode", "inputs": {"samples": ["38", 0], "vae": ["31", 0]}},
        "9": {"class_type": "SaveImage", "inputs": {
            "images": ["42", 0], "filename_prefix": filename_prefix}},
    }


def ensure_anchor():
    """Upload l'idle de référence dans le dossier input de ComfyUI (une fois)."""
    r = subprocess.run(
        ["curl", "-s", "-o", "-", "-w", "\n%{http_code}",
         "-F", f"image=@{ANCHOR_SRC};filename={ANCHOR_NAME}",
         "-F", "type=input", "-F", "overwrite=true",
         f"{COMFY}/upload/image"],
        capture_output=True, text=True)
    body, _, code = r.stdout.rpartition("\n")
    if code.strip() != "200":
        print("ERREUR upload ancre :", body[:500])
        sys.exit(2)
    print("Ancre uploadée :", ANCHOR_NAME)


def post_prompt(graph: dict) -> dict:
    req = urllib.request.Request(
        f"{COMFY}/prompt",
        data=json.dumps({"prompt": graph, "client_id": "bionic-escalade"}).encode("utf-8"),
        headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        print("ERREUR /prompt HTTP", e.code)
        print(e.read().decode("utf-8", "replace")[:4000])
        sys.exit(3)


def wait_and_collect(prompt_id: str, prefix: str, timeout_s: int = 1800):
    t0 = time.time()
    while time.time() - t0 < timeout_s:
        with urllib.request.urlopen(f"{COMFY}/history/{prompt_id}", timeout=30) as r:
            hist = json.loads(r.read().decode("utf-8"))
        if prompt_id in hist:
            h = hist[prompt_id]
            status = h.get("status", {})
            if status.get("status_str") == "error":
                print("ERREUR execution :", json.dumps(status)[:2000])
                sys.exit(4)
            outs = []
            for node_out in h.get("outputs", {}).values():
                for img in node_out.get("images", []):
                    outs.append((img.get("subfolder", ""), img.get("filename")))
            print("Fichiers produits :", outs)
            return outs
        time.sleep(5)
    print("TIMEOUT attente génération")
    sys.exit(5)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pose", default="")
    ap.add_argument("--prompt", default="")
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--dry", action="store_true")
    ap.add_argument("--megapixels", type=float, default=8.0,
                    help="MP du canvas d'édition (réglage live user = 8 ; note du workflow : 4 = plus rapide)")
    ap.add_argument("--no-pe", action="store_true",
                    help="Désactive le Prompt Enhancer Qwen3.5 (booléen du workflow à false ; allège la RAM)")
    args = ap.parse_args()

    seed = args.seed if args.seed else random.randrange(1, 2**52)
    prefix = f"jacques_poses/{args.pose}"
    graph = build_graph(args.prompt, seed, prefix,
                        megapixels=args.megapixels, enable_pe=not args.no_pe)

    if args.dry:
        print(json.dumps(graph, indent=1, ensure_ascii=False)[:3000])
        return

    ensure_anchor()
    print(f"Pose « {args.pose} » — seed {seed}")
    resp = post_prompt(graph)
    pid = resp.get("prompt_id")
    if not pid:
        print("Réponse inattendue :", json.dumps(resp)[:2000])
        sys.exit(6)
    print("En file :", pid)
    outs = wait_and_collect(pid, prefix)
    if not outs:
        print("AUCUNE SORTIE — règle d'arrêt : vérifier côté serveur.")
        sys.exit(7)


if __name__ == "__main__":
    main()