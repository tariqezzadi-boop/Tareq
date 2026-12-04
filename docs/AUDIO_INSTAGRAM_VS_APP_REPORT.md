# Instagram vs App Audio Equations & Spectral Analysis

## 1. Source Recordings Analyzed (`48000 Hz`, Stereo, `192 kbps AAC`)
1. **Instagram Reference (`Screen_Recording_20261123-222139_Instagram_4f4d7ce4.mp4`)**
   - Track shown on screen: `YALA (Super Slowed)` — QMIIR, DJ Zarek, Irokz
   - Intro `[0..15s]`: Integrated `-17.8 LUFS`, Mid RMS `-19.41 dBFS`, Side RMS `-28.61 dBFS`, Sample Peak `-6.56 dBFS`, Clipped Samples `0`, L/R Corr `0.7870`
   - Drop 1 `[16..30s]`: Integrated `-12.6 LUFS`, Mid RMS `-13.17 dBFS`, Side RMS `-22.17 dBFS`, Sample Peak `-3.90 dBFS`, Clipped Samples `0`, L/R Corr `0.7766`
   - Drop 2 `[31..47s]`: Integrated `-13.7 LUFS`, Mid RMS `-14.01 dBFS`, Side RMS `-22.46 dBFS`, Sample Peak `-3.54 dBFS`, Clipped Samples `0`, L/R Corr `0.7501`

2. **Old App Recording (`Screen_Recording_20261123-221936_b24492ee.mp4`)**
   - Track shown on screen: `YALA (Ultra Slowed)` with old `غرفة (Room)` preset active
   - Full `[2..22s]`: Integrated `-10.6 LUFS`, Mid RMS `-11.24 dBFS`, Side RMS `-20.13 dBFS`, Sample Peak `-1.17 dBFS`, Clipped Samples `0`, L/R Corr `0.7714`
   - Drop `[15..29s]`: Mid RMS `-7.76 dBFS`, Side RMS `-16.59 dBFS`, Sample Peak `-1.07 dBFS`, Clipped Samples `0`, L/R Corr `0.7684`
   - Chorus Settings Test `[50..59s]`: Integrated `-4.1 LUFS`, Mid RMS `-2.92 dBFS`, Side RMS `-9.19 dBFS`, Sample Peak `0.00 dBFS` (`+1.1 dBTP`), Clipped Samples `137,914`, L/R Corr `0.6184`

*(Full raw measurements for all 6 segments across 27 1/3-octave bands live in `docs/AUDIO_COEFFICIENTS_DATA.json`.)*

---

## 2. Measured 27-Band 1/3-Octave Spectral & Stereo Width Comparison (`IG_DROP1` vs `APP_DROP`)
*`Rel1k` is Mid energy normalized to `1000 Hz = 0.00 dB`. `Width (S-M)` is `Side dB - Mid dB` (more negative = more mono; closer to 0 = wider stereo).*

| Freq (Hz) | IG Rel1k (dB) | App Rel1k (dB) | **Spectral Delta (`IG - App`)** | IG S-M (dB) | App S-M (dB) | **Width Delta (`IG - App`)** |
|---:|---:|---:|---:|---:|---:|---:|
| 31.5 | +13.99 | +17.71 | **-3.72** | -20.86 | -18.64 | **-2.22** (Tighter Mono) |
| 45 | +13.36 | +16.28 | **-2.92** | -18.45 | -15.83 | **-2.62** (Tighter Mono) |
| 63 | +9.90 | +11.53 | **-1.63** | -12.48 | -8.73 | **-3.75** (Tighter Mono) |
| 80 | +1.16 | +5.09 | **-3.93** | -4.44 | -3.79 | -0.65 |
| 100 | +1.35 | +6.70 | **-5.35** | -3.63 | -3.22 | -0.41 |
| 125 | +0.77 | +6.23 | **-5.46** | -2.92 | -3.19 | +0.27 |
| 160 | +3.32 | +4.32 | **-1.00** | -6.20 | -3.75 | -2.45 |
| 200 | +2.02 | +5.03 | **-3.01** | -5.96 | -5.02 | -0.94 |
| 250 | +0.26 | +3.73 | **-3.47** | -5.59 | -4.49 | -1.10 |
| 315 | +0.28 | +5.47 | **-5.19** | -1.96 | -2.63 | +0.67 |
| 400 | -0.53 | +2.95 | **-3.48** | -3.53 | -4.46 | +0.93 |
| 500 | -1.53 | +2.32 | **-3.85** | -4.05 | -4.22 | +0.17 |
| 630 | -0.60 | +4.19 | **-4.79** | -3.98 | -3.49 | -0.49 |
| 800 | +0.15 | +1.19 | **-1.04** | -3.76 | -3.33 | -0.43 |
| **1000** | **0.00** | **0.00** | **0.00** | -4.49 | -3.53 | -0.96 |
| 1250 | -4.47 | -3.41 | -1.06 | -4.23 | -4.91 | +0.68 |
| 1600 | -6.44 | -6.22 | -0.22 | -4.77 | -6.60 | **+1.83** (Wider) |
| 2000 | -9.39 | -6.35 | **-3.04** | -5.39 | -7.53 | **+2.14** (Wider) |
| 2500 | -9.91 | -7.45 | **-2.46** | -6.21 | -9.13 | **+2.92** (Wider) |
| 3150 | -10.56 | -8.04 | **-2.52** | -7.34 | -9.13 | **+1.79** (Wider) |
| 4000 | -12.69 | -9.48 | **-3.21** | -8.08 | -10.39 | **+2.31** (Wider) |
| 5000 | -13.66 | -10.83 | **-2.83** | -8.26 | -9.59 | **+1.33** (Wider) |
| 6300 | -13.40 | -9.61 | **-3.79** | -8.55 | -10.10 | **+1.55** (Wider) |
| 8000 | -14.21 | -13.14 | -1.07 | -9.62 | -9.85 | +0.23 |
| 10000 | -18.87 | -17.98 | -0.89 | -7.78 | -10.34 | **+2.56** (Wider) |
| 12500 | -25.52 | -29.06 | **+3.54** | -7.89 | -5.44 | -2.45 |
| 16000 | -34.61 | -42.07 | **+7.46** | -8.58 | -5.89 | -2.69 |

