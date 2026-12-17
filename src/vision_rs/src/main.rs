use image::{imageops, DynamicImage, GrayImage, ImageReader, RgbImage};
use std::collections::HashMap;
use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process;

fn project_root() -> PathBuf {
    if let Ok(exe) = env::current_exe() {
        let mut dir = exe.parent().map(Path::to_path_buf).unwrap_or_default();
        for _ in 0..6 {
            if dir.join("OCRimages").is_dir() {
                return dir;
            }
            if let Some(parent) = dir.parent() {
                dir = parent.to_path_buf();
            } else {
                break;
            }
        }
        if let Some(exe_dir) = exe.parent() {
            let mut d = exe_dir.to_path_buf();
            while let Some(name) = d.file_name().and_then(|s| s.to_str()) {
                let lower = name.to_ascii_lowercase();
                if lower == "bin" || lower == "vision" {
                    if let Some(p) = d.parent() {
                        d = p.to_path_buf();
                        continue;
                    }
                }
                break;
            }
            return d;
        }
    }
    env::current_dir().unwrap_or_else(|_| PathBuf::from("."))
}

fn load_image(path: &Path) -> Result<DynamicImage, String> {
    ImageReader::open(path)
        .map_err(|e| format!("Could not open {}: {}", path.display(), e))?
        .with_guessed_format()
        .map_err(|e| format!("Could not guess format for {}: {}", path.display(), e))?
        .decode()
        .map_err(|e| format!("Could not decode {}: {}", path.display(), e))
}

#[inline]
fn rgb_to_gray_u8(r: u8, g: u8, b: u8) -> u8 {
    // Exact OpenCV COLOR_BGR2GRAY weights: 0.299 R + 0.587 G + 0.114 B
    let v = (0.299 * r as f32 + 0.587 * g as f32 + 0.114 * b as f32).round();
    v.clamp(0.0, 255.0) as u8
}

fn rgb_to_gray(rgb: &RgbImage) -> GrayImage {
    let (w, h) = rgb.dimensions();
    let mut out = GrayImage::new(w, h);
    let src = rgb.as_raw();
    let dst = out.as_mut();
    for i in 0..(w as usize * h as usize) {
        let idx = i * 3;
        dst[i] = rgb_to_gray_u8(src[idx], src[idx + 1], src[idx + 2]);
    }
    out
}

/// Contrast Limited Adaptive Histogram Equalization (OpenCV-compatible CLAHE).
fn clahe_gray(gray: &GrayImage, clip_limit: f32, tiles_x: usize, tiles_y: usize) -> GrayImage {
    let w = gray.width() as usize;
    let h = gray.height() as usize;
    if w == 0 || h == 0 {
        return gray.clone();
    }
    let tx_count = tiles_x.max(1);
    let ty_count = tiles_y.max(1);

    let x_bounds: Vec<usize> = (0..=tx_count).map(|i| i * w / tx_count).collect();
    let y_bounds: Vec<usize> = (0..=ty_count).map(|i| i * h / ty_count).collect();

    let mut luts = vec![[0u8; 256]; tx_count * ty_count];
    let src = gray.as_raw();

    for ty in 0..ty_count {
        let y0 = y_bounds[ty];
        let y1 = y_bounds[ty + 1];
        for tx in 0..tx_count {
            let x0 = x_bounds[tx];
            let x1 = x_bounds[tx + 1];
            let area = (x1.saturating_sub(x0)) * (y1.saturating_sub(y0));
            if area == 0 {
                let lut = &mut luts[ty * tx_count + tx];
                for v in 0..256 {
                    lut[v] = v as u8;
                }
                continue;
            }
            let mut hist = [0u32; 256];
            for y in y0..y1 {
                let row = y * w;
                for x in x0..x1 {
                    hist[src[row + x] as usize] += 1;
                }
            }

            let limit = ((clip_limit * area as f32 / 256.0).max(1.0)) as u32;
            let mut clipped: u32 = 0;
            for count in hist.iter_mut() {
                if *count > limit {
                    clipped += *count - limit;
                    *count = limit;
                }
            }
            let redist = clipped / 256;
            let residual = (clipped % 256) as usize;
            for count in hist.iter_mut() {
                *count += redist;
            }
            if residual > 0 {
                let step = (256 / residual).max(1);
                let mut idx = 0usize;
                for _ in 0..residual {
                    hist[idx % 256] += 1;
                    idx += step;
                }
            }

            let scale = 255.0 / area as f32;
            let mut sum = 0u32;
            let lut = &mut luts[ty * tx_count + tx];
            for v in 0..256 {
                sum += hist[v];
                lut[v] = (sum as f32 * scale).round().clamp(0.0, 255.0) as u8;
            }
        }
    }

    let x_centers: Vec<f32> = (0..tx_count)
        .map(|i| (x_bounds[i] + x_bounds[i + 1]) as f32 * 0.5)
        .collect();
    let y_centers: Vec<f32> = (0..ty_count)
        .map(|i| (y_bounds[i] + y_bounds[i + 1]) as f32 * 0.5)
        .collect();

    let mut out = GrayImage::new(w as u32, h as u32);
    let dst = out.as_mut();

    for y in 0..h {
        let fy = y as f32 + 0.5;
        let (ty0, ty1, wy) = find_interp_indices(fy, &y_centers);
        let row = y * w;
        for x in 0..w {
            let fx = x as f32 + 0.5;
            let (tx0, tx1, wx) = find_interp_indices(fx, &x_centers);
            let pix = src[row + x] as usize;

            let v00 = luts[ty0 * tx_count + tx0][pix] as f32;
            let v10 = luts[ty0 * tx_count + tx1][pix] as f32;
            let v01 = luts[ty1 * tx_count + tx0][pix] as f32;
            let v11 = luts[ty1 * tx_count + tx1][pix] as f32;

            let top = v00 + (v10 - v00) * wx;
            let bot = v01 + (v11 - v01) * wx;
            let val = top + (bot - top) * wy;
            dst[row + x] = val.round().clamp(0.0, 255.0) as u8;
        }
    }
    out
}

