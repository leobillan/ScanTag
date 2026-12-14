import math
import os
import subprocess
import wave
import numpy as np
from PIL import Image, ImageDraw, ImageFont

W, H = 1080, 1920
FPS = 60
DUR = 45
TOTAL_FRAMES = FPS * DUR

OUT_MP4 = "/Users/leo/.gemini/antigravity/scratch/ScanTag/dist/ScanTag_Keynote_Ad_9x16.mp4"
DESKTOP_MP4 = os.path.expanduser("~/Desktop/ScanTag_Keynote_Ad_9x16.mp4")
WAV_PATH = "/Users/leo/.gemini/antigravity/scratch/ScanTag/dist/keynote_music.wav"
LOGO_PATH = "/Users/leo/.gemini/antigravity/scratch/ScanTag/docs/assets/logo.png"

def load_font(size, bold=False):
    for p in [
        "/System/Library/Fonts/SFNS.ttf",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf" if bold else "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
    ]:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()

F_HERO = load_font(68, bold=True)
F_SUB = load_font(38, bold=False)
F_UI_BIG = load_font(44, bold=True)
F_UI = load_font(30, bold=True)
F_UI_SM = load_font(23, bold=False)

logo_img = Image.open(LOGO_PATH).convert("RGBA").resize((240, 240), Image.Resampling.LANCZOS)
logo_sm = logo_img.resize((88, 88), Image.Resampling.LANCZOS)

def synth_keynote_soundtrack():
    sr = 44100
    t = np.linspace(0, DUR, sr * DUR, endpoint=False)
    audio = np.zeros_like(t, dtype=np.float32)

    # Warm Apple/Samsung Keynote chord progression (Cm9 -> Abmaj7 -> Ebmaj7 -> Bb)
    chords = [
        (130.81, 196.00, 233.08, 293.66),  # Cm9
        (103.83, 155.56, 196.00, 246.94),  # Abmaj7
        (155.56, 233.08, 293.66, 349.23),  # Ebmaj7
        (116.54, 174.61, 220.00, 293.66),  # Bbmaj7
    ]
    bar_len = 5.625  # 8 bars in 45s
    for i in range(8):
        s_t = i * bar_len
        e_t = (i + 1) * bar_len
        m = (t >= s_t) & (t < e_t)
        lt = t[m] - s_t
        env = np.minimum(1.0, lt / 0.45) * np.minimum(1.0, (bar_len - lt) / 0.35)
        freqs = chords[i % 4]
        pad = sum(np.sin(2 * np.pi * f * lt) for f in freqs) / 4.0
        sub = 0.45 * np.sin(2 * np.pi * (freqs[0] * 0.5) * lt)
        audio[m] += (0.24 * pad + 0.16 * sub) * env

    # Subtle crisp pulse ticks every 0.75s
    for beat in np.arange(0.75, DUR - 1.0, 0.75):
        mb = (t >= beat) & (t < beat + 0.08)
        bt = t[mb] - beat
        audio[mb] += 0.10 * np.sin(2 * np.pi * 880 * bt) * np.exp(-bt * 55)

    # Clean final Keynote shimmer chime at 38s
    mf = (t >= 38.0) & (t <= DUR)
    dt = t[mf] - 38.0
    envf = np.exp(-dt * 0.42) * np.minimum(1.0, dt * 10.0)
    audio[mf] += envf * (0.14 * np.sin(2 * np.pi * 523.25 * dt) + 0.10 * np.sin(2 * np.pi * 783.99 * dt))

    audio = np.clip(audio, -0.92, 0.92)
    pcm = (audio * 32767).astype(np.int16)
    with wave.open(WAV_PATH, "wb") as wf:
        wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())

def find_persp_coeffs(src_pts, dst_pts):
    matrix = []
    for p1, p2 in zip(dst_pts, src_pts):
        matrix.append([p1[0], p1[1], 1, 0, 0, 0, -p2[0]*p1[0], -p2[0]*p1[1]])
        matrix.append([0, 0, 0, p1[0], p1[1], 1, -p2[1]*p1[0], -p2[1]*p1[1]])
    A = np.matrix(matrix, dtype=float)
    B = np.array(src_pts).reshape(8)
    res = np.dot(np.linalg.inv(A.T * A) * A.T, B)
    return np.array(res).reshape(8)