---

## 3. Exact Mathematical DSP Equations Currently Derived (`fs = 48000 Hz`)

### A. Spectral Transfer Function $H(z)$ (Series Biquads on L/R)
Let $\omega_0 = \frac{2\pi f_0}{f_s}$, $A = 10^{\frac{G_{\text{dB}}}{40}}$, $\alpha = \frac{\sin\omega_0}{2Q}$.

1. **Subsonic DC/Rumble High-Pass (`24 Hz`, `Q = 0.707`, 2nd-order Butterworth)**
2. **Tight Sub Trim (`52 Hz`, `Q = 1.0`, `G = -0.6 dB` Peaking)**
3. **Upper-Bass Boom Tuck (`125 Hz`, `Q = 0.75`, `G = -2.4 dB` Peaking)** — cleans boxy `90–180 Hz` bloat (also aligned with user's Samsung SoundAlive preference: `63Hz:-6, 125Hz:-4, 250Hz:-1`).
4. **Low-Mid Mud Clear (`330 Hz`, `Q = 0.80`, `G = -2.4 dB` Peaking)**
5. **Vocal / Lead Focus (`950 Hz`, `Q = 1.05`, `G = +1.2 dB` Peaking)**
6. **Digital Glare Tamer (`3400 Hz`, `Q = 0.65`, `G = -2.1 dB` Peaking)**
7. **Silk Air Extension (`11500 Hz`, `Q = 0.707`, `G = +2.8 dB + 4.5 * max(0, 1 - rate)` High-Shelf)**

### B. Frequency-Selective Stereo Width Equation $W(z)$ (Mid/Side Encoding)
$$M[n] = \frac{L[n] + R[n]}{2}, \qquad S[n] = \frac{L[n] - R[n]}{2}$$
- **Sub-Bass Center Lock (Side Low-Shelf):** $f_0 = 120\text{ Hz}, Q = 0.707, G = -3.5\text{ dB}$
- **Stereo Air Expansion (Side High-Shelf):** $f_0 = 1600\text{ Hz}, Q = 0.707, G = +2.4\text{ dB}$
- **Width Multiplier (`normal`):** $k_{\text{width}} = 1.0$
$$L_{\text{out}}[n] = M[n] + k_{\text{width}}\,S'[n], \qquad R_{\text{out}}[n] = M[n] - k_{\text{width}}\,S'[n]$$

### C. Loudness Normalization & Headroom Ceiling
- **Instagram Target:** Integrated loudness $\approx -13.4\text{ LUFS}$, peak ceiling $\approx -3.5\text{ dBFS}$ (`0` clipped samples, preventing mobile speaker/Bluetooth ALC pumping `"ki wki"`).
- **Applied Headroom Gain:** `0.71` (`-2.97 dB`), followed by silent peak-only ceiling limiter at `-0.3 dBFS` (`ratio = 12, attack = 2ms, release = 35ms`).

---

## 4. Important Diagnostic Note for Exact Next-Step Calibration
In these two screen recordings:
- The Instagram clip played **`YALA (Super Slowed)`**, whereas the App clip played **`YALA (Ultra Slowed)`** with **`غرفة (Room)`** enabled (~10–15% tempo/pitch difference + room reverb).
- Because the input tracks were not bit-identical, any blind difference `IG - App` mixes **both** Instagram's real-time audio engine AND the `Super Slowed` vs `Ultra Slowed` remix difference.
- **How to isolate the 100.0% pure Instagram equation (zero remix error):**
  Record 15 seconds of the **exact same audio clip** inside Instagram AND play that **exact same MP3** on our app with **"الصوت الأصلي"** (Raw) enabled, then pass both recordings + `docs/AUDIO_COEFFICIENTS_DATA.json` for deconvolution $H_{\text{exact}}(f) = \frac{Y_{\text{Instagram}}(f)}{X_{\text{Raw}}(f)}$.