#[inline]
fn find_interp_indices(pos: f32, centers: &[f32]) -> (usize, usize, f32) {
    let n = centers.len();
    if n <= 1 || pos <= centers[0] {
        return (0, 0, 0.0);
    }
    if pos >= centers[n - 1] {
        return (n - 1, n - 1, 0.0);
    }
    let mut i = 0;
    while i + 1 < n && centers[i + 1] < pos {
        i += 1;
    }
    let denom = (centers[i + 1] - centers[i]).max(1e-6);
    let w = ((pos - centers[i]) / denom).clamp(0.0, 1.0);
    (i, i + 1, w)
}

fn stem_with_suffix(img_path: &str, suffix: &str) -> String {
    let p = Path::new(img_path);
    match (p.parent(), p.file_stem().and_then(|s| s.to_str())) {
        (Some(parent), Some(stem)) if !parent.as_os_str().is_empty() => {
            parent.join(format!("{}{}", stem, suffix)).to_string_lossy().into_owned()
        }
        (_, Some(stem)) => format!("{}{}", stem, suffix),
        _ => format!("{}{}", img_path, suffix),
    }
}

fn run_upgrade_contrast(img_path: &str) -> Result<(), String> {
    let img = load_image(Path::new(img_path))?.to_rgb8();
    let gray = rgb_to_gray(&img);
    let contrast = clahe_gray(&gray, 2.0, 8, 8);

    let output_path = stem_with_suffix(img_path, "_contrast.png");
    contrast
        .save(&output_path)
        .map_err(|e| format!("Could not write contrast image to {}: {}", output_path, e))?;

    // cv2.threshold(gray, 200, 255, cv2.THRESH_BINARY_INV): > 200 -> 0, <= 200 -> 255
    let (w, h) = gray.dimensions();
    let mut text_img = GrayImage::new(w, h);
    for (dst_p, &src_p) in text_img.as_mut().iter_mut().zip(gray.as_raw().iter()) {
        *dst_p = if src_p > 200 { 0 } else { 255 };
    }
    let text_path = stem_with_suffix(img_path, "_text.png");
    text_img
        .save(&text_path)
        .map_err(|e| format!("Could not write text image to {}: {}", text_path, e))?;

    println!("SUCCESS: {}", output_path);
    Ok(())
}

const TARGET_GLYPH_HEIGHT: usize = 20;

struct BinaryMask {
    w: usize,
    h: usize,
    data: Vec<u8>, // 0 or 1
    ones: f32,
}

impl BinaryMask {
    fn from_vec(w: usize, h: usize, data: Vec<u8>) -> Self {
        let ones = data.iter().map(|&v| v as u32).sum::<u32>() as f32;
        Self { w, h, data, ones }
    }

    fn tight_crop(&self) -> Option<Self> {
        let mut min_x = self.w;
        let mut max_x = 0usize;
        let mut min_y = self.h;
        let mut max_y = 0usize;
        let mut any = false;
        for y in 0..self.h {
            let row = y * self.w;
            for x in 0..self.w {
                if self.data[row + x] != 0 {
                    any = true;
                    min_x = min_x.min(x);
                    max_x = max_x.max(x);
                    min_y = min_y.min(y);
                    max_y = max_y.max(y);
                }
            }
        }
        if !any {
            return None;
        }
        let cw = max_x - min_x + 1;
        let ch = max_y - min_y + 1;
        let mut out = Vec::with_capacity(cw * ch);
        for y in min_y..=max_y {
            let row = y * self.w;
            out.extend_from_slice(&self.data[row + min_x..=row + max_x]);
        }
        Some(Self::from_vec(cw, ch, out))
    }

