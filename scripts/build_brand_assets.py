import os
import sys
import numpy as np
from PIL import Image, ImageDraw

def find_all_contours(binary_mask):
    pad = np.pad(binary_mask, 1, mode='constant', constant_values=False)
    h, w = pad.shape
    visited = np.zeros_like(pad, dtype=bool)
    contours = []
    dirs = [(-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1)]
    for r in range(1, h - 1):
        for c in range(1, w - 1):
            if pad[r, c] and not pad[r, c - 1] and not visited[r, c]:
                curr = (r, c)
                b_dir = 6
                contour = [curr]
                visited[r, c] = True
                start = curr
                prev_b = b_dir
                while True:
                    found = False
                    start_search = (prev_b + 2) % 8 if prev_b % 2 == 0 else (prev_b + 1) % 8
                    for i in range(8):
                        d_idx = (start_search + i) % 8
                        dr, dc = dirs[d_idx]
                        nr, nc = curr[0] + dr, curr[1] + dc
                        if 0 <= nr < h and 0 <= nc < w and pad[nr, nc]:
                            curr = (nr, nc)
                            prev_b = (d_idx + 4) % 8
                            found = True
                            break
                    if not found or curr == start or len(contour) > 20000:
                        break
                    contour.append(curr)
                    visited[curr[0], curr[1]] = True
                if len(contour) > 8:
                    contours.append([(pt[1] - 1, pt[0] - 1) for pt in contour])
    return contours

def rdp(points, epsilon):
    if len(points) < 3:
        return points
    start = np.array(points[0], dtype=float)
    end = np.array(points[-1], dtype=float)
    line_vec = end - start
    line_len = np.linalg.norm(line_vec)
    pts = np.array(points, dtype=float)
    if line_len == 0:
        dists = np.linalg.norm(pts - start, axis=1)
    else:
        line_unit = line_vec / line_len
        vecs = pts - start
        proj = np.dot(vecs, line_unit)[:, None] * line_unit
        perp = vecs - proj
        dists = np.linalg.norm(perp, axis=1)
    max_idx = np.argmax(dists)
    max_dist = dists[max_idx]
    if max_dist > epsilon:
        left = rdp(points[:max_idx + 1], epsilon)
        right = rdp(points[max_idx:], epsilon)
        return left[:-1] + right
    else:
        return [points[0], points[-1]]

def points_to_svg_path(points_list, dx=0, dy=0, scale=1.0):
    parts = []
    for pts in points_list:
        if len(pts) < 3:
            continue
        p0 = pts[0]
        cmd = [f"M {(p0[0] + dx) * scale:.2f} {(p0[1] + dy) * scale:.2f}"]
        for p in pts[1:]:
            cmd.append(f"L {(p[0] + dx) * scale:.2f} {(p[1] + dy) * scale:.2f}")
        cmd.append("Z")
        parts.append(" ".join(cmd))
    return " ".join(parts)

