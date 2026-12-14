"""Builds the game's art files in assets/ from the PixelLab art in the project's design folder.

Usage: python3 tools/build_assets.py <design folder> <repo root>

Ground: the transition tilesets (X to rough, 16 corner masks each) become one atlas,
assets/tiles/ground_atlas.png, 16 columns x 5 rows of 32x16 diamonds:
  row 0: rough (mask 0 of fairway_rough), drawn under everything
  rows 1-6: fairway, green, sand, water, cart path, woods floor overlays, one column per corner mask.
Water also gets assets/tiles/water_anim.png: 4 animation frames (rows) of the water overlay.
In the overlays every pixel whose colour belongs to the rough palette is made
transparent, so the layers can be stacked: rough, then fairway, green, sand, water.

Objects: chosen sprites are cropped to their visible pixels and copied to
assets/objects/; the anchor (ground contact point) is the bottom centre.
"""
import os
import shutil
import sys

import numpy as np
from PIL import Image

LAYERS = ["fairway_rough", "green_rough", "bunker_rough", "water_rough", "path_rough", "woods_rough"]
OBJECTS = [
    "tree_round_a", "tree_round_b", "tree_round_c", "tree_round_d",
    "tree_pine_a", "tree_pine_b",
    "flagstick", "tee_markers_red", "ball", "ball_shadow",
]
UI_FILES = ["ninepatch/%s.png" % n for n in
            ["panel", "panel_dark", "button_normal", "button_hover", "button_pressed", "bubble", "bubble_tail"]] + \
           ["icons/icon_%s.png" % n for n in
            ["rough", "fairway", "green", "bunker", "water", "tree", "path", "tee", "cup", "building",
             "rotate_left", "rotate_right", "undo", "money", "raise", "lower"]]
GOLFER_STRIPS = ["walk", "swing", "putt"]
DIAGONALS = ["south-east", "south-west", "north-east", "north-west"]
GOLFER_DIRS = ["south", "south-west", "west", "north-west", "north", "north-east", "east", "south-east"]


def load(path):
    return np.array(Image.open(path).convert("RGBA"))


def main(design, repo):
    tr = os.path.join(design, "tiles", "transitions")
    rough = load(os.path.join(tr, "fairway_rough", "fairway_rough_00.png"))
    palette = {tuple(c) for c in rough[rough[..., 3] > 0][:, :3].tolist()}

    atlas = np.zeros((16 * (len(LAYERS) + 1), 32 * 16, 4), np.uint8)
    atlas[0:16, 0:32] = rough
    for row, name in enumerate(LAYERS, start=1):
        for mask in range(1, 16):
            tile = load(os.path.join(tr, name, "%s_%02d.png" % (name, mask)))
            rgb = tile[..., :3].reshape(-1, 3)
            is_rough = np.array([tuple(c) in palette for c in rgb.tolist()]).reshape(16, 32)
            tile[is_rough] = 0
            atlas[row * 16:(row + 1) * 16, mask * 32:(mask + 1) * 32] = tile
    out = os.path.join(repo, "assets", "tiles")
    os.makedirs(out, exist_ok=True)
    Image.fromarray(atlas).save(os.path.join(out, "ground_atlas.png"))

    # Water animation: rows = frames 0-3, columns = corner masks, same keying as above.
    water = np.zeros((16 * 4, 32 * 16, 4), np.uint8)
    for f in range(4):
        for mask in range(1, 16):
            tile = load(os.path.join(tr, "water_rough", "anim", "water_rough_%02d_f%d.png" % (mask, f)))
            rgb = tile[..., :3].reshape(-1, 3)
            is_rough = np.array([tuple(c) in palette for c in rgb.tolist()]).reshape(16, 32)
            tile[is_rough] = 0
            water[f * 16:(f + 1) * 16, mask * 32:(mask + 1) * 32] = tile
    Image.fromarray(water).save(os.path.join(repo, "assets", "tiles", "water_anim.png"))

    out = os.path.join(repo, "assets", "ui")
    os.makedirs(out, exist_ok=True)
    for name in UI_FILES:
        shutil.copy(os.path.join(design, "ui", name), os.path.join(out, os.path.basename(name)))

    out = os.path.join(repo, "assets", "objects")
    os.makedirs(out, exist_ok=True)
    for name in OBJECTS:
        im = Image.open(os.path.join(design, "objects", name + ".png")).convert("RGBA")
        im.crop(im.getbbox()).save(os.path.join(out, name + ".png"))

    out = os.path.join(repo, "assets", "characters", "golfer_a")
    os.makedirs(out, exist_ok=True)
    for d in GOLFER_DIRS:
        shutil.copy(os.path.join(design, "characters", "golfer_a", "idle_%s.png" % d),
                    os.path.join(out, "idle_%s.png" % d))
    for name in ["celebrate_%s_strip.png" % d for d in DIAGONALS] + \
            ["frustrated_%s_strip.png" % d for d in DIAGONALS]:
        shutil.copy(os.path.join(design, "characters", "golfer_a", name), os.path.join(out, name))
    for kind in GOLFER_STRIPS:
        for d in DIAGONALS:
            name = "%s_%s_strip.png" % (kind, d)
            shutil.copy(os.path.join(design, "characters", "golfer_a", name), os.path.join(out, name))


