import sys
import os
import cv2
import numpy as np


if getattr(sys, "frozen", False):
    _dir = os.path.dirname(os.path.abspath(sys.executable))
    while os.path.basename(_dir).lower() in ("vision", "bin"):
        _dir = os.path.dirname(_dir)
    PROJECT_ROOT = _dir
else:
    PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def run_info_match(img_path, client_height):
    img = cv2.imread(img_path)
    if img is None:
        print(f"ERROR: Could not load image from {img_path}")
        sys.exit(1)

    script_dir = PROJECT_ROOT
    template_path = os.path.join(
        script_dir,
        "OCRimages",
        "cropped images",
        "info_button_template.png",
    )
    template = cv2.imread(template_path)
    if template is None:
        print("ERROR: Could not load info_button_template.png")
        sys.exit(1)

    reference_height = 1028
    base_scale = client_height / reference_height
    best_score = -1.0
    best_loc = (0, 0)
    best_size = (0, 0)

    # The ADB frame has a stable logical size, but this sweep tolerates a
    # recalibrated emulator and small UI-scale changes.
    for scale_mult in [1.0, 0.9, 1.1, 0.8, 1.2, 0.7, 1.3]:
        scale = base_scale * scale_mult
        width = max(1, round(template.shape[1] * scale))
        height = max(1, round(template.shape[0] * scale))
        if width > img.shape[1] or height > img.shape[0]:
            continue

        scaled = cv2.resize(
            template,
            (width, height),
            interpolation=cv2.INTER_AREA if scale < 1 else cv2.INTER_CUBIC,
        )
        result = cv2.matchTemplate(img, scaled, cv2.TM_CCOEFF_NORMED)
        _, score, _, location = cv2.minMaxLoc(result)
        if score > best_score:
            best_score = score
            best_loc = location
            best_size = (width, height)

    if best_score >= 0.60:
        width, height = best_size
        center_x = best_loc[0] + width // 2
        center_y = best_loc[1] + height // 2
        print(
            "SUCCESS: "
            f"{center_x}/{center_y}/{best_score:.4f}/"
            f"{best_loc[0]}/{best_loc[1]}/{width}/{height}"
        )
    else:
        print(f"FAILED: Best Info template score {best_score:.4f}")


def run_hammer_match(img_path, client_height):
    img = cv2.imread(img_path)
    if img is None:
        print(f"ERROR: Could not load image from {img_path}")
        sys.exit(1)

    script_dir = PROJECT_ROOT
    workspace_dir = script_dir
    template_path = os.path.join(workspace_dir, "OCRimages", "cropped images", "hammer_template_trans.png")

    template = cv2.imread(template_path)
    if template is None:
        print("ERROR: Could not load hammer_template_trans.png")
        sys.exit(1)

    REF_CLIENT_HEIGHT = 1028
    scale = client_height / REF_CLIENT_HEIGHT

    lower_magenta = np.array([250, 0, 250])
    upper_magenta = np.array([255, 5, 255])

    best_val = 0.0
    best_loc = (0, 0)
    best_template_shape = (0, 0)

    # Multi-scale sweep to match different screen resolutions / DPI scaling
    for scale_mult in [1.0, 0.85, 1.15, 0.75, 1.25]:
        s = scale * scale_mult
        new_w = int(template.shape[1] * s)
        new_h = int(template.shape[0] * s)
        if new_w < 10 or new_h < 10 or new_w > img.shape[1] or new_h > img.shape[0]:
            continue

        scaled_template = cv2.resize(template, (new_w, new_h), interpolation=cv2.INTER_CUBIC)
        scaled_magenta = cv2.inRange(scaled_template, lower_magenta, upper_magenta)
        scaled_mask = cv2.bitwise_not(scaled_magenta)

        res = cv2.matchTemplate(img, scaled_template, cv2.TM_CCOEFF_NORMED, mask=scaled_mask)
        _, max_val, _, max_loc = cv2.minMaxLoc(res)

        if max_val > best_val:
            best_val = max_val
            best_loc = max_loc
            best_template_shape = scaled_template.shape[:2]

    if best_val > 0.45:
        h_t, w_t = best_template_shape
        match_x = best_loc[0] + w_t // 2
        match_y = best_loc[1] + h_t // 2
        print(f"SUCCESS: {match_x}/{match_y}")
    else:
        print(f"FAILED (Best Match Score: {best_val:.2f})")

TARGET_GLYPH_HEIGHT = 20


