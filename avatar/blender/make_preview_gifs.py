"""Makes small looping GIFs from the preview MP4s, for showing in a chat. Blender reads the
video, draws it smaller at a lower frame rate, and the GIF is written here with a plain
LZW encoder, so nothing outside Blender is needed.

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        -P make_preview_gifs.py -- export/preview/office 480 12
"""

import os
import shutil
import struct
import sys
import tempfile

import bpy
import numpy as np

def bins(rgb):
    """rgb: (h, w, 3) floats in 0..1. Each pixel's colour cut to 5 bits a channel."""
    q = np.clip((rgb * 31 + 0.5).astype(np.int32), 0, 31)
    return (q[..., 0] << 10) | (q[..., 1] << 5) | q[..., 2]


def make_palette(all_bins):
    """The 256 colours used most across every frame, and for each of the 32768 cut colours
    the nearest of them. The scenes are flat colours, so this keeps them as they are."""
    counts = np.bincount(np.concatenate([b.ravel() for b in all_bins]), minlength=32768)
    top = np.argsort(counts)[::-1][:256]
    top = top[counts[top] > 0]
    colours = np.stack([(top >> 10) & 31, (top >> 5) & 31, top & 31], axis=1).astype(np.float32)
    every = np.arange(32768)
    cut = np.stack([(every >> 10) & 31, (every >> 5) & 31, every & 31], axis=1).astype(np.float32)
    lut = np.empty(32768, dtype=np.uint8)
    for start in range(0, 32768, 4096):
        d = ((cut[start:start + 4096, None, :] - colours[None, :, :]) ** 2).sum(axis=2)
        lut[start:start + 4096] = d.argmin(axis=1)
    rgb = np.zeros((256, 3), dtype=np.uint8)
    rgb[:len(colours)] = np.round(colours * 255 / 31).astype(np.uint8)
    return rgb.tobytes(), lut


def lzw(pixels, min_size=8):
    clear, end = 1 << min_size, (1 << min_size) + 1
    table = {}
    next_code, size = end + 1, min_size + 1
    buffer, bits, out = 0, 0, bytearray()

    def put(code):
        nonlocal buffer, bits
        buffer |= code << bits
        bits += size
        while bits >= 8:
            out.append(buffer & 0xFF)
            buffer >>= 8
            bits -= 8

    put(clear)
    prefix = pixels[0]
    for byte in pixels[1:]:
        key = (prefix << 8) | byte
        code = table.get(key)
        if code is not None:
            prefix = code
            continue
        put(prefix)
        if next_code < 4096:
            table[key] = next_code
            next_code += 1
            if next_code > (1 << size) and size < 12:
                size += 1
        else:
            put(clear)
            table.clear()
            next_code, size = end + 1, min_size + 1
        prefix = byte
    put(prefix)
    put(end)
    if bits:
        out.append(buffer & 0xFF)
    return bytes(out)


def write_gif(path, frame_bins, delay_cs):
    colours, lut = make_palette(frame_bins)
    frames = [lut[b] for b in frame_bins]
    h, w = frames[0].shape
    with open(path, "wb") as f:
        f.write(b"GIF89a" + struct.pack("<HHBBB", w, h, 0xF7, 0, 0) + colours)
        f.write(b"\x21\xFF\x0BNETSCAPE2.0\x03\x01\x00\x00\x00")
        for frame in frames:
            f.write(b"\x21\xF9\x04\x00" + struct.pack("<H", delay_cs) + b"\x00\x00")
            f.write(b"\x2C" + struct.pack("<HHHHB", 0, 0, w, h, 0) + b"\x08")
            data = lzw(frame.ravel().tolist())
            for i in range(0, len(data), 255):
                chunk = data[i:i + 255]
                f.write(bytes([len(chunk)]) + chunk)
            f.write(b"\x00")
        f.write(b"\x3B")


def frames_of(video, width, fps):
    """Draws the video smaller, at `fps`, and returns its frames as cut colours."""
    work = tempfile.mkdtemp(prefix="gif-")
    scene = bpy.data.scenes.new("gif")
    editor = scene.sequence_editor_create()
    strips = editor.strips if hasattr(editor, "strips") else editor.sequences
    strip = strips.new_movie("video", video, 1, 1)
    source_fps = 24
    length = strip.frame_final_duration
    w, h = strip.elements[0].orig_width, strip.elements[0].orig_height
    # Draw at the video's own size, scaled down as a whole, so nothing is cropped, and
    # with the plain view, so the colours come out as they went in.
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.resolution_percentage = max(1, round(100 * width / w))
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.render.image_settings.file_format = "PNG"
    if hasattr(scene.render.image_settings, "media_type"):
        scene.render.image_settings.media_type = "IMAGE"
    frames = []
    step = source_fps / fps
    t = 1.0
    while t <= length:
        scene.frame_set(int(t))
        path = os.path.join(work, "f.png")
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True, scene=scene.name)
        image = bpy.data.images.load(path)
        iw, ih = image.size
        rgba = np.array(image.pixels[:], dtype=np.float32).reshape(ih, iw, 4)[::-1]
        bpy.data.images.remove(image)
        frames.append(bins(rgba[..., :3]))
        t += step
    bpy.data.scenes.remove(scene)
    shutil.rmtree(work)
    return frames


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    folder = os.path.abspath(arguments[0])
    width = int(arguments[1]) if len(arguments) > 1 else 480
    fps = int(arguments[2]) if len(arguments) > 2 else 12
    for name in sorted(os.listdir(folder)):
        if not name.endswith(".mp4"):
            continue
        clip_width = width if name == "reel.mp4" else min(width, 320)
        frames = frames_of(os.path.join(folder, name), clip_width, fps)
        out = os.path.join(folder, name[:-4] + ".gif")
        write_gif(out, frames, round(100 / fps))
        print("GIF", out, len(frames), "frames", os.path.getsize(out) // 1024, "KB")


if __name__ == "__main__":
    main()