    fn resize_to_height(&self, target_h: usize) -> Self {
        if self.h == 0 || self.w == 0 || target_h == 0 {
            return Self::from_vec(0, 0, Vec::new());
        }
        let target_w = ((self.w as f32 * target_h as f32 / self.h as f32).round().max(1.0)) as usize;
        if self.h == target_h && self.w == target_w {
            return Self::from_vec(self.w, self.h, self.data.clone());
        }
        let mut gray = GrayImage::new(self.w as u32, self.h as u32);
        for (dst, &src) in gray.as_mut().iter_mut().zip(self.data.iter()) {
            *dst = if src != 0 { 255 } else { 0 };
        }
        let filter = if self.h > target_h {
            imageops::FilterType::Triangle
        } else {
            imageops::FilterType::CatmullRom
        };
        let resized = imageops::resize(&gray, target_w as u32, target_h as u32, filter);
        let data: Vec<u8> = resized.as_raw().iter().map(|&v| if v >= 128 { 1 } else { 0 }).collect();
        Self::from_vec(target_w, target_h, data)
    }
}

struct ComponentStat {
    label: u32,
    x: usize,
    y: usize,
    w: usize,
    h: usize,
    area: usize,
    cx: f32,
}

fn connected_components_8(mask: &BinaryMask) -> (Vec<u32>, Vec<ComponentStat>) {
    let w = mask.w;
    let h = mask.h;
    let mut labels = vec![0u32; w * h];
    let mut stats = Vec::new();
    let mut stack: Vec<(usize, usize)> = Vec::new();
    let mut next_label = 0u32;

    for y in 0..h {
        for x in 0..w {
            let idx = y * w + x;
            if mask.data[idx] == 0 || labels[idx] != 0 {
                continue;
            }
            next_label += 1;
            labels[idx] = next_label;
            stack.push((x, y));

            let mut min_x = x;
            let mut max_x = x;
            let mut min_y = y;
            let mut max_y = y;
            let mut area = 0usize;
            let mut sum_x = 0usize;

            while let Some((px, py)) = stack.pop() {
                area += 1;
                sum_x += px;
                min_x = min_x.min(px);
                max_x = max_x.max(px);
                min_y = min_y.min(py);
                max_y = max_y.max(py);

                let y_lo = py.saturating_sub(1);
                let y_hi = (py + 1).min(h - 1);
                let x_lo = px.saturating_sub(1);
                let x_hi = (px + 1).min(w - 1);
                for ny in y_lo..=y_hi {
                    let row = ny * w;
                    for nx in x_lo..=x_hi {
                        let nidx = row + nx;
                        if mask.data[nidx] != 0 && labels[nidx] == 0 {
                            labels[nidx] = next_label;
                            stack.push((nx, ny));
                        }
                    }
                }
            }

            stats.push(ComponentStat {
                label: next_label,
                x: min_x,
                y: min_y,
                w: max_x - min_x + 1,
                h: max_y - min_y + 1,
                area,
                cx: sum_x as f32 / area as f32,
            });
        }
    }

    (labels, stats)
}

fn glyph_iou(comp: &BinaryMask, tmpl: &BinaryMask) -> f32 {
    if comp.h == 0 || comp.w == 0 || tmpl.h == 0 || tmpl.w == 0 {
        return 0.0;
    }
    let nw = ((comp.w as f32 * TARGET_GLYPH_HEIGHT as f32 / comp.h as f32).round().max(1.0)) as usize;
    let tw = tmpl.w;
    let max_diff = ((tw as f32 * 0.65).round() as usize).max(6);
    if nw.abs_diff(tw) > max_diff {
        return 0.0;
    }
    let scaled = comp.resize_to_height(TARGET_GLYPH_HEIGHT);
    if tmpl.ones <= 0.0 || scaled.ones <= 0.0 {
        return 0.0;
    }
    let canvas_w = scaled.w.max(tw) + 4;
    let canvas_h = TARGET_GLYPH_HEIGHT + 4;
    let mut t_canvas = vec![0u8; canvas_w * canvas_h];
    let tx0 = (canvas_w - tw) / 2;
    for y in 0..TARGET_GLYPH_HEIGHT {
        let dst_row = (y + 2) * canvas_w + tx0;
        let src_row = y * tw;
        t_canvas[dst_row..dst_row + tw].copy_from_slice(&tmpl.data[src_row..src_row + tw]);
    }
    let sx_base = ((canvas_w - scaled.w) / 2) as isize;
    let mut best = 0.0f32;
    for dy in -1isize..=1 {
        let sy0 = (2isize + dy) as usize;
        if sy0 + TARGET_GLYPH_HEIGHT > canvas_h {
            continue;
        }
        for dx in -2isize..=2 {
            let sx0_i = sx_base + dx;
            if sx0_i < 0 {
                continue;
            }
            let sx0 = sx0_i as usize;
            if sx0 + scaled.w > canvas_w {
                continue;
            }
            let mut inter = 0u32;
            for y in 0..TARGET_GLYPH_HEIGHT {
                let t_row = (sy0 + y) * canvas_w + sx0;
                let s_row = y * scaled.w;
                for x in 0..scaled.w {
                    inter += (t_canvas[t_row + x] & scaled.data[s_row + x]) as u32;
                }
            }
            let inter_f = inter as f32;
            let denom = (scaled.ones + tmpl.ones - inter_f).max(1.0);
            let score = inter_f / denom;
            if score > best {
                best = score;
            }
        }
    }
    best
}

