#!/usr/bin/env python3
"""Installs the sandbox into a game folder on Linux: what install_content.ps1 and
the install_gmod9_*.ps1 scripts do on Windows.

- scripts/hl2sb/content goes to <game>/hl2sb. A file that was changed there since the
  last install is left alone and reported; --force overwrites it.
- what the hl2sb content needs on Linux, or to look right: HL2DM's files are searched
  before HL2's, and the main menu scripts get the lower case names the game asks for.
- play_sandbox.sh and dedicated_server.sh go to the game folder.
- with a Garry's Mod 9 pack (<game>/gmod9 or --pack): its footstep sounds and tool
  models are copied, its props are linked into hl2sb/mounted. The pack is not changed.
  --remove-links takes the links away again, and does nothing else.
"""
import argparse
import hashlib
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

# folder of the pack: its files
MODEL = ("mdl", "vvd", "dx80.vtx", "dx90.vtx", "sw.vtx")
PHYSICS = MODEL + ("phy",)


def model(name, extensions=PHYSICS):
    return ["models/%s.%s" % (name, e) for e in extensions]


def materials(folder, names):
    return ["materials/models/%s/%s" % (folder, n) for n in names.split()]


ASSETS = [
    # Garry's own: the tool gun, the thruster, the buttons, and their materials
    ("", model("weapons/v_toolgun", MODEL) + model("weapons/w_toolgun") + model("dav0r/thruster")
     + model("dav0r/buttons/button") + model("dav0r/buttons/switch")),
    ("_content/new", materials(
        "weapons/v_toolgun",
        "toolgun.vmt toolgun.vtf toolgun_mask.vtf toolgun_exp.vtf toolgun2.vmt toolgun2.vtf toolgun2_mask.vtf "
        "toolgun3.vmt toolgun3.vtf toolgun3_mask.vtf toolgun3_exp.vtf screen.vmt screen_bg.vtf")
     + materials("dav0r", "thruster.vmt thruster.vtf button.vmt button.vtf switch.vmt switch.vtf")),
    # Counter-Strike: the planted C4, used for dynamite
    ("_content/cstrike", model("weapons/w_c4_planted") + materials("weapons/w_models/w_c4", "w_c4.vmt w_c4.vtf")),
]

# name in hl2sb/mounted (searched in this order): folder of the pack
MOUNTED = [
    ("1_gmod9", ""),                    # Garry's own, PHX among them
    ("2_cstrike", "_content/cstrike"),  # Counter-Strike: Source
    ("3_gmod9new", "_content/new"),
    ("4_modcache", "mods/-modcache"),   # more of PHX
]


def digest(path):
    with open(path, "rb") as file:
        return hashlib.sha256(file.read()).hexdigest().upper()


def find(root, relative):
    """The file or folder below root whatever the case of its name, or None."""
    path = root
    for part in [p for p in relative.split("/") if p]:
        exact = os.path.join(path, part)
        if os.path.exists(exact):
            path = exact
            continue
        try:
            same = [n for n in os.listdir(path) if n.lower() == part.lower()]
        except OSError:
            return None
        if not same:
            return None
        path = os.path.join(path, same[0])
    return path if os.path.exists(path) else None


class Record:
    """What was installed last time, a "hash relative\\path" a line (the Windows
    scripts read and write the same file)."""

    def __init__(self, path):
        self.path, self.files = path, {}
        if os.path.exists(path):
            with open(path, encoding="utf-8-sig") as file:
                for line in file:
                    value, _, name = line.strip().partition(" ")
                    if name:
                        self.files[name.replace("\\", "/")] = value

    def save(self):
        with open(self.path, "w", encoding="utf-8") as file:
            for name in sorted(self.files):
                file.write("%s %s\n" % (self.files[name], name.replace("/", "\\")))

    def copy(self, source, mod, relative, force, unknown_is_mine):
        """Copies unless the target is somebody's own work. False when it was left."""
        target = os.path.join(mod, relative)
        new = digest(source)
        if os.path.exists(target):
            old, before = digest(target), self.files.get(relative)
            if old == new and not unknown_is_mine:
                return True
            mine = old == before or (before is None and unknown_is_mine)
            if old != new and not mine and not force:
                return False
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copy2(source, target)
        self.files[relative] = new
        return True


def install_content(mod, force):
    source, record = os.path.join(HERE, "content"), Record(os.path.join(mod, "content_installed.txt"))
    copied = left = 0
    for folder, _, names in os.walk(source):
        for name in sorted(names):
            path = os.path.join(folder, name)
            relative = os.path.relpath(path, source)
            if record.copy(path, mod, relative, force, unknown_is_mine=True):
                copied += 1
            else:
                print("changed in the game folder, not overwritten: " + relative)
                left += 1
    record.save()
    print("%d files installed, %d left alone" % (copied, left))


