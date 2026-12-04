import json, os, sys, time, urllib.request, urllib.parse
API = "http://127.0.0.1:8188"
OUT = os.path.dirname(os.path.abspath(__file__))
NEG = "music, melody, speech, voice, noise, hiss, reverb, echo, ambience, low quality"
PROMPTS = {
    "punch_leather": "single punch hitting a leather jacket, close microphone, dry, sharp transient, foley",
    "body_slam": "heavy body slam, deep thud with a bone crunch, dry, close microphone, foley",
    "door_slam": "steel door slamming shut, loud metallic industrial clang, dry, one hit",
    "chain_rattle": "heavy metal chain rattling and clanking on concrete, industrial factory, dry",
    "sword_whoosh": "fast sword swish cutting through the air, whoosh, dry, one hit",
    "cloth_whoosh": "quick fabric whoosh, jacket sleeve movement, dry, foley",
    "glass_shatter": "glass shattering and shards falling on the floor, dry, one event",
    "boot_land": "heavy boots landing on a concrete floor, single thud, dry, foley",
    "steam_hiss": "short burst of steam released from a pipe, hiss, industrial, one event",
    "anvil_strike": "metal hammer hitting an anvil, single ringing strike, dry",
    "piston_thump": "hydraulic machine piston thump and release, industrial, dry, one event",
    "elec_zap": "short electric zap and crackle, spark discharge, one event",
}


def post(path, obj):
    r = urllib.request.Request(API + path, json.dumps(obj).encode(), {"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(r))


def graph(prompt, seed, seconds, prefix):
    return {
        "1": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": "stable-audio-open-1.0.safetensors"}},
        "9": {"class_type": "CLIPLoader", "inputs": {"clip_name": "t5-base.safetensors", "type": "stable_audio"}},
        "2": {"class_type": "CLIPTextEncode", "inputs": {"text": prompt, "clip": ["9", 0]}},
        "3": {"class_type": "CLIPTextEncode", "inputs": {"text": NEG, "clip": ["9", 0]}},
        "4": {"class_type": "ConditioningStableAudio", "inputs": {"positive": ["2", 0], "negative": ["3", 0], "seconds_start": 0.0, "seconds_total": float(seconds)}},
        "5": {"class_type": "EmptyLatentAudio", "inputs": {"seconds": float(seconds), "batch_size": 1}},
        "6": {"class_type": "KSampler", "inputs": {"model": ["1", 0], "positive": ["4", 0], "negative": ["4", 1], "latent_image": ["5", 0],
                                                   "seed": seed, "steps": 50, "cfg": 5.0, "sampler_name": "dpmpp_3m_sde_gpu",
                                                   "scheduler": "exponential", "denoise": 1.0}},
        "7": {"class_type": "VAEDecodeAudio", "inputs": {"samples": ["6", 0], "vae": ["1", 2]}},
        "8": {"class_type": "SaveAudio", "inputs": {"audio": ["7", 0], "filename_prefix": "audio/" + prefix}},
    }


def run(name, prompt, seed, seconds=3.0):
    pid = post("/prompt", {"prompt": graph(prompt, seed, seconds, f"foley_{name}_{seed}")})["prompt_id"]
    while True:
        h = json.load(urllib.request.urlopen(f"{API}/history/{pid}"))
        if pid in h and h[pid].get("outputs") or (pid in h and h[pid]["status"].get("status_str") == "error"):
            break
        time.sleep(2)
    o = h[pid]
    if o["status"].get("status_str") == "error":
        raise RuntimeError(json.dumps(o["status"])[:800])
    a = o["outputs"]["8"]["audio"][0]
    q = urllib.parse.urlencode({"filename": a["filename"], "subfolder": a["subfolder"], "type": a["type"]})
    dst = os.path.join(OUT, "raw", f"{name}_{seed}.flac")
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    open(dst, "wb").write(urllib.request.urlopen(f"{API}/view?{q}").read())
    return dst


if __name__ == "__main__":
    only = sys.argv[1].split(",") if len(sys.argv) > 1 and sys.argv[1] else list(PROMPTS)
    seeds = [int(s) for s in (sys.argv[2].split(",") if len(sys.argv) > 2 else ["11", "22"])]
    for n in only:
        for s in seeds:
            t = time.time()
            print(n, s, run(n, PROMPTS[n], s), f"{time.time() - t:.0f}s", flush=True)