fn extract_side_glyph(
    mask: &BinaryMask,
    labels: &[u32],
    slash: &ComponentStat,
    is_left: bool,
) -> Option<BinaryMask> {
    let sh = slash.h;
    let sw = slash.w;
    let y_pad = ((sh as f32 * 0.12).round() as usize).max(2);
    let y0 = slash.y.saturating_sub(y_pad);
    let y1 = (slash.y + sh + y_pad).min(mask.h);
    let (x0, x1) = if is_left {
        (
            slash.x.saturating_sub((sh as f32 * 1.25).round() as usize),
            (slash.x + (sw as f32 * 0.35).round() as usize).min(mask.w),
        )
    } else {
        (
            (slash.x + (sw as f32 * 0.65).round() as usize).min(mask.w),
            (slash.x + sw + (sh as f32 * 1.25).round() as usize).min(mask.w),
        )
    };
    if x1 <= x0 || y1 <= y0 {
        return None;
    }
    let sub_w = x1 - x0;
    let sub_h = y1 - y0;
    let mut sub_data = vec![0u8; sub_w * sub_h];
    for y in 0..sub_h {
        let src_row = (y0 + y) * mask.w;
        let dst_row = y * sub_w;
        for x in 0..sub_w {
            let sidx = src_row + x0 + x;
            if mask.data[sidx] != 0 && labels[sidx] != slash.label {
                sub_data[dst_row + x] = 1;
            }
        }
    }
    let sub_mask = BinaryMask::from_vec(sub_w, sub_h, sub_data);
    let (sub_labels, sub_stats) = connected_components_8(&sub_mask);
    let min_part_h = ((sh as f32 * 0.50).round() as usize).max(4);
    let mut parts: Vec<&ComponentStat> = sub_stats
        .iter()
        .filter(|p| p.h >= min_part_h && p.area >= 6)
        .collect();
    if parts.is_empty() {
        return None;
    }
    if is_left {
        parts.sort_by(|a, b| (b.x + b.w).cmp(&(a.x + a.w)));
    } else {
        parts.sort_by(|a, b| a.x.cmp(&b.x));
    }
    let mut chosen = vec![parts[0].label];
    let mut min_x = parts[0].x;
    let mut max_x = parts[0].x + parts[0].w;
    let max_gap = ((sh as f32 * 0.22).round() as usize).max(3);
    let max_width = (sh as f32 * 1.15).round() as usize;
    for part in parts.iter().skip(1) {
        let px0 = part.x;
        let px1 = part.x + part.w;
        let gap = if is_left {
            min_x.saturating_sub(px1)
        } else {
            px0.saturating_sub(max_x)
        };
        let new_w = max_x.max(px1) - min_x.min(px0);
        if gap <= max_gap && new_w <= max_width {
            chosen.push(part.label);
            min_x = min_x.min(px0);
            max_x = max_x.max(px1);
        }
    }
    let mut glyph_data = vec![0u8; sub_w * sub_h];
    for i in 0..(sub_w * sub_h) {
        if chosen.contains(&sub_labels[i]) {
            glyph_data[i] = 1;
        }
    }
    BinaryMask::from_vec(sub_w, sub_h, glyph_data).tight_crop()
}

struct FractionResult {
    free: usize,
    total: usize,
    score: f32,
    variant: &'static str,
    threshold: u8,
    height: u32,
    mask: GrayImage,
}