def fix_gameinfo(mod):
    """HL2DM replaces some of HL2's files, for example the glows of the gravity gun,
    which are black boxes without it. So it has to be searched first."""
    path = os.path.join(mod, "gameinfo.txt")
    with open(path, encoding="utf-8", errors="surrogateescape", newline="") as file:
        lines = file.readlines()
    hl2 = [i for i, line in enumerate(lines) if "|hl2/hl2_" in line.lower() and ".vpk" in line.lower()]
    late = [i for i, line in enumerate(lines)
            if "hl2mp/hl2mp_" in line.lower() and ".vpk" in line.lower() and hl2 and i > hl2[0]]
    if not late:
        return
    moved = [lines[i] for i in late]
    rest = [line for i, line in enumerate(lines) if i not in late]
    rest[hl2[0]:hl2[0]] = moved
    shutil.copy2(path, path + ".old")
    with open(path, "w", encoding="utf-8", errors="surrogateescape", newline="") as file:
        file.writelines(rest)
    print("gameinfo.txt: hl2mp is searched before hl2 now (the old file is gameinfo.txt.old)")


def lower_menu_scripts(mod):
    folder = os.path.join(mod, "lua", "gameui")
    for name in os.listdir(folder) if os.path.isdir(folder) else []:
        target = os.path.join(folder, name.lower())
        if name != name.lower() and not os.path.exists(target):
            os.rename(os.path.join(folder, name), target)


def install_scripts(game):
    for name in ("play_sandbox.sh", "dedicated_server.sh"):
        shutil.copy2(os.path.join(HERE, name), os.path.join(game, name))


def remove_links(mod):
    for name, _ in MOUNTED:
        folder = os.path.join(mod, "mounted", name)
        for sub in ("models", "materials"):
            link = os.path.join(folder, sub)
            if os.path.islink(link):
                os.unlink(link)
        if os.path.isdir(folder) and not os.listdir(folder):
            os.rmdir(folder)


def install_gmod9(mod, pack, force):
    steps = find(pack, "_content/cstrike/sound/player/footsteps")
    names = [n for n in os.listdir(steps) if n.lower().endswith(".wav")] if steps else []
    if names:
        to = os.path.join(mod, "sound", "sb_footsteps")
        os.makedirs(to, exist_ok=True)
        for name in names:
            shutil.copy2(os.path.join(steps, name), os.path.join(to, name.lower()))
    print("%d footstep sounds installed" % len(names))

    record = Record(os.path.join(mod, "gmod9_assets_installed.txt"))
    for folder, files in ASSETS:
        for relative in files:
            source = find(pack, folder + "/" + relative)
            if not source:
                print("missing in the pack: %s/%s" % (folder, relative))
            elif not record.copy(source, mod, relative, force, unknown_is_mine=False):
                print("already there and different, not overwritten: " + relative)
    record.save()

    linked = 0
    remove_links(mod)
    for name, folder in MOUNTED:
        for sub in ("models", "materials"):
            source, link = find(pack, folder + "/" + sub), os.path.join(mod, "mounted", name, sub)
            if not source:
                continue
            if os.path.lexists(link):
                print("not a link, left alone: " + link)
                continue
            os.makedirs(os.path.dirname(link), exist_ok=True)
            os.symlink(os.path.abspath(source), link)
            linked += 1
    print("%d folders of the pack linked into hl2sb/mounted" % linked)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("game", help="the game folder, which holds hl2, hl2mp and hl2sb")
    parser.add_argument("--pack", help="the Garry's Mod 9 pack, when it is not <game>/gmod9")
    parser.add_argument("--force", action="store_true", help="overwrite files that were changed in the game folder")
    parser.add_argument("--remove-links", action="store_true", help="only remove the links to the pack")
    options = parser.parse_args()
    mod = os.path.join(options.game, "hl2sb")
    if not os.path.isfile(os.path.join(mod, "gameinfo.txt")):
        sys.exit("No hl2sb folder with a gameinfo.txt in %s: put the hl2sb content there first" % options.game)
    if options.remove_links:
        remove_links(mod)
        print("the links to the pack are removed")
        return

    install_content(mod, options.force)
    fix_gameinfo(mod)
    lower_menu_scripts(mod)
    install_scripts(options.game)
    pack = options.pack or os.path.join(options.game, "gmod9")
    if os.path.isdir(pack):
        install_gmod9(mod, pack, options.force)
    else:
        print("No Garry's Mod 9 pack at %s: HL2's models and sounds are used" % pack)


if __name__ == "__main__":
    main()
