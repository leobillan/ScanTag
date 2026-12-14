import math
import os
import subprocess
import wave
import numpy as np
from PIL import Image, ImageDraw, ImageFont

W, H = 1080, 1920
FPS = 60
DUR = 30
TOTAL_FRAMES = FPS * DUR

OUT_MP4 = "/Users/leo/.gemini/antigravity/scratch/ScanTag/dist/ScanTag_Keynote_Ad_9x16.mp4"
DESKTOP_MP4 = os.path.expanduser("~/Desktop/ScanTag_Keynote_Ad_9x16.mp4")
WAV_PATH = "/Users/leo/.gemini/antigravity/scratch/ScanTag/dist/ad_audio_fr.wav"
LOGO_PATH = "/Users/leo/.gemini/antigravity/scratch/ScanTag/docs/assets/logo.png"

def load_font(size, bold=False):
    candidates = [
        "/System/Library/Fonts/SFNS.ttf",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf" if bold else "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
    ]
    for p in candidates:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()

F_TITLE = load_font(74, bold=True)
F_SUB = load_font(42, bold=False)
F_PILL = load_font(34, bold=True)
F_SMALL = load_font(28, bold=False)

logo_img = Image.open(LOGO_PATH).convert("RGBA").resize((240, 240), Image.Resampling.LANCZOS)