fn read_fraction_ocr(img: &RgbImage, mode: &str, root: &Path) -> Result<Option<FractionResult>, String> {
    if mode != "builders" && mode != "lab" {
        return Err(format!("Unsupported fraction mode: {}", mode));
    }
    let (src_w, src_h) = img.dimensions();
    if src_w == 0 || src_h == 0 {
        return Ok(None);
    }
    let template_dir = root.join("OCRimages").join("cropped images");
    let mut templates: HashMap<String, BinaryMask> = HashMap::new();
    let mut names: Vec<String> = vec!["slash".to_string()];
    for d in 0..8 {
        names.push(d.to_string());
    }
    for name in names {
        let tpath = template_dir.join(format!("{}.png", name));
        let timg = load_image(&tpath)
            .map_err(|_| format!("Missing alpha template: {}", name))?
            .to_rgba8();
        let (tw, th) = timg.dimensions();
        let data: Vec<u8> = timg
            .pixels()
            .map(|p| if p.0[3] > 128 { 1 } else { 0 })
            .collect();
        let raw = BinaryMask::from_vec(tw as usize, th as usize, data);
        let norm = raw
            .tight_crop()
            .map(|t| t.resize_to_height(TARGET_GLYPH_HEIGHT))
            .unwrap_or(raw);
        templates.insert(name, norm);
    }

    let work: RgbImage = if src_h < 56 {
        let scale = 56.0 / src_h as f32;
        let nw = (src_w as f32 * scale).round().max(1.0) as u32;
        imageops::resize(img, nw, 56, imageops::FilterType::CatmullRom)
    } else {
        img.clone()
    };
    let (work_w_u32, work_h_u32) = work.dimensions();
    let w = work_w_u32 as usize;
    let h = work_h_u32 as usize;
    let gray = rgb_to_gray(&work);
    let contrast = clahe_gray(&gray, 2.0, 4, 4);

    // Neutral mask: HSV saturation <= 90 on 0..255 scale
    let mut neutral = vec![0u8; w * h];
    let raw_rgb = work.as_raw();
    for i in 0..(w * h) {
        let idx = i * 3;
        let r = raw_rgb[idx];
        let g = raw_rgb[idx + 1];
        let b = raw_rgb[idx + 2];
        let max_c = r.max(g).max(b);
        let min_c = r.min(g).min(b);
        let sat = if max_c == 0 {
            0u32
        } else {
            ((max_c - min_c) as u32 * 255 + (max_c as u32 / 2)) / max_c as u32
        };
        if sat <= 90 {
            neutral[i] = 1;
        }
    }

    let slash_tmpl = &templates["slash"];
    let free_max = if mode == "lab" { 3 } else { 8 };
    let total_max = if mode == "lab" { 3 } else { 8 };
    let min_slash_h = ((h as f32 * 0.22).round() as usize).max(8);
    let max_slash_h = (h as f32 * 0.85).round() as usize;
    let mut best: Option<FractionResult> = None;

    for (variant, source) in [("grayscale", &gray), ("contrast", &contrast)] {
        let src_raw = source.as_raw();
        for &threshold in &[210u8, 190, 170, 150, 130] {
            let mut mask_data = vec![0u8; w * h];
            for i in 0..(w * h) {
                if src_raw[i] >= threshold && neutral[i] != 0 {
                    mask_data[i] = 1;
                }
            }
            let mask = BinaryMask::from_vec(w, h, mask_data);
            let (labels, stats) = connected_components_8(&mask);
            for comp in &stats {
                if comp.h < min_slash_h || comp.h > max_slash_h {
                    continue;
                }
                if comp.w < 4 || comp.w > (comp.h as f32 * 1.10).round() as usize {
                    continue;
                }
                if comp.cx < w as f32 * 0.18 || comp.cx > w as f32 * 0.82 {
                    continue;
                }
                let mut smask_data = vec![0u8; comp.w * comp.h];
                for dy in 0..comp.h {
                    let src_row = (comp.y + dy) * w + comp.x;
                    let dst_row = dy * comp.w;
                    for dx in 0..comp.w {
                        if labels[src_row + dx] == comp.label {
                            smask_data[dst_row + dx] = 1;
                        }
                    }
                }
                let smask = BinaryMask::from_vec(comp.w, comp.h, smask_data);
                let slash_score = glyph_iou(&smask, slash_tmpl);
                if slash_score < 0.45 {
                    continue;
                }
                let Some(lglyph) = extract_side_glyph(&mask, &labels, comp, true) else {
                    continue;
                };
                let Some(rglyph) = extract_side_glyph(&mask, &labels, comp, false) else {
                    continue;
                };

                let mut free_digit = 0usize;
                let mut free_score = -1.0f32;
                for d in 0..free_max {
                    let s = glyph_iou(&lglyph, &templates[&d.to_string()]);
                    if s > free_score {
                        free_score = s;
                        free_digit = d;
                    }
                }

                let mut total_digit = 1usize;
                let mut total_score = -1.0f32;
                for d in 1..total_max {
                    let s = glyph_iou(&rglyph, &templates[&d.to_string()]);
                    if s > total_score {
                        total_score = s;
                        total_digit = d;
                    }
                }

                if free_score < 0.45 || total_score < 0.45 || free_digit > total_digit {
                    continue;
                }
                let center_penalty = (comp.cx - w as f32 * 0.5).abs() / w as f32 * 0.15;
                let score = slash_score + free_score + total_score - center_penalty;
                let is_better = match &best {
                    None => true,
                    Some(prev) => score > prev.score,
                };
                if is_better {
                    let mut mask_img = GrayImage::new(work_w_u32, work_h_u32);
                    for (dst_p, &m) in mask_img.as_mut().iter_mut().zip(mask.data.iter()) {
                        *dst_p = if m != 0 { 255 } else { 0 };
                    }
                    best = Some(FractionResult {
                        free: free_digit,
                        total: total_digit,
                        score,
                        variant,
                        threshold,
                        height: work_h_u32,
                        mask: mask_img,
                    });
                }
            }
        }
    }

    Ok(best)
}

