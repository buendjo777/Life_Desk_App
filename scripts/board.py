#!/usr/bin/env python3
"""Draws about/board.jpg, the circuit board the launch sequence flies over: bright parts stand high. Needs Pillow; run it only to change the picture.
A made-up board, the same on every run."""
import random
from PIL import Image, ImageDraw, ImageFilter

W, H, S = 1650, 500, 2
random.seed(7)
board = Image.new("RGB", (W * S, H * S), (3, 5, 12))
draw = ImageDraw.Draw(board)
BLUE, VIOLET, CORAL, PALE = (46, 58, 150), (112, 44, 150), (255, 122, 72), (255, 214, 170)
px = lambda *v: [round(x * S) for x in v]


def trace(points, colour, width):
    flat = [tuple(px(*p)) for p in points]
    draw.line(flat, fill=colour, width=round(width * S), joint="curve")
    for x, y in (flat[0], flat[-1]):
        r = width * 1.5 * S
        draw.ellipse([x - r, y - r, x + r, y + r], fill=colour)


# Buses along the board, each stepping sideways at 45 degrees now and then.
for k in range(26):
    y, x, colour = 14 + k * 18.8, -20, random.choice([BLUE, BLUE, VIOLET, CORAL])
    points = [(x, y)]
    while x < W:
        x += random.randint(70, 210)
        points.append((x, y))
        step = random.choice([-18.8, 18.8, 0])
        if step and 10 < y + step < H - 10:
            points.append((x + 18.8, y + step))
            x, y = x + 18.8, y + step
    trace(points, colour, 4.5)

# Chips, with their legs, and the small parts between them.
x = 120
while x < W - 60:
    w, h, y = random.randint(70, 130), random.randint(70, 120), random.choice([40, 190, 330]) + random.randint(-15, 15)
    for leg in range(6, int(w) - 4, 16):
        draw.rectangle(px(x + leg, y - 13, x + leg + 7, y + h + 13), fill=CORAL)
    draw.rounded_rectangle(px(x, y, x + w, y + h), 6 * S, fill=(96, 78, 190))
    draw.rounded_rectangle(px(x + 9, y + 9, x + w - 9, y + h - 9), 4 * S, fill=(128, 104, 226))
    draw.ellipse(px(x + 14, y + 14, x + 24, y + 24), fill=PALE)
    for _ in range(3):
        a, b = x + random.randint(-30, 150), random.randint(20, H - 40)
        if not (x - 30 < a < x + w + 10 and y - 40 < b < y + h + 20):
            draw.rectangle(px(a, b, a + 26, b + 13), fill=VIOLET)
            draw.rectangle(px(a, b, a + 6, b + 13), fill=PALE)
            draw.rectangle(px(a + 20, b, a + 26, b + 13), fill=PALE)
    x += random.randint(110, 190)

board.resize((W, H), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.6)).save("about/board.jpg", quality=86)