def synth_voice_clip(text, start_sec, total_buf, sr=44100):
    tmp_aiff = "/tmp/scantag_vo.aiff"
    tmp_wav = "/tmp/scantag_vo.wav"
    subprocess.run(["say", "-v", "Amélie", "-r", "185", "-o", tmp_aiff, text], check=True)
    subprocess.run(["ffmpeg", "-y", "-i", tmp_aiff, "-ar", str(sr), "-ac", "1", "-acodec", "pcm_s16le", tmp_wav],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
    with wave.open(tmp_wav, "rb") as wf:
        raw = np.frombuffer(wf.readframes(wf.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0
    idx = int(start_sec * sr)
    end = min(len(total_buf), idx + len(raw))
    if end > idx:
        total_buf[idx:end] += raw[:end - idx] * 0.92

def synth_audio():
    sr = 44100
    t = np.linspace(0, DUR, sr * DUR, endpoint=False)
    audio = np.zeros_like(t, dtype=np.float32)

    # Ambient SFX bed (kept subtle under French voiceover)
    m1 = (t >= 0) & (t < 7)
    audio[m1] += 0.08 * np.sin(2 * np.pi * (110 + 35 * np.sin(2 * np.pi * 0.4 * t[m1])) * t[m1]) * np.sin(np.pi * t[m1] / 7.0)
    click_t = t - 6.5
    mc = (click_t >= 0) & (click_t < 0.18)
    audio[mc] += 0.25 * np.sin(2 * np.pi * 1950 * click_t[mc]) * np.exp(-click_t[mc] * 28)

    pop_t = t - 10.2
    mp = (pop_t >= 0) & (pop_t < 0.25)
    audio[mp] += 0.25 * np.sin(2 * np.pi * (520 + 680 * pop_t[mp]) * pop_t[mp]) * np.exp(-pop_t[mp] * 18)

    m3 = (t >= 15) & (t < 23)
    env3 = np.sin(np.pi * (t[m3] - 15) / 8.0)
    audio[m3] += 0.14 * np.sin(2 * np.pi * 65 * t[m3]) * env3 + 0.06 * np.sin(2 * np.pi * 130 * t[m3]) * env3

    m4 = (t >= 23.2) & (t <= 30)
    dt4 = t[m4] - 23.2
    env4 = np.exp(-dt4 * 0.48) * np.minimum(1.0, dt4 * 8.0)
    audio[m4] += env4 * (0.10 * np.sin(2 * np.pi * 523.25 * dt4) + 0.08 * np.sin(2 * np.pi * 659.25 * dt4) + 0.06 * np.sin(2 * np.pi * 783.99 * dt4))

    # French voiceover per scene
    synth_voice_clip("Scannez votre pièce en trois D avec ScanTag, en temps réel.", 0.5, audio, sr)
    synth_voice_clip("Touchez un objet pour voir son prix et son mode d'emploi instantanément.", 7.4, audio, sr)
    synth_voice_clip("Naviguez dans votre salon et profitez de Bloom TV avec de vrais reflets.", 15.3, audio, sr)
    synth_voice_clip("ScanTag. Open source sur GitHub. Optimisé LiDAR et Android.", 23.4, audio, sr)

    audio = np.clip(audio, -0.95, 0.95)
    pcm = (audio * 32767).astype(np.int16)
    with wave.open(WAV_PATH, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())

def draw_glass_card(base, box, radius=44, fill=(24, 28, 42, 185), border=(255, 255, 255, 75)):
    d = ImageDraw.Draw(base, "RGBA")
    d.rounded_rectangle(box, radius=radius, fill=fill, outline=border, width=3)

def render():
    synth_audio()
    cmd = [
        "ffmpeg", "-y",
        "-f", "rawvideo", "-vcodec", "rawvideo",
        "-s", f"{W}x{H}", "-pix_fmt", "rgb24", "-r", str(FPS),
        "-i", "-",
        "-i", WAV_PATH,
        "-c:v", "libx264", "-preset", "fast", "-crf", "18", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "192k", "-shortest",
        OUT_MP4
    ]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)

    rng = np.random.default_rng(42)
    pts_x = rng.uniform(-2.4, 2.4, 1800)
    pts_y = rng.uniform(-1.3, 1.3, 1800)
    pts_z = rng.uniform(1.2, 4.8, 1800)

    for f in range(TOTAL_FRAMES):
        sec = f / FPS
        img = Image.new("RGBA", (W, H), (7, 9, 15, 255))
        draw = ImageDraw.Draw(img, "RGBA")

        draw.ellipse((-200, -150, 900, 950), fill=(18, 45, 95, 70))
        draw.ellipse((250, 950, 1300, 2000), fill=(12, 75, 110, 65))

        if sec < 7.0:
            p = sec / 7.0
            phone_y = int(260 + 18 * math.sin(sec * 1.4))
            draw.rounded_rectangle((170, phone_y, 910, phone_y + 1360), radius=96, fill=(20, 24, 34, 255), outline=(145, 155, 175, 220), width=12)
            draw.rounded_rectangle((196, phone_y + 26, 884, phone_y + 1334), radius=76, fill=(10, 14, 24, 255))
            for gx in range(230, 860, 70):
                draw.line((gx, phone_y + 220, gx, phone_y + 1120), fill=(0, 198, 255, 45), width=2)
            for gy in range(phone_y + 240, phone_y + 1120, 70):
                draw.line((220, gy, 860, gy), fill=(0, 198, 255, 45), width=2)
            ly = int(phone_y + 240 + ((sec * 260) % 860))
            draw.rectangle((200, ly - 14, 880, ly + 14), fill=(0, 210, 255, 130))
            draw.line((200, ly, 880, ly), fill=(180, 250, 255, 255), width=4)
            draw_glass_card(img, (240, phone_y + 70, 840, phone_y + 165), radius=46)
            draw.text((285, phone_y + 96), f"ScanTag • {int(p*100)}% 3D", font=F_PILL, fill=(240, 250, 255, 255))
            draw_glass_card(img, (240, phone_y + 1170, 840, phone_y + 1280), radius=52, fill=(3, 129, 254, 190))
            draw.text((345, phone_y + 1205), "Scan 3D en cours...", font=F_PILL, fill=(255, 255, 255, 255))

        elif sec < 15.0:
            draw_glass_card(img, (260, 650, 820, 1320), radius=52, fill=(32, 36, 48, 240), border=(110, 120, 145, 180))
            draw.rounded_rectangle((360, 740, 720, 960), radius=28, fill=(18, 20, 28, 255))
            draw.ellipse((460, 1020, 620, 1180), fill=(15, 17, 22, 255), outline=(180, 190, 210, 180), width=4)
            pulse = 12 + int(8 * math.sin(sec * 5.0))
            draw.rounded_rectangle((244 - pulse//2, 634 - pulse//2, 836 + pulse//2, 1336 + pulse//2), radius=60, outline=(0, 229, 255, 180), width=8)
            draw_glass_card(img, (200, 470, 880, 580), radius=54, fill=(20, 34, 58, 220), border=(0, 210, 255, 210))
            draw.text((240, 504), "Espresso Pro • €549  |  Mode d'emploi", font=F_PILL, fill=(255, 255, 255, 255))
            if sec > 10.2:
                sheet_y = int(max(1380, 1840 - (sec - 10.2) * 900))
                if sheet_y < 1820:
                    draw_glass_card(img, (90, sheet_y, 990, 1860), radius=52, fill=(22, 26, 36, 245), border=(0, 198, 255, 160))
                    draw.text((150, sheet_y + 48), "Mode d'emploi — Espresso Pro", font=F_PILL, fill=(0, 210, 255, 255))
                    draw.text((150, sheet_y + 115), "1. Remplir le réservoir d'eau filtrée (1.8L)", font=F_SMALL, fill=(225, 232, 245, 255))
                    draw.text((150, sheet_y + 165), "2. Préchauffage 25s • Extraction 9 bars", font=F_SMALL, fill=(225, 232, 245, 255))

        elif sec < 23.0:
            # SCENE 3: Drone flyover + Bloom TV playing dynamic colorful content + floor bloom
            ang = (sec - 15.0) * 0.42
            ca, sa = math.cos(ang), math.sin(ang)
            rx = pts_x * ca - (pts_z - 3.0) * sa
            rz = pts_x * sa + (pts_z - 3.0) * ca + 3.2
            for i in range(len(rx)):
                z = max(0.5, rz[i])
                sx = int(W * 0.5 + (rx[i] / z) * 520)
                sy = int(H * 0.52 + (pts_y[i] / z) * 520)
                if 0 <= sx < W and 0 <= sy < H:
                    c = int(min(255, max(70, 255 - z * 35)))
                    draw.ellipse((sx - 3, sy - 3, sx + 3, sy + 3), fill=(30, c, 255, 220))

            # Bloom TV screen with dynamic moving cinema bars & color bloom
            r_col = int(120 + 110 * math.sin(sec * 1.9))
            g_col = int(140 + 100 * math.sin(sec * 2.3 + 2.0))
            b_col = int(200 + 55 * math.cos(sec * 1.5))
            draw.ellipse((110, 560, 970, 1280), fill=(r_col, g_col, b_col, 55))
            draw.rounded_rectangle((180, 610, 900, 1020), radius=28, fill=(14, 18, 28, 255), outline=(r_col, g_col, b_col, 255), width=8)
            # Moving visual content inside Bloom TV
            wave_x = int(220 + 340 * (0.5 + 0.5 * math.sin(sec * 2.1)))
            draw.ellipse((wave_x, 660, wave_x + 260, 940), fill=(r_col, g_col, b_col, 195))
            draw.text((235, 955), "Bloom TV • Live Content Cast", font=F_SMALL, fill=(240, 248, 255, 230))
            draw_glass_card(img, (200, 140, 880, 230), radius=45)
            draw.text((265, 166), "Navigation 3D • Bloom TV", font=F_PILL, fill=(255, 255, 255, 255))

        else:
            p = min(1.0, (sec - 23.0) / 1.2)
            lx = (W - 240) // 2
            img.paste(logo_img, (lx, 620), logo_img)
            t1 = "ScanTag — Open Source sur GitHub."
            t2 = "Optimisé LiDAR & Android."
            w1 = draw.textlength(t1, font=F_SUB)
            w2 = draw.textlength(t2, font=F_PILL)
            alpha = int(255 * p)
            draw.text(((W - w1) / 2, 920), t1, font=F_SUB, fill=(250, 252, 255, alpha))
            draw.text(((W - w2) / 2, 995), t2, font=F_PILL, fill=(0, 198, 255, alpha))

        proc.stdin.write(img.convert("RGB").tobytes())

    proc.stdin.close()
    proc.wait()
    subprocess.run(["cp", OUT_MP4, DESKTOP_MP4], check=True)
    print("Rendered French VO + Bloom TV MP4:", OUT_MP4)

if __name__ == "__main__":
    render()