fn run_fraction_ocr(img_path: &str, mode: &str, root: &Path) {
    let img = match load_image(Path::new(img_path)) {
        Ok(i) => i.to_rgb8(),
        Err(_) => {
            println!("ERROR: Could not load image from {}", img_path);
            process::exit(1);
        }
    };
    let result = match read_fraction_ocr(&img, mode, root) {
        Ok(r) => r,
        Err(e) => {
            println!("ERROR: {}", e);
            process::exit(1);
        }
    };
    let Some(res) = result else {
        println!("FAILED: No contrast/threshold pass yielded a valid count");
        return;
    };
    let diag_dir = root.join("scratch");
    let _ = fs::create_dir_all(&diag_dir);
    let _ = res.mask.save(diag_dir.join(format!("availability_{}_ocr.png", mode)));
    let _ = img.save(diag_dir.join(format!("availability_{}_crop.png", mode)));
    println!("SUCCESS: {}/{}", res.free, res.total);
    println!(
        "PREPROCESS: {}, binary={}, height={}, score={:.3}",
        res.variant, res.threshold, res.height, res.score
    );
}

/// Exact 3-channel OpenCV TM_CCOEFF_NORMED template match (unmasked).
fn match_template_ccoeff_normed_rgb(img: &RgbImage, tmpl: &RgbImage) -> (f64, (u32, u32)) {
    let iw = img.width() as usize;
    let ih = img.height() as usize;
    let tw = tmpl.width() as usize;
    let th = tmpl.height() as usize;
    if tw == 0 || th == 0 || tw > iw || th > ih {
        return (-1.0, (0, 0));
    }

    let n = (tw * th) as f64;
    let t_raw = tmpl.as_raw();
    let mut t_mean = [0.0f64; 3];
    for p in t_raw.chunks_exact(3) {
        t_mean[0] += p[0] as f64;
        t_mean[1] += p[1] as f64;
        t_mean[2] += p[2] as f64;
    }
    for c in 0..3 {
        t_mean[c] /= n;
    }

    let mut t_zero = vec![0.0f32; tw * th * 3];
    let mut t_norm_sq = 0.0f64;
    for i in 0..(tw * th) {
        let idx = i * 3;
        for c in 0..3 {
            let v = t_raw[idx + c] as f64 - t_mean[c];
            t_zero[idx + c] = v as f32;
            t_norm_sq += v * v;
        }
    }
    if t_norm_sq <= 1e-12 {
        return (0.0, (0, 0));
    }

    // Build 3-channel integral images for O(1) patch variance
    let stride = iw + 1;
    let mut sat_sum = vec![[0.0f64; 3]; (ih + 1) * stride];
    let mut sat_sq = vec![[0.0f64; 3]; (ih + 1) * stride];
    let i_raw = img.as_raw();

    for y in 0..ih {
        let mut r_sum = [0.0f64; 3];
        let mut r_sq = [0.0f64; 3];
        let src_row = y * iw;
        let prev_row = y * stride;
        let cur_row = (y + 1) * stride;
        for x in 0..iw {
            let idx = (src_row + x) * 3;
            for c in 0..3 {
                let v = i_raw[idx + c] as f64;
                r_sum[c] += v;
                r_sq[c] += v * v;
                sat_sum[cur_row + x + 1][c] = sat_sum[prev_row + x + 1][c] + r_sum[c];
                sat_sq[cur_row + x + 1][c] = sat_sq[prev_row + x + 1][c] + r_sq[c];
            }
        }
    }

    let out_w = iw - tw + 1;
    let out_h = ih - th + 1;
    let mut best_score = -2.0f64;
    let mut best_loc = (0u32, 0u32);

    for oy in 0..out_h {
        let sy0 = oy * stride;
        let sy1 = (oy + th) * stride;
        for ox in 0..out_w {
            let sx0 = ox;
            let sx1 = ox + tw;

            let mut i_norm_sq = 0.0f64;
            for c in 0..3 {
                let s = sat_sum[sy1 + sx1][c] + sat_sum[sy0 + sx0][c]
                    - sat_sum[sy1 + sx0][c] - sat_sum[sy0 + sx1][c];
                let sq = sat_sq[sy1 + sx1][c] + sat_sq[sy0 + sx0][c]
                    - sat_sq[sy1 + sx0][c] - sat_sq[sy0 + sx1][c];
                i_norm_sq += (sq - (s * s) / n).max(0.0);
            }
            let denom = (t_norm_sq * i_norm_sq).sqrt();
            if denom <= 1e-12 {
                continue;
            }

            // Because sum(t_zero) == 0 per channel, dot(t_zero, I - i_mean) == dot(t_zero, I)
            let mut dot = 0.0f32;
            for dy in 0..th {
                let i_row = ((oy + dy) * iw + ox) * 3;
                let t_row = dy * tw * 3;
                let i_slice = &i_raw[i_row..i_row + tw * 3];
                let t_slice = &t_zero[t_row..t_row + tw * 3];
                for k in 0..(tw * 3) {
                    dot += t_slice[k] * i_slice[k] as f32;
                }
            }

            let score = (dot as f64 / denom).clamp(-1.0, 1.0);
            if score > best_score {
                best_score = score;
                best_loc = (ox as u32, oy as u32);
            }
        }
    }

    (best_score, best_loc)
}