def main():
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    ref_path = r'C:/Users/rishi/.gemini/antigravity/brain/88a283d9-39ac-4a12-9f93-951db9e394ca/.user_uploaded/media_1792426524759_edeadf1b.jpg'
    
    if not os.path.exists(ref_path):
        # fallback to first uploaded image
        ref_path = r'C:/Users/rishi/.gemini/antigravity/brain/88a283d9-39ac-4a12-9f93-951db9e394ca/.user_uploaded/media_1792425829646_f26a3238.jpg'

    print(f"Loading reference image from: {ref_path}")
    src_img = Image.open(ref_path)
    arr = np.array(src_img, dtype=float)

    NAVY_HEX = "#0A1B2D"
    ORANGE_HEX = "#DE5415"
    NAVY = np.array([10, 27, 45], dtype=float)
    ORANGE = np.array([222, 84, 21], dtype=float)

    # 1. Precise extraction of Symbol
    crop_sym = arr[295:600, 198:482]
    bright_sym = np.mean(crop_sym, axis=2)
    is_orange_sym = (crop_sym[:, :, 0] > 120) & (crop_sym[:, :, 1] > 30) & (crop_sym[:, :, 2] < 120) & (crop_sym[:, :, 0] > crop_sym[:, :, 2] + 40)
    is_navy_sym = (bright_sym < 170) & (~is_orange_sym)
    hole_sym = (bright_sym > 215) & (np.arange(crop_sym.shape[0])[:, None] > 230) & (np.arange(crop_sym.shape[1])[None, :] > 215)
    is_orange_sym[hole_sym] = False

    h_s, w_s, _ = crop_sym.shape
    rgba_sym = np.zeros((h_s, w_s, 4), dtype=np.uint8)
    bg_sym = 242.0

    navy_alpha_s = np.clip((bg_sym - bright_sym) / (bg_sym - np.mean(NAVY)), 0.0, 1.0)
    navy_alpha_s[~is_navy_sym] = 0.0

    orange_alpha_s = np.clip((bg_sym - crop_sym[:, :, 2]) / (bg_sym - ORANGE[2]), 0.0, 1.0)
    orange_alpha_s[~is_orange_sym] = 0.0

    n_act_s = navy_alpha_s > 0.03
    rgba_sym[n_act_s, 0] = int(NAVY[0])
    rgba_sym[n_act_s, 1] = int(NAVY[1])
    rgba_sym[n_act_s, 2] = int(NAVY[2])
    rgba_sym[n_act_s, 3] = (navy_alpha_s[n_act_s] * 255).astype(np.uint8)

    o_act_s = orange_alpha_s > 0.03
    rgba_sym[o_act_s, 0] = int(ORANGE[0])
    rgba_sym[o_act_s, 1] = int(ORANGE[1])
    rgba_sym[o_act_s, 2] = int(ORANGE[2])
    rgba_sym[o_act_s, 3] = (orange_alpha_s[o_act_s] * 255).astype(np.uint8)

    img_sym = Image.fromarray(rgba_sym, 'RGBA')
    bbox_sym = img_sym.getbbox()
    img_sym_tight = img_sym.crop(bbox_sym)

    # 2. Precise extraction of Wordmark
    crop_text = arr[712:816, 120:572]
    bright_text = np.mean(crop_text, axis=2)
    is_orange_text = (crop_text[:, :, 0] > 120) & (crop_text[:, :, 1] > 30) & (crop_text[:, :, 2] < 120) & (crop_text[:, :, 0] > crop_text[:, :, 2] + 40) & (np.arange(crop_text.shape[1])[None, :] > 165)
    is_navy_text = (bright_text < 170) & (~is_orange_text) & (np.arange(crop_text.shape[1])[None, :] < 185)
    hole_text = (bright_text > 210)
    is_orange_text[hole_text] = False
    is_navy_text[hole_text] = False

    h_t, w_t, _ = crop_text.shape
    rgba_text = np.zeros((h_t, w_t, 4), dtype=np.uint8)
    bg_text = 232.0

    navy_alpha_t = np.clip((bg_text - bright_text) / (bg_text - np.mean(NAVY)), 0.0, 1.0)
    navy_alpha_t[~is_navy_text] = 0.0

    orange_alpha_t = np.clip((bg_text - crop_text[:, :, 2]) / (bg_text - ORANGE[2]), 0.0, 1.0)
    orange_alpha_t[~is_orange_text] = 0.0

    n_act_t = navy_alpha_t > 0.03
    rgba_text[n_act_t, 0] = int(NAVY[0])
    rgba_text[n_act_t, 1] = int(NAVY[1])
    rgba_text[n_act_t, 2] = int(NAVY[2])
    rgba_text[n_act_t, 3] = (navy_alpha_t[n_act_t] * 255).astype(np.uint8)

    o_act_t = orange_alpha_t > 0.03
    rgba_text[o_act_t, 0] = int(ORANGE[0])
    rgba_text[o_act_t, 1] = int(ORANGE[1])
    rgba_text[o_act_t, 2] = int(ORANGE[2])
    rgba_text[o_act_t, 3] = (orange_alpha_t[o_act_t] * 255).astype(np.uint8)

    img_text = Image.fromarray(rgba_text, 'RGBA')
    bbox_text = img_text.getbbox()
    img_text_tight = img_text.crop(bbox_text)

    # 3. Create Vector Contours
    # House
    h_mask = (arr[:, :, 0] < 45) & (arr[:, :, 1] < 55) & (arr[:, :, 2] < 75) & (np.arange(1024)[:, None] < 650)
    h_cnts = find_all_contours(h_mask)
    h_simp = [rdp(c + [c[0]], 0.9) for c in h_cnts]

    # Wrench
    w_mask = (arr[:, :, 0] > 170) & (arr[:, :, 1] > 55) & (arr[:, :, 1] < 130) & (arr[:, :, 2] < 60) & (np.arange(1024)[:, None] < 650)
    w_cnts = find_all_contours(w_mask)
    w_simp = [rdp(c + [c[0]], 0.9) for c in w_cnts]

    # Fix
    f_mask = (arr[:, :, 0] < 50) & (arr[:, :, 1] < 60) & (arr[:, :, 2] < 80) & (np.arange(1024)[:, None] > 680)
    f_cnts = find_all_contours(f_mask)
    f_simp = [rdp(c + [c[0]], 0.8) for c in f_cnts]

    # Karo
    k_mask = (arr[:, :, 0] > 170) & (arr[:, :, 1] > 55) & (arr[:, :, 1] < 130) & (arr[:, :, 2] < 60) & (np.arange(1024)[:, None] > 680)
    k_cnts = find_all_contours(k_mask)
    k_simp = [rdp(c + [c[0]], 0.8) for c in k_cnts]

    # Calculate Symbol Bounds in original image coords
    sym_min_x = 202
    sym_min_y = 300
    sym_w = 275
    sym_h = 294

    text_min_x = 125
    text_min_y = 716
    text_w = 441
    text_h = 96

    branding_dir = os.path.join(repo_root, "assets", "branding")
    os.makedirs(branding_dir, exist_ok=True)

    # --- SVG 1: Symbol Only (512x512) ---
    # Center symbol in 512x512, scaled to fit comfortably (target height 380)
    scale_sym = 380.0 / sym_h
    scaled_sym_w = sym_w * scale_sym
    scaled_sym_h = sym_h * scale_sym
    offset_x = (512 - scaled_sym_w) / 2.0 / scale_sym - sym_min_x
    offset_y = (512 - scaled_sym_h) / 2.0 / scale_sym - sym_min_y

    h_path_sym = points_to_svg_path(h_simp, dx=offset_x, dy=offset_y, scale=scale_sym)
    w_path_sym = points_to_svg_path(w_simp, dx=offset_x, dy=offset_y, scale=scale_sym)

    svg_symbol = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="100%" height="100%">
  <path d="{h_path_sym}" fill="{NAVY_HEX}" />
  <path d="{w_path_sym}" fill="{ORANGE_HEX}" fill-rule="evenodd" />
