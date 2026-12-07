"""Draw independent silhouette and 4-neighbour-boundary shape fixtures.

Geometry uses pixel-centre sampling, even/odd polygons, Euclidean circles,
and erosion for outlines. No classifier template or score draws a fixture.
Memory words are {boundary, inside}; the RGB bench uses only the inside bit.
"""
from __future__ import annotations

import hashlib
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "sim"
WIDTH, HEIGHT = 320, 240
UNKNOWN, CIRCLE, RECT, SQUARE, TRIANGLE, STAR = range(6)


def polygon(vertices: list[tuple[float, float]]) -> bytearray:
    result = bytearray(WIDTH * HEIGHT)
    for y in range(HEIGHT):
        yy = y + 0.5
        for x in range(WIDTH):
            xx, inside, previous = x + 0.5, False, vertices[-1]
            for current in vertices:
                x0, y0 = previous
                x1, y1 = current
                if (y0 > yy) != (y1 > yy):
                    if xx < x0 + (yy - y0) * (x1 - x0) / (y1 - y0):
                        inside = not inside
                previous = current
            result[y * WIDTH + x] = inside
    return result


def rotate(vertices: list[tuple[float, float]], degrees: float,
           center: tuple[float, float] = (160, 120)) -> list[tuple[float, float]]:
    angle = math.radians(degrees)
    cosine, sine = math.cos(angle), math.sin(angle)
    cx, cy = center
    return [(cx + x * cosine - y * sine, cy + x * sine + y * cosine)
            for x, y in vertices]


def regular_polygon(sides: int, radius: float, angle: float = -90,
                    center: tuple[float, float] = (160, 120)) -> list[tuple[float, float]]:
    cx, cy = center
    return [(cx + radius * math.cos(math.radians(angle + 360 * k / sides)),
             cy + radius * math.sin(math.radians(angle + 360 * k / sides)))
            for k in range(sides)]


def regular_star(radius: float, angle: float = -90,
                 center: tuple[float, float] = (160, 120)) -> list[tuple[float, float]]:
    # Intersections of regular-pentagon diagonals define the inner vertices.
    inner = radius * math.sin(math.radians(18)) / math.sin(math.radians(54))
    cx, cy = center
    return [(cx + (radius if k % 2 == 0 else inner) * math.cos(math.radians(angle + 36 * k)),
             cy + (radius if k % 2 == 0 else inner) * math.sin(math.radians(angle + 36 * k)))
            for k in range(10)]