/// Masked 3-channel TM_CCOEFF_NORMED for hammer matching (ignores magenta chroma key).
fn match_template_ccoeff_normed_masked(img: &RgbImage, tmpl: &RgbImage) -> (f64, (u32, u32)) {
    let iw = img.width() as usize;
    let ih = img.height() as usize;
    let tw = tmpl.width() as usize;
    let th = tmpl.height() as usize;
    if tw == 0 || th == 0 || tw > iw || th > ih {
        return (0.0, (0, 0));
    }

    let t_raw = tmpl.as_raw();
    let mut pts: Vec<(usize, usize, f32, f32, f32)> = Vec::new();
    let mut t_sum = [0.0f64; 3];
    for dy in 0..th {
        for dx in 0..tw {
            let idx = (dy * tw + dx) * 3;
            let r = t_raw[idx];
            let g = t_raw[idx + 1];
            let b = t_raw[idx + 2];
            // Magenta chroma key: R>=250, G<=5, B>=250
            if r >= 250 && g <= 5 && b >= 250 {
                continue;
            }
            pts.push((dx, dy, r as f32, g as f32, b as f32));
            t_sum[0] += r as f64;
            t_sum[1] += g as f64;
            t_sum[2] += b as f64;
        }
    }
    let m = pts.len() as f64;
    if pts.is_empty() {
        return (0.0, (0, 0));
    }
    let t_mean = [
        (t_sum[0] / m) as f32,
        (t_sum[1] / m) as f32,
        (t_sum[2] / m) as f32,
    ];
    let mut t_norm_sq = 0.0f64;
    for p in pts.iter_mut() {
        p.2 -= t_mean[0];
        p.3 -= t_mean[1];
        p.4 -= t_mean[2];
        t_norm_sq += (p.2 as f64).powi(2) + (p.3 as f64).powi(2) + (p.4 as f64).powi(2);
    }
    if t_norm_sq <= 1e-12 {
        return (0.0, (0, 0));
    }

    let i_raw = img.as_raw();
    let out_w = iw - tw + 1;
    let out_h = ih - th + 1;
    let mut best_score = 0.0f64;
    let mut best_loc = (0u32, 0u32);

    for oy in 0..out_h {
        for ox in 0..out_w {
            let mut dot = 0.0f64;
            let mut is0 = 0.0f64;
            let mut is1 = 0.0f64;
            let mut is2 = 0.0f64;
            let mut isq = 0.0f64;
            for &(dx, dy, tr, tg, tb) in &pts {
                let idx = ((oy + dy) * iw + (ox + dx)) * 3;
                let r = i_raw[idx] as f64;
                let g = i_raw[idx + 1] as f64;
                let b = i_raw[idx + 2] as f64;
                dot += tr as f64 * r + tg as f64 * g + tb as f64 * b;
                is0 += r;
                is1 += g;
                is2 += b;
                isq += r * r + g * g + b * b;
            }
            let i_norm_sq = (isq - (is0 * is0 + is1 * is1 + is2 * is2) / m).max(0.0);
            let denom = (t_norm_sq * i_norm_sq).sqrt();
            if denom <= 1e-12 {
                continue;
            }
            let score = (dot / denom).clamp(-1.0, 1.0);
            if score > best_score {
                best_score = score;
                best_loc = (ox as u32, oy as u32);
            }
        }
    }

    (best_score, best_loc)
}

fn run_info_match(img_path: &str, client_height: i32, root: &Path) {
    let img = match load_image(Path::new(img_path)) {
        Ok(i) => i.to_rgb8(),
        Err(_) => {
            println!("ERROR: Could not load image from {}", img_path);
            process::exit(1);
        }
    };
    let template_path = root.join("OCRimages").join("cropped images").join("info_button_template.png");
    let template = match load_image(&template_path) {
        Ok(t) => t.to_rgb8(),
        Err(_) => {
            println!("ERROR: Could not load info_button_template.png");
            process::exit(1);
        }
    };

    let base_scale = client_height as f64 / 1028.0;
    let mut best_score = -1.0f64;
    let mut best_loc = (0u32, 0u32);
    let mut best_size = (0u32, 0u32);

    for &scale_mult in &[1.0, 0.9, 1.1, 0.8, 1.2, 0.7, 1.3] {
        let scale = base_scale * scale_mult;
        let width = (template.width() as f64 * scale).round().max(1.0) as u32;
        let height = (template.height() as f64 * scale).round().max(1.0) as u32;
        if width > img.width() || height > img.height() {
            continue;
        }
        let filter = if scale < 1.0 {
            imageops::FilterType::Triangle
        } else {
            imageops::FilterType::CatmullRom
        };
        let scaled = imageops::resize(&template, width, height, filter);
        let (score, loc) = match_template_ccoeff_normed_rgb(&img, &scaled);
        if score > best_score {
            best_score = score;
            best_loc = loc;
            best_size = (width, height);
        }
    }

    if best_score >= 0.60 {
        let (w, h) = best_size;
        let cx = best_loc.0 + w / 2;
        let cy = best_loc.1 + h / 2;
        println!(
            "SUCCESS: {}/{}/{:.4}/{}/{}/{}/{}",
            cx, cy, best_score, best_loc.0, best_loc.1, w, h
        );
    } else {
        println!("FAILED: Best Info template score {:.4}", best_score);
    }
}