def render_phone_screen(sec):
    pw, ph = 540, 1140
    scr = Image.new("RGBA", (pw, ph), (0, 0, 0, 255))
    d = ImageDraw.Draw(scr, "RGBA")

    # Titanium outer bezel
    d.rounded_rectangle((0, 0, pw - 1, ph - 1), radius=74, fill=(14, 16, 22, 255), outline=(140, 150, 170, 255), width=10)
    d.rounded_rectangle((16, 16, pw - 17, ph - 17), radius=60, fill=(6, 8, 13, 255))

    if sec < 9.0:
        # Act 1: Real ScanTag Home Menu
        scr.paste(logo_sm, ((pw - 88)//2, 72), logo_sm)
        d.text((168, 176), "ScanTag", font=F_UI_BIG, fill=(250, 252, 255, 255))
        d.text((92, 232), "Adaptive One UI • Material You • iOS", font=F_UI_SM, fill=(140, 150, 170, 255))
        d.rounded_rectangle((36, 286, pw - 36, 350), radius=32, fill=(23, 25, 34, 255), outline=(0, 198, 255, 130), width=2)
        d.text((62, 304), "✦ ScanTag v2.5.0 • Up to date", font=F_UI_SM, fill=(0, 210, 255, 255))
        d.rounded_rectangle((36, 376, pw - 36, 620), radius=40, fill=(23, 23, 26, 255))
        d.text((62, 405), "Full 3D room scan", font=F_UI, fill=(255, 255, 255, 255))
        d.text((62, 448), "Capture particles & navigate 3D", font=F_UI_SM, fill=(150, 155, 170, 255))
        d.rounded_rectangle((62, 515, pw - 62, 588), radius=36, fill=(3, 129, 254, 255))
        d.text((125, 534), "✦ Start 3D room scan", font=F_UI, fill=(255, 255, 255, 255))
        d.rounded_rectangle((36, 646, pw - 36, 910), radius=40, fill=(23, 23, 26, 255))
        d.text((62, 675), "Object mode & Bloom TV", font=F_UI, fill=(255, 255, 255, 255))
        d.rounded_rectangle((62, 735, pw - 62, 802), radius=34, fill=(36, 36, 44, 255))
        d.text((110, 752), "Object mode (halo & prices)", font=F_UI_SM, fill=(230, 235, 245, 255))
        d.rounded_rectangle((62, 820, pw - 62, 886), radius=34, fill=(36, 36, 44, 255))
        d.text((125, 836), "✦ Bloom TV AR (Point at TV)", font=F_UI_SM, fill=(0, 210, 255, 255))

    elif sec < 18.0:
        # Act 2: 3D Particle Room Scan in action
        d.rounded_rectangle((32, 84, pw - 32, 860), radius=40, fill=(10, 16, 28, 255), outline=(0, 198, 255, 120), width=2)
        for i in range(180):
            ang = sec * 0.9 + i * 0.35
            px = int(pw * 0.5 + math.cos(ang) * (40 + (i % 150)))
            py = int(460 + math.sin(ang * 0.7) * (80 + (i % 240)))
            d.ellipse((px-3, py-3, px+3, py+3), fill=(0, 210, 255, 210))
        ly = int(120 + ((sec * 240) % 700))
        d.line((40, ly, pw - 40, ly), fill=(0, 235, 255, 230), width=5)
        d.rounded_rectangle((52, 108, 300, 162), radius=27, fill=(20, 24, 34, 220))
        d.text((74, 122), f"3D Scan • {int(((sec-9)/9)*100)}%", font=F_UI_SM, fill=(255, 255, 255, 255))
        d.rounded_rectangle((42, 920, pw - 42, 1005), radius=42, fill=(3, 129, 254, 255))
        d.text((118, 945), "✦ Finish & process 3D", font=F_UI, fill=(255, 255, 255, 255))

    elif sec < 27.0:
        # Act 3: Object Mode + ColorOS Luminous Halo + Price Glare
        d.rounded_rectangle((32, 84, pw - 32, 880), radius=40, fill=(16, 20, 30, 255))
        pulse = int(10 * math.sin(sec * 4.5))
        d.rounded_rectangle((90 - pulse, 270 - pulse, 450 + pulse, 640 + pulse), radius=36, outline=(0, 229, 255, 210), width=7)
        d.rounded_rectangle((110, 290, 430, 620), radius=28, fill=(26, 32, 46, 255), outline=(100, 180, 255, 180), width=3)
        d.text((165, 435), "Bambu Lab P2S", font=F_UI, fill=(220, 230, 245, 255))
        d.rounded_rectangle((84, 195, 456, 260), radius=32, fill=(18, 28, 48, 245), outline=(0, 210, 255, 255), width=3)
        d.text((112, 212), "Bambu Lab P2S • €799", font=F_UI, fill=(255, 255, 255, 255))
        d.rounded_rectangle((42, 920, pw - 42, 1005), radius=42, fill=(23, 25, 34, 255), outline=(0, 198, 255, 160), width=2)
        d.text((110, 945), "Open-Source AI • 0 API Key", font=F_UI_SM, fill=(0, 210, 255, 255))

    else:
        # Act 4: Bloom TV AR tracking a real TV
        d.rounded_rectangle((32, 84, pw - 32, 880), radius=40, fill=(12, 14, 22, 255))
        rc = int(120 + 110 * math.sin(sec * 2.0))
        gc = int(140 + 100 * math.sin(sec * 2.5 + 1.8))
        bc = int(210 + 45 * math.cos(sec * 1.4))
        d.ellipse((45, 240, pw - 45, 680), fill=(rc, gc, bc, 85))
        d.rounded_rectangle((70, 280, pw - 70, 600), radius=24, fill=(20, 40, 80, 255), outline=(rc, gc, bc, 255), width=6)
        wx = int(100 + 180 * (0.5 + 0.5 * math.sin(sec * 2.4)))
        d.ellipse((wx, 320, wx + 160, 520), fill=(rc, gc, bc, 210))
        d.text((140, 540), "✦ Bloom TV AR • Tracked", font=F_UI_SM, fill=(255, 255, 255, 255))
        d.rounded_rectangle((42, 920, pw - 42, 1005), radius=42, fill=(3, 129, 254, 255))
        d.text((140, 945), "Bloom TV AR Active", font=F_UI, fill=(255, 255, 255, 255))

    return scr

def render():
    synth_keynote_soundtrack()
    cmd = [
        "ffmpeg", "-y",
        "-f", "rawvideo", "-vcodec", "rawvideo",
        "-s", f"{W}x{H}", "-pix_fmt", "rgb24", "-r", str(FPS),
        "-i", "-", "-i", WAV_PATH,
        "-c:v", "libx264", "-preset", "fast", "-crf", "18", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "192k", "-shortest", OUT_MP4
    ]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)

    titles = [
        (0, 9, "ScanTag", "Native UI for every device"),
        (9, 18, "3D Room Scan", "High-definition particle mapping"),
        (18, 27, "Instant Price Halo", "Zero API key • Open-Source AI"),
        (27, 37, "Bloom TV AR", "Track your TV & cast live bloom"),
    ]

    for f in range(TOTAL_FRAMES):
        sec = f / FPS
        bg = Image.new("RGBA", (W, H), (6, 8, 14, 255))
        draw = ImageDraw.Draw(bg, "RGBA")
        draw.ellipse((-180, -120, 920, 980), fill=(15, 42, 92, 65))
        draw.ellipse((240, 980, 1280, 2040), fill=(10, 72, 118, 60))

        if sec < 37.0:
            # 3D perspective rotation of real ScanTag phone UI
            scr = render_phone_screen(sec)
            sw, sh = scr.size
            yaw = 0.28 * math.sin(sec * 0.55)
            dx = int(65 * yaw)
            dy = int(38 * math.sin(sec * 0.7))
            cx, cy = W // 2, int(H * 0.56)
            hw, hh = int(sw * 0.54), int(sh * 0.54)

            dst_pts = [
                (cx - hw + dx, cy - hh + dy),
                (cx + hw - dx, cy - hh - dy),
                (cx + hw + dx, cy + hh + dy),
                (cx - hw - dx, cy + hh - dy),
            ]
            src_pts = [(0, 0), (sw, 0), (sw, sh), (0, sh)]
            coeffs = find_persp_coeffs(src_pts, dst_pts)
            warped = scr.transform((W, H), Image.Transform.PERSPECTIVE, coeffs, Image.Resampling.BICUBIC)
            bg.alpha_composite(warped)

            for s0, s1, t_main, t_sub in titles:
                if s0 <= sec < s1:
                    wm = draw.textlength(t_main, font=F_HERO)
                    ws = draw.textlength(t_sub, font=F_SUB)
                    draw.text(((W - wm) / 2, 145), t_main, font=F_HERO, fill=(250, 252, 255, 255))
                    draw.text(((W - ws) / 2, 232), t_sub, font=F_SUB, fill=(0, 198, 255, 255))
                    break
        else:
            # Finale (37-45s)
            p = min(1.0, (sec - 37.0) / 1.2)
            bg.paste(logo_img, ((W - 240) // 2, 620), logo_img)
            t1 = "ScanTag — Open Source sur GitHub"
            t2 = "One UI • Material You • HyperOS • iOS"
            w1 = draw.textlength(t1, font=F_SUB)
            w2 = draw.textlength(t2, font=F_UI)
            a = int(255 * p)
            draw.text(((W - w1) / 2, 920), t1, font=F_SUB, fill=(250, 252, 255, a))
            draw.text(((W - w2) / 2, 988), t2, font=F_UI, fill=(0, 198, 255, a))

        proc.stdin.write(bg.convert("RGB").tobytes())

    proc.stdin.close()
    proc.wait()
    subprocess.run(["cp", OUT_MP4, DESKTOP_MP4], check=True)
    print("Rendered 45s 3D Phone Keynote MP4:", OUT_MP4)

if __name__ == "__main__":
    render()
