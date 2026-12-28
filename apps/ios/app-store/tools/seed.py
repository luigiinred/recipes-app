#!/usr/bin/env python3
"""Fills a library folder with the demo recipes, photos, week plan and groceries used for the screenshots.

Usage: seed.py <library-dir>   (needs `swift build -c release --product recipes` in apps/ios)
"""
import datetime, json, os, shutil, subprocess, sys, uuid

HERE = os.path.dirname(os.path.abspath(__file__))
CLI = os.path.join(HERE, "../../.build/release/recipes")
lib = os.path.abspath(sys.argv[1])
shutil.rmtree(lib, ignore_errors=True)
os.makedirs(lib)


def run(*args):
    return subprocess.run([CLI, *args, "--dir", lib], check=True, capture_output=True, text=True).stdout


# The same recipes, plan and groceries that Developer Tools adds in the app.
DATA = f"{HERE}/../../ScreenshotData"
demo = json.load(open(f"{DATA}/library.json"))
# Ideas first, so the newest items on Home are recipes with photos.
for title in demo["ideas"]:
    run("add", "--title", title)

# Added oldest first, so the first recipes in the file are the newest in "Most Recent".
for recipe in reversed(demo["recipes"]):
    slug = recipe.pop("slug")
    recipe["stepImages"] = []
    for photo in recipe.pop("stepPhotos", []):
        recipe["stepImages"].append(str(uuid.uuid4()).upper() if photo else None)
        if photo:
            os.makedirs(f"{lib}/StepImages", exist_ok=True)
            shutil.copy(f"{DATA}/photos/{photo}.jpg", f"{lib}/StepImages/{recipe['stepImages'][-1]}.jpg")
    path = f"{lib}/.{slug}.json"
    json.dump(recipe, open(path, "w"))
    run("add", "--from", path, "--image", f"{DATA}/photos/{slug}.jpg")
    os.remove(path)

today = datetime.date.today()
sunday = today - datetime.timedelta(days=(today.weekday() + 1) % 7)
for entry in demo["plan"]:
    # The preview videos fill the week's open dinners, so they start with most of them empty.
    if os.environ.get("APP_PREVIEW_SPARSE") and entry["meal"] == "dinner" and entry["weekday"] < 5:
        continue
    run("plan", "add", entry["title"], "--date", str(sunday + datetime.timedelta(days=entry["weekday"])), "--meal", entry["meal"])

# A fictional blog served from seed/site by capture.sh, so Feeds shows no real site. Skipped when nothing serves it.
try:
    run("feeds", "add", "http://localhost:8765/feed.xml")
except subprocess.CalledProcessError:
    pass

run("groceries", "add", *[item["text"] for item in demo["groceries"]])
checked = [item["text"].lower() for item in demo["groceries"] if item["checked"]]
for entry in json.loads(run("groceries", "list", "--json")):
    if any(text.endswith(entry["name"].lower()) for text in checked):
        run("groceries", "check", entry["id"][:8])
if os.environ.get("APP_PREVIEW_LASAGNA"):
    # A real recipe imported from the web, so the preview videos can follow one recipe through the app.
    src = f"{HERE}/../preview/seed/lasagna"
    for folder in ("Recipes", "Images", "StepImages"):
        os.makedirs(f"{lib}/{folder}", exist_ok=True)
        for name in os.listdir(f"{src}/{folder}"):
            shutil.copy(f"{src}/{folder}/{name}", f"{lib}/{folder}/{name}")
    # First in Up Next, so the week's recipe picker offers it at the top.
    for name in os.listdir(f"{lib}/Recipes"):
        path = f"{lib}/Recipes/{name}"
        recipe = json.load(open(path))
        if recipe["title"] == "World's Best Lasagna":
            recipe.update(wantToCook=True, queuedAt="2020-01-01T00:00:00Z")
            if os.environ.get("APP_PREVIEW_MESSY"):
                # How a list looks when it is copied from some blogs: bullets, and labels sitting in the list. Clean Up turns them into sections.
                items = ["▢ " + i for i in recipe["ingredients"]]
                items.insert(0, "FOR THE SAUCE:")
                items.insert(items.index("▢ 12 lasagna noodles"), "FOR THE LAYERS:")
                recipe["ingredients"] = items
            json.dump(recipe, open(path, "w"))
    if os.environ.get("APP_PREVIEW_WEEK"):
        run("add", "--title", "Taco night")
        run("plan", "add", "World's Best Lasagna", "--date", str(sunday), "--meal", "dinner")
        run("plan", "add", "Taco night", "--date", str(sunday + datetime.timedelta(days=1)), "--meal", "dinner")
        # Planned recipes leave Up Next, so Smart Plan doesn't pick the lasagna a second time.
        for name in os.listdir(f"{lib}/Recipes"):
            path = f"{lib}/Recipes/{name}"
            recipe = json.load(open(path))
            if recipe["title"] == "World's Best Lasagna":
                recipe.pop("queuedAt", None); recipe["wantToCook"] = False
                json.dump(recipe, open(path, "w"))
print(lib)