fn run_hammer_match(img_path: &str, client_height: i32, root: &Path) {
    let img = match load_image(Path::new(img_path)) {
        Ok(i) => i.to_rgb8(),
        Err(_) => {
            println!("ERROR: Could not load image from {}", img_path);
            process::exit(1);
        }
    };
    let template_path = root.join("OCRimages").join("cropped images").join("hammer_template_trans.png");
    let template = match load_image(&template_path) {
        Ok(t) => t.to_rgb8(),
        Err(_) => {
            println!("ERROR: Could not load hammer_template_trans.png");
            process::exit(1);
        }
    };

    let base_scale = client_height as f64 / 1028.0;
    let mut best_val = 0.0f64;
    let mut best_loc = (0u32, 0u32);
    let mut best_size = (0u32, 0u32);

    for &scale_mult in &[1.0, 0.85, 1.15, 0.75, 1.25] {
        let s = base_scale * scale_mult;
        let new_w = (template.width() as f64 * s) as u32;
        let new_h = (template.height() as f64 * s) as u32;
        if new_w < 10 || new_h < 10 || new_w > img.width() || new_h > img.height() {
            continue;
        }
        let scaled = imageops::resize(&template, new_w, new_h, imageops::FilterType::CatmullRom);
        let (score, loc) = match_template_ccoeff_normed_masked(&img, &scaled);
        if score > best_val {
            best_val = score;
            best_loc = loc;
            best_size = (new_w, new_h);
        }
    }

    if best_val > 0.45 {
        let (w, h) = best_size;
        let cx = best_loc.0 + w / 2;
        let cy = best_loc.1 + h / 2;
        println!("SUCCESS: {}/{}", cx, cy);
    } else {
        println!("FAILED (Best Match Score: {:.2})", best_val);
    }
}

fn main() {
    let args: Vec<String> = env::args().collect();
    if args.len() < 4 {
        println!("ERROR: Missing arguments. Usage: vision_hook.exe <mode> <image_path> <client_height>");
        process::exit(1);
    }
    let mode = &args[1];
    let img_path = &args[2];
    let client_height: i32 = args[3].parse().unwrap_or(0);
    let root = project_root();

    match mode.as_str() {
        "upgrade_contrast" => {
            if let Err(e) = run_upgrade_contrast(img_path) {
                println!("ERROR: {}", e);
                process::exit(1);
            }
        }
        "hammer" => run_hammer_match(img_path, client_height, &root),
        "info" => run_info_match(img_path, client_height, &root),
        "lab" => run_fraction_ocr(img_path, "lab", &root),
        "builders" => run_fraction_ocr(img_path, "builders", &root),
        _ => {
            println!("ERROR: Unknown mode '{}'", mode);
            process::exit(1);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use image::Rgb;

    fn repo_root() -> PathBuf {
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .parent()
            .unwrap()
            .parent()
            .unwrap()
            .to_path_buf()
    }

    fn scale_brightness(img: &RgbImage, alpha: f32, beta: f32) -> RgbImage {
        let mut out = img.clone();
        for p in out.pixels_mut() {
            for c in 0..3 {
                p.0[c] = (p.0[c] as f32 * alpha + beta).round().clamp(0.0, 255.0) as u8;
            }
        }
        out
    }

    #[test]
    fn test_screenshot_counts_with_scale_and_contrast_changes() {
        let root = repo_root();
        let fixtures = root.join("tests").join("fixtures").join("availability");
        for (mode, filename, expected) in [
            ("builders", "builders_0_of_6.png", (0usize, 6usize)),
            ("builders", "builders_3_of_6.png", (3usize, 6usize)),
            ("lab", "lab_0_of_2.png", (0usize, 2usize)),
        ] {
            let image = load_image(&fixtures.join(filename)).unwrap().to_rgb8();
            let small = imageops::resize(
                &image,
                (image.width() as f32 * 0.75).round() as u32,
                (image.height() as f32 * 0.75).round() as u32,
                imageops::FilterType::Triangle,
            );
            let dim = scale_brightness(&image, 0.55, 25.0);
            let low = scale_brightness(&image, 0.35, 75.0);

            for (name, variant) in [
                ("original", &image),
                ("small", &small),
                ("dim", &dim),
                ("low_contrast", &low),
            ] {
                let res = read_fraction_ocr(variant, mode, &root)
                    .unwrap()
                    .unwrap_or_else(|| panic!("Expected match for {} {}", mode, name));
                assert_eq!((res.free, res.total), expected, "Mismatch on {} {}", mode, name);
            }
        }
    }

    #[test]
    fn test_empty_badges_do_not_report_available_builders() {
        let root = repo_root();
        for mode in ["builders", "lab"] {
            for value in [0u8, 80, 255] {
                let blank = RgbImage::from_pixel(80, 40, Rgb([value, value, value]));
                assert!(
                    read_fraction_ocr(&blank, mode, &root).unwrap().is_none(),
                    "Blank {} value {} should be None",
                    mode,
                    value
                );
            }
        }
    }
}
