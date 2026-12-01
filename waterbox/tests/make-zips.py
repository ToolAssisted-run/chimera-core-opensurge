#!/usr/bin/env python3
"""Makes the zips the tests give the core as a project's files:

  game.zip   Surge the Rabbit's own files in a folder of a zip ("mygame/..."),
             as a person would zip a game's folder: what the "game" slot takes.
             Played, it must be the same game as the one in the program.
  saves.zip  one file for the user folder, as Export Save Data writes them:
             what the "savedata" slot takes.
  bad.zip    a zip that is not a game's (no surge.cfg), and not readable.
  big.zip    Surge the Rabbit's files changed the way other games made with the
             engine are (chimera#695): a screen of 640x360 (surge.cfg's
             screen_size) and ten pictures of 4096x4096 pixels in the first
             level's background, 640 MB of textures, more than the core had
             room for before.
  huge.zip   the same game with a screen of 1000x600, which at resolution 4
             is larger than the largest picture the core hands over.

usage: make-zips.py <engine folder (extern/opensurge)> <out folder>
"""
import os, struct, sys, zipfile, zlib

src, out = sys.argv[1:3]
os.makedirs(out, exist_ok=True)
FOLDERS = ["characters", "fonts", "images", "inputs", "languages", "levels", "musics", "quests", "samples",
           "scripts", "sprites", "themes"]
names = []
for f in FOLDERS:
    for root, dirs, files in os.walk(os.path.join(src, f)):
        dirs.sort()
        for n in sorted(files):
            names.append(os.path.relpath(os.path.join(root, n), src))
names += ["surge.cfg", "surge.rocks", "LICENSE"]
names.sort()
with zipfile.ZipFile(os.path.join(out, "game.zip"), "w", zipfile.ZIP_DEFLATED) as z:
    for n in names:
        i = zipfile.ZipInfo("mygame/" + n.replace(os.sep, "/"), date_time=(1980, 1, 1, 0, 0, 0))
        i.compress_type = zipfile.ZIP_STORED if n.endswith((".ogg", ".png", ".wav")) else zipfile.ZIP_DEFLATED
        z.writestr(i, open(os.path.join(src, n), "rb").read())
with zipfile.ZipFile(os.path.join(out, "saves.zip"), "w", zipfile.ZIP_STORED) as z:
    i = zipfile.ZipInfo("notes/test.txt", date_time=(1980, 1, 1, 0, 0, 0))
    z.writestr(i, b"a file of the user folder, put there by the project\n")
open(os.path.join(out, "bad.zip"), "wb").write(b"this is not a zip file at all")


def png(w, h, rgba):
    """a PNG of one colour with a lighter square in its corner, made without
    any picture library (CI's Python has none)"""
    row_plain = b"\0" + bytes(rgba) * w
    light = bytes(min(255, c + 60) for c in rgba[:3]) + bytes(rgba[3:])
    row_corner = b"\0" + light * 32 + bytes(rgba) * (w - 32)
    raw = row_corner * 32 + row_plain * (h - 32)
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) +
            chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))

BIG = 10
layers = "".join("""
background
{
    initial_position    %d 0
    scroll_speed        0 0
    behavior            DEFAULT
    repeat_x            FALSE
    repeat_y            FALSE

    sprite
    {
        source_file     "images/chimera-big-%d.png"
        source_rect     0 0 32 32
        frame_size      32 32

        animation
        {
            repeat      TRUE
            fps         8
            data        0
        }
    }
}
""" % (8 + 36 * i, i) for i in range(BIG))

def game_like(path, screen):
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for n in names:
            data = open(os.path.join(src, n), "rb").read()
            if n == "surge.cfg":
                data = data.replace(b"screen_size                 426 240", b"screen_size                 %d %d" % screen)
                assert b"%d %d" % screen in data, "surge.cfg's screen_size line moved"
            if n.replace(os.sep, "/") == "themes/sunshine.bg":
                data += layers.encode()
            i = zipfile.ZipInfo("mygame/" + n.replace(os.sep, "/"), date_time=(1980, 1, 1, 0, 0, 0))
            i.compress_type = zipfile.ZIP_STORED if n.endswith((".ogg", ".png", ".wav")) else zipfile.ZIP_DEFLATED
            z.writestr(i, data)
        for k in range(BIG):
            i = zipfile.ZipInfo("mygame/images/chimera-big-%d.png" % k, date_time=(1980, 1, 1, 0, 0, 0))
            z.writestr(i, png(4096, 4096, (20 * k, 255 - 20 * k, 128, 255)))

game_like(os.path.join(out, "big.zip"), (640, 360))
game_like(os.path.join(out, "huge.zip"), (1000, 600))