</svg>"""
    with open(os.path.join(branding_dir, "fixkaro_symbol.svg"), "w", encoding="utf-8") as f:
        f.write(svg_symbol)
    print("Created: fixkaro_symbol.svg")

    # --- SVG 2: Primary Stacked Logo (600x700) ---
    # Symbol on top, wordmark below
    # Symbol width ~ 275, text width ~ 441
    # Center text at x=300 (offset text so center is at 300)
    # text center in orig is 125 + 441/2 = 345.5 -> dx = 300 - 345.5 = -45.5
    # sym center in orig is 202 + 275/2 = 339.5 -> dx = 300 - 339.5 = -39.5
    # y: sym top at 60, height ~ 294 -> sym bottom at 354
    # text top at 420, height ~ 96 -> text bottom at 516
    h_path_prim = points_to_svg_path(h_simp, dx=-39.5, dy=-240.0, scale=1.0)
    w_path_prim = points_to_svg_path(w_simp, dx=-39.5, dy=-240.0, scale=1.0)
    f_path_prim = points_to_svg_path(f_simp, dx=-45.5, dy=-296.0, scale=1.0)
    k_path_prim = points_to_svg_path(k_simp, dx=-45.5, dy=-296.0, scale=1.0)

    svg_primary = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 620" width="100%" height="100%">
  <!-- FixKaro Symbol -->
  <path d="{h_path_prim}" fill="{NAVY_HEX}" />
  <path d="{w_path_prim}" fill="{ORANGE_HEX}" fill-rule="evenodd" />
  <!-- FixKaro Wordmark -->
  <path d="{f_path_prim}" fill="{NAVY_HEX}" />
  <path d="{k_path_prim}" fill="{ORANGE_HEX}" fill-rule="evenodd" />
</svg>"""
    with open(os.path.join(branding_dir, "fixkaro_logo_primary.svg"), "w", encoding="utf-8") as f:
        f.write(svg_primary)
    print("Created: fixkaro_logo_primary.svg")

    # --- SVG 3: Horizontal Logo (760x180) ---
    # Symbol on left (scaled height = 120), Text on right (scaled height = 90)
    h_target = 130.0
    s_scale = h_target / sym_h
    t_scale = 100.0 / text_h
    
    # Sym x: margin 40 -> 40 to 40 + sym_w*s_scale (~162)
    # Text x: 195 -> 195 to 195 + text_w*t_scale (~655)
    # Sym y: center at 90 -> top at 90 - 65 = 25
    # Text y: center at 90 -> top at 90 - 50 = 40
    
    h_path_horiz = points_to_svg_path(h_simp, dx=40.0/s_scale - sym_min_x, dy=25.0/s_scale - sym_min_y, scale=s_scale)
    w_path_horiz = points_to_svg_path(w_simp, dx=40.0/s_scale - sym_min_x, dy=25.0/s_scale - sym_min_y, scale=s_scale)
    f_path_horiz = points_to_svg_path(f_simp, dx=195.0/t_scale - text_min_x, dy=40.0/t_scale - text_min_y, scale=t_scale)
    k_path_horiz = points_to_svg_path(k_simp, dx=195.0/t_scale - text_min_x, dy=40.0/t_scale - text_min_y, scale=t_scale)

    svg_horiz = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 720 180" width="100%" height="100%">
  <!-- Symbol -->
  <path d="{h_path_horiz}" fill="{NAVY_HEX}" />
  <path d="{w_path_horiz}" fill="{ORANGE_HEX}" fill-rule="evenodd" />
  <!-- Wordmark -->
  <path d="{f_path_horiz}" fill="{NAVY_HEX}" />
  <path d="{k_path_horiz}" fill="{ORANGE_HEX}" fill-rule="evenodd" />
