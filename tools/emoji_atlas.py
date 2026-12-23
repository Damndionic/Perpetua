import sys
from PIL import Image
src, out = sys.argv[1], sys.argv[2]
codes = "2764 1f44d 1f602 1f60a 1f609 1f44f 1f389 1f525 1f91d 1f62e 1f622 1f62d 1f620 1f914 1f440 2753 1f64f 1f480".split()
atlas = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
for i, c in enumerate(codes):
    im = Image.open(f"{src}/{c}.png").convert("RGBA")
    atlas.paste(im, ((i % 6) * 80 + 4, (i // 6) * 80 + 4))
atlas.save(out, rle=False)