BUILDINGS = ["clubhouse", "pro_shop", "snack_stand", "restroom_hut", "cart_barn"]


def copy_buildings(design, repo):
    """Buildings with four facings each: <name>_<se|sw|nw|ne>.png, anchor bottom-centre."""
    out = os.path.join(repo, "assets", "buildings")
    os.makedirs(out, exist_ok=True)
    for b in BUILDINGS:
        for f in ["se", "sw", "nw", "ne"]:
            name = "%s_%s.png" % (b, f)
            shutil.copy(os.path.join(design, "buildings", name), os.path.join(out, name))


# Decor placed like buildings: (asset name, design file stem, has 4 facings).
DECOR = [("bench", "bench_b", True), ("flower_bed", "flower_bed", False),
         ("fountain", "fountain", False), ("ball_washer", "ball_washer", True)]


def copy_decor(design, repo):
    """Decor from design/objects, named like buildings (<name>_<facing>.png or <name>.png)."""
    out = os.path.join(repo, "assets", "buildings")
    os.makedirs(out, exist_ok=True)
    for name, stem, facings in DECOR:
        if facings:
            for f in ["se", "sw", "nw", "ne"]:
                shutil.copy(os.path.join(design, "objects", "%s_%s.png" % (stem, f)),
                            os.path.join(out, "%s_%s.png" % (name, f)))
        else:
            shutil.copy(os.path.join(design, "objects", stem + ".png"), os.path.join(out, name + ".png"))


def copy_equipment(design, repo):
    """Equipment drawn next to staff in the replay (4 facings each)."""
    out = os.path.join(repo, "assets", "objects")
    os.makedirs(out, exist_ok=True)
    for stem in ["mower_push"]:
        for f in ["se", "sw", "nw", "ne"]:
            name = "%s_%s.png" % (stem, f)
            shutil.copy(os.path.join(design, "objects", name), os.path.join(out, name))


def build_level_icon(design, repo):
    """icon_level from the art folder, or a stand-in made from raise + lower halves."""
    from PIL import Image
    icons = os.path.join(design, "ui", "icons")
    out = os.path.join(repo, "assets", "ui", "icon_level.png")
    src = os.path.join(icons, "icon_level.png")
    if os.path.exists(src):
        shutil.copy(src, out)
        return
    up = Image.open(os.path.join(icons, "icon_raise.png")).convert("RGBA")
    down = Image.open(os.path.join(icons, "icon_lower.png")).convert("RGBA")
    img = up.copy()
    img.paste(down.crop((16, 0, 32, 32)), (16, 0))
    img.save(out)


def build_earth_wall(design, repo):
    """The map-edge skirt: grass lip on top, then earth tiled down to 128 px (16 steps)."""
    from PIL import Image
    hills = os.path.join(design, "tiles", "hills")
    top = Image.open(os.path.join(hills, "earth_wall_top.png")).convert("RGBA")
    body = Image.open(os.path.join(hills, "earth_wall.png")).convert("RGBA")
    out = Image.new("RGBA", (32, 128))
    y = top.size[1]
    while y < 128:
        out.paste(body, (0, y))
        y += body.size[1]
    out.alpha_composite(top, (0, 0))
    out.save(os.path.join(repo, "assets", "tiles", "earth_wall.png"))


def copy_extra_golfers(design, repo):
    """Golfers b, c and d plus staff (greenskeeper, marshal): 8-direction idles, 4-diagonal walks, and swing/putt strips where they exist."""
    for g in ["golfer_b", "golfer_c", "golfer_d", "greenskeeper", "marshal"]:
        out = os.path.join(repo, "assets", "characters", g)
        os.makedirs(out, exist_ok=True)
        names = ["idle_%s.png" % d for d in GOLFER_DIRS] + ["walk_%s_strip.png" % d for d in DIAGONALS]
        # Swing and putt strips, where the design folder has them already.
        for kind in ["swing", "putt"]:
            for d in DIAGONALS:
                name = "%s_%s_strip.png" % (kind, d)
                if os.path.exists(os.path.join(design, "characters", g, name)):
                    names.append(name)
        for name in names:
            shutil.copy(os.path.join(design, "characters", g, name), os.path.join(out, name))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
    copy_extra_golfers(sys.argv[1], sys.argv[2])
    copy_buildings(sys.argv[1], sys.argv[2])
    copy_decor(sys.argv[1], sys.argv[2])
    copy_equipment(sys.argv[1], sys.argv[2])
    build_earth_wall(sys.argv[1], sys.argv[2])
    build_level_icon(sys.argv[1], sys.argv[2])