</svg>"""
    with open(os.path.join(branding_dir, "fixkaro_logo_horizontal.svg"), "w", encoding="utf-8") as f:
        f.write(svg_horiz)
    print("Created: fixkaro_logo_horizontal.svg")

    # =========================================================================
    # High-Resolution Master PNGs (Crisp, Supersampled, Transparent)
    # =========================================================================
    
    # Upscale tight elements cleanly by 4x for master creation
    sym_4x = img_sym_tight.resize((img_sym_tight.width * 4, img_sym_tight.height * 4), Image.Resampling.LANCZOS)
    text_4x = img_text_tight.resize((img_text_tight.width * 4, img_text_tight.height * 4), Image.Resampling.LANCZOS)

    # 1. fixkaro_symbol.png (1024x1024, transparent)
    symbol_master = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    # Target symbol height: 760
    sym_tgt_h = 760
    sym_tgt_w = int(sym_4x.width * (sym_tgt_h / sym_4x.height))
    sym_placed = sym_4x.resize((sym_tgt_w, sym_tgt_h), Image.Resampling.LANCZOS)
    symbol_master.paste(sym_placed, ((1024 - sym_tgt_w) // 2, (1024 - sym_tgt_h) // 2), sym_placed)
    symbol_master.save(os.path.join(branding_dir, "fixkaro_symbol.png"))
    print("Created: fixkaro_symbol.png (1024x1024)")

    # 2. fixkaro_symbol_squircle.png (1024x1024, clean white squircle tile)
    squircle_master = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    draw_sq = ImageDraw.Draw(squircle_master)
    # Draw rounded squircle rectangle with 22% corner radius
    pad = 48
    draw_sq.rounded_rectangle([pad, pad, 1024 - pad, 1024 - pad], radius=210, fill=(255, 255, 255, 255))
    # Paste symbol inside squircle
    sym_sq_h = 620
    sym_sq_w = int(sym_4x.width * (sym_sq_h / sym_4x.height))
    sym_sq_placed = sym_4x.resize((sym_sq_w, sym_sq_h), Image.Resampling.LANCZOS)
    squircle_master.paste(sym_sq_placed, ((1024 - sym_sq_w) // 2, (1024 - sym_sq_h) // 2), sym_sq_placed)
    squircle_master.save(os.path.join(branding_dir, "fixkaro_symbol_squircle.png"))
    print("Created: fixkaro_symbol_squircle.png (1024x1024)")

    # 3. fixkaro_logo_primary.png (1200x1400, transparent stacked)
    primary_master = Image.new("RGBA", (1200, 1400), (0, 0, 0, 0))
    sym_p_h = 620
    sym_p_w = int(sym_4x.width * (sym_p_h / sym_4x.height))
    sym_p = sym_4x.resize((sym_p_w, sym_p_h), Image.Resampling.LANCZOS)
    
    text_p_w = 980
    text_p_h = int(text_4x.height * (text_p_w / text_4x.width))
    text_p = text_4x.resize((text_p_w, text_p_h), Image.Resampling.LANCZOS)
    
    total_h = sym_p_h + 100 + text_p_h
    start_y = (1400 - total_h) // 2
    primary_master.paste(sym_p, ((1200 - sym_p_w) // 2, start_y), sym_p)
    primary_master.paste(text_p, ((1200 - text_p_w) // 2, start_y + sym_p_h + 100), text_p)
    primary_master.save(os.path.join(branding_dir, "fixkaro_logo_primary.png"))
    print("Created: fixkaro_logo_primary.png (1200x1400)")

    # 4. fixkaro_logo_horizontal.png (1200x360, transparent horizontal)
    horiz_master = Image.new("RGBA", (1200, 360), (0, 0, 0, 0))
    sym_h_h = 240
    sym_h_w = int(sym_4x.width * (sym_h_h / sym_4x.height))
    sym_h_img = sym_4x.resize((sym_h_w, sym_h_h), Image.Resampling.LANCZOS)

    text_h_h = 175
    text_h_w = int(text_4x.width * (text_h_h / text_4x.height))
    text_h_img = text_4x.resize((text_h_w, text_h_h), Image.Resampling.LANCZOS)

    gap = 48
    content_w = sym_h_w + gap + text_h_w
    start_x = (1200 - content_w) // 2
    horiz_master.paste(sym_h_img, (start_x, (360 - sym_h_h) // 2), sym_h_img)
    horiz_master.paste(text_h_img, (start_x + sym_h_w + gap, (360 - text_h_h) // 2), text_h_img)
    horiz_master.save(os.path.join(branding_dir, "fixkaro_logo_horizontal.png"))
    print("Created: fixkaro_logo_horizontal.png (1200x360)")

    # 5. Android Adaptive Icons (432x432, safe zone 260)
    adaptive_fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    fg_h = 220
    fg_w = int(sym_4x.width * (fg_h / sym_4x.height))
    fg_placed = sym_4x.resize((fg_w, fg_h), Image.Resampling.LANCZOS)
    adaptive_fg.paste(fg_placed, ((432 - fg_w) // 2, (432 - fg_h) // 2), fg_placed)
    adaptive_fg.save(os.path.join(branding_dir, "fixkaro_icon_foreground.png"))

    adaptive_bg = Image.new("RGBA", (432, 432), (255, 255, 255, 255))
    adaptive_bg.save(os.path.join(branding_dir, "fixkaro_icon_background.png"))
    print("Created: adaptive icon foreground & background")

    # =========================================================================
    # Android Launcher Mipmaps (Customer, Worker, Main)
    # =========================================================================
    densities = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }

    target_flavors = ["main", "customer", "worker"]
    for flavor in target_flavors:
        for folder, size in densities.items():
            dir_path = os.path.join(repo_root, "android", "app", "src", flavor, "res", folder)
            os.makedirs(dir_path, exist_ok=True)
            icon_resized = squircle_master.resize((size, size), Image.Resampling.LANCZOS)
            out_file = os.path.join(dir_path, "ic_launcher.png")
            icon_resized.save(out_file)
    print("Created all Android mipmap launcher icons for main, customer, worker.")

    # Android Native Splash Image
    splash_dir = os.path.join(repo_root, "android", "app", "src", "main", "res", "drawable")
    os.makedirs(splash_dir, exist_ok=True)
    splash_img = squircle_master.resize((384, 384), Image.Resampling.LANCZOS)
    splash_img.save(os.path.join(splash_dir, "launch_image.png"))
    print("Created: android/app/src/main/res/drawable/launch_image.png")

    # =========================================================================
    # Web Icons & Favicon
    # =========================================================================
    web_dir = os.path.join(repo_root, "web")
    web_icons_dir = os.path.join(web_dir, "icons")
    os.makedirs(web_icons_dir, exist_ok=True)

    # Favicon
    fav = squircle_master.resize((64, 64), Image.Resampling.LANCZOS)
    fav.save(os.path.join(web_dir, "favicon.png"))

    # Icon-192, Icon-512
    icon192 = squircle_master.resize((192, 192), Image.Resampling.LANCZOS)
    icon192.save(os.path.join(web_icons_dir, "Icon-192.png"))

    icon512 = squircle_master.resize((512, 512), Image.Resampling.LANCZOS)
    icon512.save(os.path.join(web_icons_dir, "Icon-512.png"))

    # Maskable icons (with white margin padding)
    mask192 = Image.new("RGBA", (192, 192), (255, 255, 255, 255))
    inner192 = squircle_master.resize((150, 150), Image.Resampling.LANCZOS)
    mask192.paste(inner192, (21, 21), inner192)
    mask192.save(os.path.join(web_icons_dir, "Icon-maskable-192.png"))

    mask512 = Image.new("RGBA", (512, 512), (255, 255, 255, 255))
    inner512 = squircle_master.resize((400, 400), Image.Resampling.LANCZOS)
    mask512.paste(inner512, (56, 56), inner512)
    mask512.save(os.path.join(web_icons_dir, "Icon-maskable-512.png"))
    print("Created Web favicon and PWA icons.")

    print("\n--- ALL BRANDING ASSETS GENERATED SUCCESSFULLY ---")

if __name__ == "__main__":
    main()
