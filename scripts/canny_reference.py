"""Independent integer Canny reference for the real RTL pipeline regression.

Uses sorted() and a queue-based flood fill instead of the RTL sorting network
and iterative BRAM scans. Arrays use the causal windows' raster coordinates.
No external Python dependencies are required.
"""
from collections import deque
from pathlib import Path

THRESHOLD = 240  # Exercise both strong and connected weak NMS responses.


def generate():
    w, h = 64, 48
    rgb = []
    for y in range(h):
        row = []
        for x in range(w):
            value = 28 if (14 <= x < 34 and 16 <= y < 38) else 220
            if (x - 46)**2 + (y - 29)**2 < 64:
                value = 70
            if (x * 19 + y * 7) % 211 == 0:
                value = 255 - value
            row.append(((value * 3 + 17) % 256, value, (value * 5 + 9) % 256))
        rgb.append(row)
    luma = [[(77*r + 150*g + 29*b + 128) >> 8 for r, g, b in row] for row in rgb]
    median = [[0]*w for _ in range(h)]
    gaussian = [[0]*w for _ in range(h)]
    gradient = [[(0, 0)]*w for _ in range(h)]
    nms = [[0]*w for _ in range(h)]
    for y in range(2, h):
        for x in range(2, w):
            median[y][x] = sorted(luma[yy][xx] for yy in range(y-2, y+1) for xx in range(x-2, x+1))[4]
    weights = ((1, 2, 1), (2, 4, 2), (1, 2, 1))
    for y in range(2, h):
        for x in range(2, w):
            gaussian[y][x] = (sum(weights[dy][dx]*median[y-2+dy][x-2+dx] for dy in range(3) for dx in range(3)) + 8) >> 4
    for y in range(2, h):
        for x in range(2, w):
            p = [gaussian[y-2+dy][x-2:x+1] for dy in range(3)]
            gx = p[0][2] + 2*p[1][2] + p[2][2] - p[0][0] - 2*p[1][0] - p[2][0]
            gy = p[2][0] + 2*p[2][1] + p[2][2] - p[0][0] - 2*p[0][1] - p[0][2]
            ax, ay = abs(gx), abs(gy)
            direction = 0 if ay*256 <= ax*106 else 2 if ay*106 >= ax*256 else 1 if (gx < 0) == (gy < 0) else 3
            gradient[y][x] = (ax+ay, direction)
    offsets = (((0, -1), (0, 1)), ((-1, -1), (1, 1)), ((-1, 0), (1, 0)), ((-1, 1), (1, -1)))
    for y in range(8, h-2):
        for x in range(8, w-2):
            cy, cx = y-1, x-1
            mag, direction = gradient[cy][cx]
            a, b = offsets[direction]
            if mag >= gradient[cy+a[0]][cx+a[1]][0] and mag > gradient[cy+b[0]][cx+b[1]][0]:
                nms[y][x] = mag
    roi = [row[:] for row in nms[8:40]]
    reached = [[m >= THRESHOLD for m in row] for row in roi]
    queue = deque((y, x) for y in range(32) for x in range(w) if reached[y][x])
    while queue:
        y, x = queue.popleft()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                yy, xx = y+dy, x+dx
                if 0 <= yy < 32 and 0 <= xx < w and not reached[yy][xx] and roi[yy][xx] >= THRESHOLD//2:
                    reached[yy][xx] = True
                    queue.append((yy, xx))
    dest = Path(__file__).resolve().parents[1]/'sim'
    def write(name, rows):
        (dest/name).write_text(''.join(f'{value:x}\n' for row in rows for value in row), encoding='ascii')
    write('reference_rgb.hex', [[(r << 16) | (g << 8) | b for r, g, b in row] for row in rgb])
    write('reference_nms.hex', nms)
    write('reference_edges.hex', reached)
    print('Reference generated: 64x48 RGB/median/Gaussian/Sobel/NMS, 64x32 ROI, independent 8-neighbor flood fill')


if __name__ == '__main__':
    generate()