def _tight_normalize_template(mask):
    ys, xs = np.where(mask > 0)
    if len(ys) == 0:
        return mask
    tight = mask[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    th, tw = tight.shape
    if th == TARGET_GLYPH_HEIGHT:
        return tight.copy()
    nw = max(1, round(tw * TARGET_GLYPH_HEIGHT / th))
    interp = cv2.INTER_AREA if th > TARGET_GLYPH_HEIGHT else cv2.INTER_CUBIC
    resized = cv2.resize(tight * 255, (nw, TARGET_GLYPH_HEIGHT), interpolation=interp)
    return (resized >= 128).astype(np.uint8)


def _glyph_iou(comp_mask, tmpl):
    ch, cw = comp_mask.shape
    if ch == 0 or cw == 0:
        return 0.0
    nw = max(1, round(cw * TARGET_GLYPH_HEIGHT / ch))
    tw = tmpl.shape[1]
    if abs(nw - tw) > max(6, round(tw * 0.65)):
        return 0.0
    interp = cv2.INTER_AREA if ch > TARGET_GLYPH_HEIGHT else cv2.INTER_CUBIC
    scaled = (cv2.resize(comp_mask * 255, (nw, TARGET_GLYPH_HEIGHT), interpolation=interp) >= 128).astype(np.uint8)
    t_ones = float(tmpl.sum())
    s_ones = float(scaled.sum())
    if t_ones == 0.0 or s_ones == 0.0:
        return 0.0
    canvas_w = max(nw, tw) + 4
    canvas_h = TARGET_GLYPH_HEIGHT + 4
    t_canvas = np.zeros((canvas_h, canvas_w), dtype=np.uint8)
    tx0 = (canvas_w - tw) // 2
    t_canvas[2:2 + TARGET_GLYPH_HEIGHT, tx0:tx0 + tw] = tmpl
    sx_base = (canvas_w - nw) // 2
    best = 0.0
    for dy in (-1, 0, 1):
        sy0 = 2 + dy
        for dx in (-2, -1, 0, 1, 2):
            sx0 = sx_base + dx
            if sx0 < 0 or sx0 + nw > canvas_w or sy0 < 0 or sy0 + TARGET_GLYPH_HEIGHT > canvas_h:
                continue
            inter = float((t_canvas[sy0:sy0 + TARGET_GLYPH_HEIGHT, sx0:sx0 + nw] & scaled).sum())
            score = inter / (s_ones + t_ones - inter)
            if score > best:
                best = score
    return best


def _extract_side_glyph(mask, labels, slash_lbl, sx, sy, sw, sh, side):
    h, w = mask.shape
    y_pad = max(2, round(sh * 0.12))
    y0 = max(0, sy - y_pad)
    y1 = min(h, sy + sh + y_pad)
    if side == "left":
        x0 = max(0, sx - round(sh * 1.25))
        x1 = min(w, sx + round(sw * 0.35))
    else:
        x0 = max(0, sx + round(sw * 0.65))
        x1 = min(w, sx + sw + round(sh * 1.25))
    if x1 <= x0 or y1 <= y0:
        return None
    sub = ((mask[y0:y1, x0:x1] > 0) & (labels[y0:y1, x0:x1] != slash_lbl)).astype(np.uint8)
    num, slbls, sstats, _ = cv2.connectedComponentsWithStats(sub, connectivity=8)
    parts = []
    min_part_h = max(4, round(sh * 0.50))
    for lbl in range(1, num):
        px, py, pw, ph, area = sstats[lbl]
        if ph < min_part_h or area < 6:
            continue
        parts.append((px, py, pw, ph, lbl))
    if not parts:
        return None
    if side == "left":
        parts.sort(key=lambda p: -(p[0] + p[2]))
    else:
        parts.sort(key=lambda p: p[0])
    chosen = [parts[0]]
    min_x, max_x = parts[0][0], parts[0][0] + parts[0][2]
    max_gap = max(3, round(sh * 0.22))
    max_width = round(sh * 1.15)
    for part in parts[1:]:
        px0, px1 = part[0], part[0] + part[2]
        gap = (min_x - px1) if side == "left" else (px0 - max_x)
        new_w = max(max_x, px1) - min(min_x, px0)
        if gap <= max_gap and new_w <= max_width:
            chosen.append(part)
            min_x = min(min_x, px0)
            max_x = max(max_x, px1)
    glyph = np.zeros_like(sub)
    for part in chosen:
        glyph[slbls == part[4]] = 1
    ys, xs = np.where(glyph > 0)
    if len(ys) == 0:
        return None
    return glyph[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def read_fraction_ocr(img, mode):
    if mode not in ("builders", "lab"):
        raise ValueError("Unsupported fraction mode: " + mode)
    if img is None or img.shape[0] == 0 or img.shape[1] == 0:
        return None
    template_dir = os.path.join(PROJECT_ROOT, "OCRimages", "cropped images")
    templates = {}
    for name in ["slash"] + [str(digit) for digit in range(8)]:
        template = cv2.imread(os.path.join(template_dir, name + ".png"), cv2.IMREAD_UNCHANGED)
        if template is None or template.ndim != 3 or template.shape[2] != 4:
            raise ValueError("Missing alpha template: " + name)
        templates[name] = _tight_normalize_template((template[:, :, 3] > 128).astype(np.uint8))

    h0, w0 = img.shape[:2]
    if h0 < 56:
        scale = 56.0 / h0
        work = cv2.resize(img, (max(1, round(w0 * scale)), 56), interpolation=cv2.INTER_CUBIC)
    else:
        work = img
    h, w = work.shape[:2]
    gray = cv2.cvtColor(work, cv2.COLOR_BGR2GRAY)
    contrast = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(4, 4)).apply(gray)
    # Counts are white; suppress colored portraits, hammer art and overlay borders.
    neutral = cv2.cvtColor(work, cv2.COLOR_BGR2HSV)[:, :, 1] <= 90
    free_digits = range(3) if mode == "lab" else range(8)
    total_digits = range(1, 3) if mode == "lab" else range(1, 8)
    min_slash_h = max(8, round(h * 0.22))
    max_slash_h = round(h * 0.85)

    best = None
    for variant, source in [("grayscale", gray), ("contrast", contrast)]:
        for threshold in [210, 190, 170, 150, 130]:
            mask = ((source >= threshold) & neutral).astype(np.uint8)
            num, labels, stats, centroids = cv2.connectedComponentsWithStats(mask, connectivity=8)
            for lbl in range(1, num):
                sx, sy, sw, sh, _ = stats[lbl]
                if sh < min_slash_h or sh > max_slash_h:
                    continue
                if sw < 4 or sw > round(sh * 1.10):
                    continue
                cx = float(centroids[lbl][0])
                if cx < w * 0.18 or cx > w * 0.82:
                    continue
                smask = (labels[sy:sy + sh, sx:sx + sw] == lbl).astype(np.uint8)
                slash_score = _glyph_iou(smask, templates["slash"])
                if slash_score < 0.45:
                    continue
                lglyph = _extract_side_glyph(mask, labels, lbl, sx, sy, sw, sh, "left")
                rglyph = _extract_side_glyph(mask, labels, lbl, sx, sy, sw, sh, "right")
                if lglyph is None or rglyph is None:
                    continue
                free, free_score = max(
                    ((digit, _glyph_iou(lglyph, templates[str(digit)])) for digit in free_digits),
                    key=lambda item: item[1],
                )
                total, total_score = max(
                    ((digit, _glyph_iou(rglyph, templates[str(digit)])) for digit in total_digits),
                    key=lambda item: item[1],
                )
                if free_score < 0.45 or total_score < 0.45 or free > total:
                    continue
                center_penalty = abs(cx - w * 0.5) / w * 0.15
                score = slash_score + free_score + total_score - center_penalty
                if best is None or score > best["score"]:
                    best = {
                        "free": free,
                        "total": total,
                        "score": score,
                        "variant": variant,
                        "threshold": threshold,
                        "height": h,
                        "mask": mask * 255,
                    }
    return best


def run_fraction_ocr(img_path, client_height, mode):
    img = cv2.imread(img_path)
    if img is None:
        print(f"ERROR: Could not load image from {img_path}")
        sys.exit(1)
    try:
        result = read_fraction_ocr(img, mode)
    except ValueError as error:
        print("ERROR: " + str(error))
        sys.exit(1)
    if result is None:
        print("FAILED: No contrast/threshold pass yielded a valid count")
        return
    diagnostic_dir = os.path.join(PROJECT_ROOT, "scratch")
    os.makedirs(diagnostic_dir, exist_ok=True)
    cv2.imwrite(os.path.join(diagnostic_dir, f"availability_{mode}_ocr.png"), result["mask"])
    cv2.imwrite(os.path.join(diagnostic_dir, f"availability_{mode}_crop.png"), img)
    print(f"SUCCESS: {result['free']}/{result['total']}")
    print(f"PREPROCESS: {result['variant']}, binary={result['threshold']}, height={result['height']}, score={result['score']:.3f}")


def run_upgrade_contrast(img_path):
    img = cv2.imread(img_path)
    if img is None:
        raise ValueError(f"Could not load image from {img_path}")
    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    contrast = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8)).apply(gray)
    output_path = os.path.splitext(img_path)[0] + "_contrast.png"
    if not cv2.imwrite(output_path, contrast):
        raise OSError(f"Could not write contrast image to {output_path}")
    # White lettering has black outlines that CLAHE can merge into the drawer.
    text_path = os.path.splitext(img_path)[0] + "_text.png"
    if not cv2.imwrite(text_path, cv2.threshold(gray, 200, 255, cv2.THRESH_BINARY_INV)[1]):
        raise OSError(f"Could not write text image to {text_path}")
    print("SUCCESS: " + output_path)


def main():
    if len(sys.argv) < 4:
        print("ERROR: Missing arguments. Usage: vision_hook.py <mode> <image_path> <client_height>")
        sys.exit(1)

    mode = sys.argv[1]
    img_path = sys.argv[2]
    client_height = int(sys.argv[3])

    if mode == "upgrade_contrast":
        run_upgrade_contrast(img_path)
    elif mode == "hammer":
        run_hammer_match(img_path, client_height)
    elif mode == "info":
        run_info_match(img_path, client_height)
    elif mode == "lab":
        run_fraction_ocr(img_path, client_height, "lab")
    elif mode == "builders":
        run_fraction_ocr(img_path, client_height, "builders")
    else:
        print(f"ERROR: Unknown mode '{mode}'")
        sys.exit(1)

if __name__ == "__main__":
    main()