def circle(radius: float, center: tuple[float, float] = (160, 120)) -> bytearray:
    cx, cy = center
    return bytearray((x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= radius ** 2
                     for y in range(HEIGHT) for x in range(WIDTH))


def erode(mask: bytearray, iterations: int) -> bytearray:
    result = bytearray(mask)
    for _ in range(iterations):
        previous, result = result, bytearray(WIDTH * HEIGHT)
        for y in range(1, HEIGHT - 1):
            for x in range(1, WIDTH - 1):
                p = y * WIDTH + x
                result[p] = bool(previous[p] and previous[p - 1] and previous[p + 1]
                                 and previous[p - WIDTH] and previous[p + WIDTH])
    return result


def outline(mask: bytearray, thickness: int = 4) -> bytearray:
    inner = erode(mask, thickness)
    return bytearray(a and not b for a, b in zip(mask, inner))


def boundary(mask: bytearray) -> bytearray:
    result = bytearray(WIDTH * HEIGHT)
    for y in range(HEIGHT):
        for x in range(WIDTH):
            p = y * WIDTH + x
            if mask[p] and (x == 0 or x == WIDTH - 1 or y == 0 or y == HEIGHT - 1
                            or not mask[p - 1] or not mask[p + 1]
                            or not mask[p - WIDTH] or not mask[p + WIDTH]):
                result[p] = 1
    return result


def stroked_segments(points: list[tuple[float, float]], thickness: float = 4) -> bytearray:
    result = bytearray(WIDTH * HEIGHT)
    for y in range(HEIGHT):
        for x in range(WIDTH):
            xx, yy = x + 0.5, y + 0.5
            for (ax, ay), (bx, by) in zip(points, points[1:]):
                dx, dy = bx - ax, by - ay
                t = max(0, min(1, ((xx - ax) * dx + (yy - ay) * dy) / (dx * dx + dy * dy)))
                if (xx - ax - t * dx) ** 2 + (yy - ay - t * dy) ** 2 <= (thickness / 2) ** 2:
                    result[y * WIDTH + x] = 1
                    break
    return result


def main() -> None:
    cases: list[dict] = []

    def add(name: str, expected: int, mask: bytearray, description: str) -> None:
        cases.append(dict(name=name, expected=expected, mask=mask, description=description))

    def pair(name: str, expected: int, mask: bytearray, description: str) -> None:
        add(name + "_fill", expected, mask, description + ", filled")
        add(name + "_outline", expected, outline(mask), description + ", 4-pixel outline")

    pair("circle", CIRCLE, circle(56), "Euclidean circle, radius 56")
    pair("rect", RECT, polygon([(82, 72), (238, 72), (238, 168), (82, 168)]),
         "Axis-aligned 156 by 96 rectangle")
    pair("square", SQUARE, polygon([(104, 64), (216, 64), (216, 176), (104, 176)]),
         "Axis-aligned 112 by 112 square")
    for direction, angle in [("up", 0), ("right", 90), ("down", 180), ("left", 270)]:
        pair("triangle_" + direction, TRIANGLE,
             polygon(rotate([(0, -60), (70, 60), (-70, 60)], angle)),
             "Isosceles triangle, apex " + direction)
    for angle in [0, 90, 180, 270]:
        pair("right_triangle_" + str(angle), TRIANGLE,
             polygon(rotate([(-65, -55), (-65, 55), (65, 55)], angle)),
             "Right triangle, rotation " + str(angle) + " degrees")
    pair("star", STAR, polygon(regular_star(80)),
         "Upright regular five-point star from pentagon diagonal intersections")
    add("diamond", UNKNOWN, polygon([(160, 48), (232, 120), (160, 192), (88, 120)]),
        "45-degree rotated square")
    add("pentagon", UNKNOWN, polygon(regular_polygon(5, 70)), "Regular convex pentagon")
    add("hexagon", UNKNOWN, polygon(regular_polygon(6, 65, -75)), "Regular convex hexagon")
    add("blank", UNKNOWN, bytearray(WIDTH * HEIGHT), "No object")
    left = polygon([(52, 92), (108, 92), (108, 148), (52, 148)])
    right = polygon([(212, 92), (268, 92), (268, 148), (212, 148)])
    add("multiple", UNKNOWN, bytearray(a or b for a, b in zip(left, right)),
        "Two separated 56 by 56 squares")
    add("star_small", UNKNOWN, polygon(regular_star(30)),
        "Upright regular star with width and height below 64 pixels")
    add("star_rotated", UNKNOWN, polygon(regular_star(80, -54)),
        "Regular star rotated 36 degrees from the supported upright orientation")
    add("trapezoid", UNKNOWN, polygon([(120, 60), (200, 60), (235, 180), (85, 180)]),
        "Convex trapezoid with sloping sides")
    add("open_v", UNKNOWN, stroked_segments([(90, 180), (160, 60), (230, 180)]),
        "Open V contour without the triangle base")
    pentagon = regular_polygon(5, 80)
    add("crossed_pentagram", UNKNOWN,
        stroked_segments([pentagon[k] for k in [0, 2, 4, 1, 3, 0]]),
        "Crossed five-stroke pentagram, not a simple star silhouette")

    normal_cases = len(cases)
    add("move_square_start", SQUARE,
        polygon([(72, 80), (152, 80), (152, 160), (72, 160)]),
        "Movement baseline, 80 by 80 square centered at x112")
    add("move_square_shifted", SQUARE,
        polygon([(128, 80), (208, 80), (208, 160), (128, 160)]),
        "Same square moved 56 pixels to the right")
    names = {case["name"]: i for i, case in enumerate(cases)}
    light_specs = [
        ("rect_fill", 240, 145), ("rect_fill", 150, 60), ("rect_fill", 100, 16),
        ("circle_fill", 200, 110), ("circle_outline", 240, 40),
        ("square_fill", 240, 40), ("square_outline", 180, 32),
        ("triangle_up_fill", 240, 40), ("triangle_left_outline", 200, 40),
        ("right_triangle_0_fill", 240, 40), ("right_triangle_90_outline", 200, 40),
        ("star_fill", 240, 40), ("star_outline", 200, 40),
        ("diamond", 240, 40), ("pentagon", 240, 40), ("blank", 0, 0),
    ]
    metadata = []
    for case in cases:
        edge = boundary(case["mask"])
        contents = "".join(f"{a | (b << 1):x}\n"
                           for a, b in zip(case["mask"], edge)).encode("ascii")
        filename = "shape_" + case["name"] + ".mem"
        (OUT / filename).write_bytes(contents)
        points = [(i % WIDTH, i // WIDTH) for i, value in enumerate(edge) if value]
        bounds = ([min(x for x, _ in points), min(y for _, y in points),
                   max(x for x, _ in points), max(y for _, y in points)] if points else None)
        metadata.append({key: value for key, value in case.items() if key != "mask"}
                        | dict(filename=filename, sha256=hashlib.sha256(contents).hexdigest(),
                               inside_pixels=sum(case["mask"]), boundary_pixels=sum(edge), bounds=bounds))

    sv = ["// Generated by scripts/shape_reference.py; independent geometry fixtures.",
          f"localparam integer SHAPE_WIDTH={WIDTH}, SHAPE_HEIGHT={HEIGHT};",
          f"localparam integer SHAPE_PIXELS={WIDTH * HEIGHT}, SHAPE_CASES={normal_cases};",
          f"localparam integer SHAPE_MOVE_START={names['move_square_start']};",
          f"localparam integer SHAPE_MOVE_SHIFTED={names['move_square_shifted']};",
          "function automatic string shape_case_name(input integer index);", "  begin case(index)"]
    sv += [f'    {i}:shape_case_name="{case["name"]}";' for i, case in enumerate(cases)]
    sv += ['    default:shape_case_name="invalid";', "  endcase end", "endfunction",
           "function automatic [2:0] shape_case_expected(input integer index);", "  begin case(index)"]
    sv += [f"    {i}:shape_case_expected=3'd{case['expected']};" for i, case in enumerate(cases)]
    sv += ["    default:shape_case_expected=3'd0;", "  endcase end", "endfunction",
           f"localparam integer SHAPE_LIGHT_CASES={len(light_specs)};",
           "function automatic integer shape_light_case(input integer index);", "  begin case(index)"]
    sv += [f"    {i}:shape_light_case={names[name]};" for i, (name, _, _) in enumerate(light_specs)]
    sv += ["    default:shape_light_case=0;", "  endcase end", "endfunction"]
    for field, position in [("background", 1), ("foreground", 2)]:
        sv += [f"function automatic [7:0] shape_light_{field}(input integer index);", "  begin case(index)"]
        sv += [f"    {i}:shape_light_{field}=8'd{spec[position]};"
               for i, spec in enumerate(light_specs)]
        sv += [f"    default:shape_light_{field}=0;", "  endcase end", "endfunction"]
    (OUT / "shape_cases.svh").write_text("\n".join(sv) + "\n", encoding="ascii")
    (OUT / "shape_reference.json").write_text(json.dumps(dict(
        width=WIDTH, height=HEIGHT, packed_word="bit1=independent 4-neighbour boundary, bit0=inside",
        drawing="Pixel-centre geometry; Euclidean circles; even/odd polygons; 4-neighbour erosion outlines",
        classes=dict(UNKNOWN=UNKNOWN, CIRCLE=CIRCLE, RECT=RECT, SQUARE=SQUARE, TRIANGLE=TRIANGLE, STAR=STAR),
        normal_cases=normal_cases, cases=metadata,
        light_cases=[dict(case=name, background=bg, foreground=fg) for name, bg, fg in light_specs]),
        ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"PASS shape reference: {normal_cases} geometric cases + 2 movement fixtures, "
          f"{len(light_specs)} real-pipeline lighting cases; {WIDTH}x{HEIGHT}")


if __name__ == "__main__":
    main()
