"""Downloads the CC0 files this test uses from Poly Haven and checks each one. Usage: python3 fetch_assets.py
They are not stored in the repository: together they are about 70 MB."""
import hashlib, json, pathlib, subprocess
from concurrent.futures import ThreadPoolExecutor
from PIL import Image

OUT = pathlib.Path(__file__).parent / "assets"
GROUND = {"red_laterite_soil_stones": "2k", "rocky_terrain_02": "2k", "rock_face_03": "2k", "pine_bark": "1k"}
MODELS = ["rock_face_01", "rock_moss_set_01", "namaqualand_boulder_04"]
SKY = "kloofendal_48d_partly_cloudy_puresky"


def get(url, path, md5):
    path.parent.mkdir(parents=True, exist_ok=True)
    if not (path.exists() and hashlib.md5(path.read_bytes()).hexdigest() == md5):
        subprocess.run(["curl", "-sSf", "-m", "120", "-o", str(path), url], check=True)
    assert hashlib.md5(path.read_bytes()).hexdigest() == md5, path


def files(name):
    return json.loads(subprocess.run(["curl", "-sSf", "-m", "60", f"https://api.polyhaven.com/files/{name}"], capture_output=True, check=True).stdout)


def ground(item):
    name, size = item
    listed = files(name)
    for kind, short in (("Diffuse", "color"), ("nor_gl", "normal"), ("arm", "arm")):
        one = listed[kind][size]["jpg"]
        get(one["url"], OUT / "ground" / f"{name}_{short}.jpg", one["md5"])


def model(name):
    one = files(name)["gltf"]["1k"]["gltf"]
    get(one["url"], OUT / name / f"{name}.gltf", one["md5"])
    for path, each in one["include"].items():
        get(each["url"], OUT / name / path, each["md5"])


def sky():
    one = files(SKY)["tonemapped"]
    full = OUT.parent / "assets" / "sky_full" / "sky.jpg"
    get(one["url"], full, one["md5"])
    # Only the part above the horizon is ever seen.
    image = Image.open(full).convert("RGB")
    image.crop((0, 0, 8192, 2048)).resize((4096, 1024), Image.LANCZOS).save(OUT / "sky.jpg", quality=92)
    (OUT / "sky_full" / ".gdignore").touch()


with ThreadPoolExecutor(8) as pool:
    jobs = [pool.submit(ground, each) for each in GROUND.items()] + [pool.submit(model, each) for each in MODELS] + [pool.submit(sky)]
    for job in jobs:
        job.result()
print("All files are in", OUT)
