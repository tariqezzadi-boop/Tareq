# Instagram Audio DSP Equations (Extracted from `Screen_Recording_20261123-222139_Instagram_4f4d7ce4.mp4`)

> **Source Recording:** `public/assets/aistudio/Screen_Recording_20261123-222139_Instagram_4f4d7ce4.mp4`  
> **Stream Format:** `48000 Hz` Stereo, `192 kbps AAC-LC` (`duration = 48.38 s`)  
> **Cross-Reference Recording:** `public/assets/aistudio/Screen_Recording_20261123-221936_b24492ee.mp4` (App recording)  
> **Analysis Method:** `8192`-pt & `16384`-pt Hann-windowed Welch PSD, ITU-R BS.1770-4 / EBU R128 loudness & true-peak metering, 31-band ISO 1/3-octave decomposition (`20 Hz – 20 kHz`), Mid/Side phase correlation, and nonlinear least-squares biquad fitting.

---

## 1. Global & Section-by-Section Signal Telemetry (Measured Directly from Instagram Video)

| Segment | Time Range | Integrated Loudness | Loudness Range (LRA) | Mid RMS | Side RMS | Sample Peak | True Peak | Crest Factor | Clipped Samples | L/R Corr $\rho$ |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Full Clip** | `0.0 – 48.38s` | **-14.1 LUFS** | `7.3 LU` | `-14.91 dBFS` | `-23.70 dBFS` | `-3.54 dBFS` | **-3.3 dBTP** | `10.82 dB` | `0` | `0.7670` |
| **Intro** | `0.0 – 15.5s` | `-17.8 LUFS` | `2.6 LU` | `-19.41 dBFS` | `-28.61 dBFS` | `-6.56 dBFS` | `-6.4 dBTP` | `11.85 dB` | `0` | `0.7870` |
| **Drop 1** | `16.0 – 30.5s` | `-12.6 LUFS` | `1.0 LU` | `-13.17 dBFS` | `-22.17 dBFS` | `-3.90 dBFS` | `-3.9 dBTP` | `6.02 – 8.17 dB` | `0` | `0.7766` |
| **Drop 2** | `31.0 – 47.5s` | `-13.6 LUFS` | `7.0 LU` | `-14.01 dBFS` | `-22.46 dBFS` | `-3.54 dBFS` | `-3.3 dBTP` | `6.82 – 8.90 dB` | `0` | `0.7501` |

### Additional Measured Signal Properties (`IG Full`)
- **Sample Kurtosis (Mid):** $\kappa_M = 3.098$ (Gaussian reference $= 3.000$; confirms **zero hard clipping** and linear transient preservation, unlike over-driven brickwall clipping where $\kappa < 2.2$).
- **Drop Amplitude Percentiles (`16 – 44s`):** `P50 = -15.08 dBFS`, `P90 = -8.22 dBFS`, `P95 = -7.88 dBFS`, `P99 = -7.42 dBFS`, `P99.9 = -6.89 dBFS`, `P99.99 = -6.07 dBFS`, `Max = -3.54 dBFS`.
- **Spectral Centroid:** `251.6 Hz` | **Spectral Rolloff:** `85% = 486.3 Hz`, `95% = 996.1 Hz`, `99% = 2437.5 Hz`.
- **Drop-Break Decay Tail (`13.9s → 15.7s`):** Mid decays from `-22.77 dBFS` to `-50.65 dBFS` in `1.8 s` ($\approx -15.5\text{ dB/s} \Rightarrow RT_{60} \approx 3.8\text{ s}$ from the track's baked-in *Super Slowed* reverb tail; Instagram adds no extra artificial room delay).

---

## 2. Equation Set A — Loudness Normalization & Headroom Ceiling $D_{\text{IG}}[n]$

Instagram targets approximately **`-14.0 LUFS`** integrated playback loudness with at least **`-3.3 dBTP`** (`-3.54 dBFS` sample peak) safety headroom so mobile speaker / Bluetooth ALC never pumps or clips.

1. **ITU-R BS.1770-4 Loudness Normalization Gain:**
   $$g_{\text{norm}} = 10^{\frac{L_{\text{target}} - L_{\text{in}}}{20}}, \qquad L_{\text{target}} = -14.1\text{ LUFS}$$
   Combined with a peak-safety ceiling cap against the input sample peak $P_{\text{in,dBFS}}$:
   $$g_{\text{safe}} = \min\!\left(g_{\text{norm}},\; 10^{\frac{P_{\text{ceil}} - P_{\text{in,dBFS}}}{20}}\right), \qquad P_{\text{ceil}} = -3.30\text{ dBFS}\;\; (A_{\text{ceil}} = 10^{-3.30/20} = 0.6839)$$

2. **Transparent Peak-Guard Limiter (Zero Hard-Clipping Law):**
   For envelope detector $e[n] = \max(|x_L[n]|, |x_R[n]|)$ with fast attack $\tau_a = 2\text{ ms}$ and release $\tau_r = 35\text{ ms}$:
   $$\alpha_a = e^{-\frac{1}{f_s \tau_a}} = 0.989637, \qquad \alpha_r = e^{-\frac{1}{f_s \tau_r}} = 0.999405 \quad (f_s = 48000\text{ Hz})$$
   $$env[n] = \begin{cases} \alpha_a\,env[n-1] + (1 - \alpha_a)\,e[n], & e[n] > env[n-1] \\ \alpha_r\,env[n-1] + (1 - \alpha_r)\,e[n], & e[n] \le env[n-1] \end{cases}$$
   With threshold $T_{\text{dB}} = -3.3\text{ dBFS}$ (or emergency guard $-0.3\text{ dBFS}$ after pre-gain $g_0 = 0.71$) and ratio $R = 12:1$:
   $$G_{\text{lim}}[n] = \begin{cases} 1, & 20\log_{10}(env[n]) \le T_{\text{dB}} \\ 10^{\frac{(T_{\text{dB}} - 20\log_{10}(env[n]))\left(1 - \frac{1}{R}\right)}{20}}, & 20\log_{10}(env[n]) > T_{\text{dB}} \end{cases}$$

---

## 3. Equation Set B — Intrinsic Spectral Envelope Law $E_{\text{IG}}(f)$

Fitting linear regressions in $\log_2(f)$ directly across Instagram's 31 ISO 1/3-octave bands (`Rel1k`, where $E_{\text{IG}}(1000\text{ Hz}) = 0\text{ dB}$) yields a 5-region piecewise spectral law:

$$E_{\text{IG}}(f)\;[\text{dB rel 1 kHz}] \approx \begin{cases} +11.27 + 34.34\,\log_2\!\left(\dfrac{f}{31.5}\right), & 20 \le f < 31.5\text{ Hz} \quad (\text{RMSE}=0.54\text{ dB}) \\[6pt] +11.27 - 9.31\,\log_2\!\left(\dfrac{f}{31.5}\right), & 31.5 \le f < 80\text{ Hz} \quad (\text{RMSE}=0.55\text{ dB}) \\[6pt] -0.04 + 0.28\,\log_2\!\left(\dfrac{f}{280}\right), & 80 \le f < 1000\text{ Hz} \quad (\text{RMSE}=1.01\text{ dB}) \\[6pt] -4.36\,\log_2\!\left(\dfrac{f}{1000}\right), & 1000 \le f < 10000\text{ Hz} \quad (\text{RMSE}=1.46\text{ dB}) \\[6pt] -18.13 - 34.89\,\log_2\!\left(\dfrac{f}{10000}\right), & 10000 \le f \le 20000\text{ Hz} \quad (\text{RMSE}=3.33\text{ dB}) \end{cases}$$

### Key Physical Signatures Measured from Fine Bins ($\Delta f = 2.93\text{ Hz}$)
1. **Steep Subsonic High-Pass (`< 30 Hz`):** Energy drops from `+14.22 dB` (`32.2 Hz`) and `+12.25 dB` (`29.3 Hz`) down to `+1.16 dB` (`23.4 Hz`) and `-6.16 dB` (`20.5 Hz`) — a **`+34.3 dB/oct`** sub-rumble rolloff.
2. **Dead-Flat Midrange (`80 – 1000 Hz`):** Mean `-0.04 dB`, slope `+0.28 dB/oct` (stays within `±1.9 dB` across 3.6 octaves, zero boxy `100–630 Hz` hump).
3. **Warm High-Frequency Taper (`1 – 10 kHz`):** Smooth **`-4.36 dB/oct`** slope (warmer than `-3.0 dB/oct` pink noise by `-1.36 dB/oct`, eliminating `2–6 kHz` digital harshness).
4. **AAC-LC `192 kbps` Brickwall Rolloff (`> 15.5 kHz`):** Rolls off steeply from `-53.67 dB` (`15 kHz`) to `-60.78 dB` (`16 kHz`), `-72.76 dB` (`18 kHz`), and `-97.18 dB` (`20 kHz`) before hitting the `-102.3 dB` noise floor at `21 kHz`.

### Complete Measured 31-Band Profile (`IG Full`, `IG Drop 1`, `IG Drop 2`)

| Freq (Hz) | IG Full Rel1k (dB) | IG Drop 1 Rel1k (dB) | IG Drop 2 Rel1k (dB) | IG Full Width $S-M$ (dB) | IG Full L/R Corr $\rho$ |
|---:|---:|---:|---:|---:|---:|
| 20 | -11.25 | -10.76 | -10.84 | -15.47 | 0.9452 |
| 25 | +0.96 | +1.44 | +1.20 | -19.33 | 0.9772 |
| 31.5 | +11.27 | +11.31 | +11.50 | -21.33 | 0.9856 |
| 40 | +8.56 | +8.67 | +7.99 | -22.78 | 0.9897 |
| 50 | +6.13 | +6.09 | +5.51 | -18.12 | 0.9698 |
| 63 | +1.39 | +0.35 | +0.11 | -8.29 | 0.7418 |
| 80 | -0.72 | -1.65 | -2.17 | -5.30 | 0.5453 |
| 100 | -1.96 | -2.62 | -2.37 | -4.94 | 0.5144 |
| 125 | -1.41 | -0.95 | -1.95 | -2.05 | 0.2322 |
| 160 | +1.76 | +1.84 | +0.89 | -5.92 | 0.5927 |
| 200 | +1.09 | +0.29 | +0.91 | -5.95 | 0.5950 |
| 250 | +0.10 | -0.82 | +0.34 | -5.51 | 0.5615 |
| 315 | +0.72 | -0.78 | +0.10 | -2.32 | 0.2648 |
| 400 | +0.38 | -0.79 | +0.15 | -4.09 | 0.4400 |
| 500 | -1.25 | -2.02 | -0.56 | -3.82 | 0.4137 |
| 630 | +0.18 | -1.36 | +1.29 | -4.27 | 0.4554 |
| 800 | +0.67 | -0.07 | +0.02 | -3.73 | 0.4130 |
| **1000** | **0.00** | **0.00** | **0.00** | -4.15 | 0.4455 |
| 1250 | -3.66 | -4.65 | -2.84 | -4.34 | 0.4645 |
| 1600 | -6.23 | -6.49 | -6.13 | -4.49 | 0.4772 |
| 2000 | -8.85 | -9.48 | -8.60 | -5.43 | 0.5544 |
| 2500 | -9.47 | -9.92 | -8.91 | -6.37 | 0.6254 |
| 3150 | -9.63 | -10.54 | -8.78 | -7.25 | 0.6842 |
| 4000 | -12.09 | -12.66 | -11.72 | -7.95 | 0.7243 |
| 5000 | -13.52 | -13.71 | -13.77 | -8.12 | 0.7330 |
| 6300 | -12.34 | -13.39 | -12.71 | -7.99 | 0.7264 |
| 8000 | -13.30 | -14.04 | -14.32 | -8.94 | 0.7741 |
| 10000 | -18.13 | -18.72 | -18.72 | -7.51 | 0.6991 |
| 12500 | -25.35 | -25.27 | -26.24 | -7.46 | 0.6967 |
| 16000 | -34.56 | -34.58 | -34.85 | -8.29 | 0.7423 |
| 20000 | -54.17 | -54.90 | -53.59 | -9.27 | 0.7970 |

---

## 4. Equation Set C — Discrete-Time Spectral Transfer Functions $H(z)$ ($f_s = 48000\text{ Hz}$)

Each biquad stage $k \in \{1 \dots 7\}$ implements the standard normalized Direct Form I difference equation:
$$H(z) = \prod_{k=1}^{7} \frac{b_{0,k} + b_{1,k} z^{-1} + b_{2,k} z^{-2}}{1 + a_{1,k} z^{-1} + a_{2,k} z^{-2}}$$
$$y_k[n] = b_{0,k}\,x_k[n] + b_{1,k}\,x_k[n-1] + b_{2,k}\,x_k[n-2] - a_{1,k}\,y_k[n-1] - a_{2,k}\,y_k[n-2]$$
where $\omega_0 = \frac{2\pi f_0}{f_s}$, $\alpha = \frac{\sin\omega_0}{2Q}$, and $A = 10^{G_{\text{dB}}/40}$.

### Model C1: Direct Broad-Q Empirical Fit (`IG_Drop1 - App_Drop`, `RMSE = 1.39 dB` across `25 Hz – 16 kHz`)
*(Captures the exact broad spectral difference between the Instagram recording and the old App recording, with $Q$ constrained to $[0.55, 1.15]$.)*

| # | Stage | Type | $f_0$ (Hz) | $Q$ | $G$ (dB) | $b_0$ (`48kHz`) | $b_1$ (`48kHz`) | $b_2$ (`48kHz`) | $a_1$ (`48kHz`) | $a_2$ (`48kHz`) |
|---:|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | Subsonic Rumble HPF | High-Pass | 32.0 | 0.550 | 0.00 | `0.9962021` | `-1.9924042` | `0.9962021` | `-1.9923955` | `0.9924129` |
| 2 | Sub-Bass Weight | Peaking | 49.8 | 1.150 | +4.50 | `1.0014804` | `-1.9955958` | `0.9941577` | `-1.9955958` | `0.9956381` |
| 3 | Upper-Bass Boom Tuck | Peaking | 86.4 | 1.150 | -5.60 | `0.9967957` | `-1.9863867` | `0.9897181` | `-1.9863867` | `0.9865138` |
| 4 | Low-Mid Mud Clear | Peaking | 588.8 | 0.650 | -6.00 | `0.9614916` | `-1.8401211` | `0.8841080` | `-1.8401211` | `0.8455996` |
| 5 | Presence / Vocal Anchor | Peaking | 874.1 | 1.150 | +6.00 | `1.0337886` | `-1.9194669` | `0.8983124` | `-1.9194669` | `0.9321010` |
| 6 | Upper-Mid Glare Tamer | Peaking | 4926.8 | 0.550 | -3.30 | `0.8742327` | `-0.9623534` | `0.3299944` | `-0.9623534` | `0.2042272` |
| 7 | Silk Air Extension | High-Shelf | 11942.5 | 0.707 | +8.00 | `1.5880934` | `-0.4392621` | `0.2938903` | `0.2593085` | `0.1834131` |

### Model C2: Clean Mastering Coefficients (`RMSE = 1.87 dB`, Remix-Invariant Production Curve)
*(Because the Instagram clip is `YALA (Super Slowed)` while the App clip is `YALA (Ultra Slowed)` + old `Room` reverb, Model C2 avoids over-compensating remix tempo/pitch shifts while enforcing Instagram's clean spectral balance.)*

| # | Stage | Type | $f_0$ (Hz) | $Q$ | $G$ (dB) | $b_0$ (`48kHz`) | $b_1$ (`48kHz`) | $b_2$ (`48kHz`) | $a_1$ (`48kHz`) | $a_2$ (`48kHz`) |
|---:|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | Subsonic DC/Rumble HPF | High-Pass | 24.0 | 0.707 | 0.00 | `0.9977807` | `-1.9955614` | `0.9977807` | `-1.9955565` | `0.9955663` |
| 2 | Tight Sub Trim | Peaking | 52.0 | 1.000 | -0.60 | `0.9997657` | `-1.9929326` | `0.9932131` | `-1.9929326` | `0.9929788` |
| 3 | Upper-Bass Boom Tuck | Peaking | 125.0 | 0.750 | -2.40 | `0.9970139` | `-1.9749977` | `0.9782482` | `-1.9749977` | `0.9752621` |
| 4 | Low-Mid Mud Clear | Peaking | 330.0 | 0.800 | -2.40 | `0.9927436` | `-1.9380766` | `0.9471427` | `-1.9380766` | `0.9398863` |
| 5 | Vocal / Lead Focus | Peaking | 950.0 | 1.050 | +1.20 | `1.0077399` | `-1.8808785` | `0.8877760` | `-1.8808785` | `0.8955158` |
| 6 | Digital Glare Tamer | Peaking | 3400.0 | 0.650 | -2.10 | `0.9415740` | `-1.3140790` | `0.5143317` | `-1.3140790` | `0.4559056` |
| 7 | Silk Air Extension | High-Shelf | 11500.0 | 0.707 | +2.80* | `1.1821753` | `-0.2017756` | `0.2088371` | `0.0176819` | `0.1715549` |

*\*When playback rate $r < 1.0$ (Slowed / 432 Hz), add dynamic air recovery: $G_{\text{air}}(r) = 2.8 + 4.5 \cdot \max(0,\, 1 - r)\text{ dB}$.*

---

## 5. Equation Set D — Mid/Side Stereo Width & Phase Equation $W_{\text{IG}}(z)$

Encode Left/Right into Mid/Side:
$$M[n] = \frac{L[n] + R[n]}{2}, \qquad S[n] = \frac{L[n] - R[n]}{2}$$
Decode back to stereo after filtering $S[n] \xrightarrow{W(z)} S'[n]$:
$$L_{\text{out}}[n] = M[n] + k_w\,S'[n], \qquad R_{\text{out}}[n] = M[n] - k_w\,S'[n], \qquad k_w = 1.0$$

### Model D1: Direct Measured Instagram Side-to-Mid Curve $W_{\text{IG}}(z)$ (`RMSE = 2.03 dB` across `20 Hz – 16 kHz`)
Measured directly on `IG Full`: sub-bass `< 50 Hz` is tightly mono-locked ($\rho_{LR} \in [0.945, 0.990]$, $S - M \in [-18.1, -22.8]\text{ dB}$), midrange `80 – 1600 Hz` sits at $S - M \approx -3.7\text{ to }-5.9\text{ dB}$, and highs `> 2.2 kHz` taper to $-7.5\text{ to }-8.9\text{ dB}$:

$$W_{\text{IG}}(z) = 10^{-3.70/20} \cdot H_{\text{LS}}(z; 60\text{ Hz}, 0.707, -16.9\text{ dB}) \cdot H_{\text{HS}}(z; 2200\text{ Hz}, 0.707, -4.4\text{ dB})$$

| Stage | Type | $f_0$ (Hz) | $Q$ | $G$ (dB) | $b_0$ (`48kHz`) | $b_1$ (`48kHz`) | $b_2$ (`48kHz`) | $a_1$ (`48kHz`) | $a_2$ (`48kHz`) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Baseline Side Gain | Scalar $g_0$ | — | — | -3.70 | `0.6531306` | `0` | `0` | `0` | `0` |
| Sub-Bass Mono Lock | Low-Shelf | 60.0 | 0.707 | -16.90 | `0.9943966` | `-1.9820016` | `0.9876280` | `-1.9819323` | `0.9820940` |
| Upper-Air Width Taper | High-Shelf | 2200.0 | 0.707 | -4.40 | `0.6341960` | `-0.9795111` | `0.3998479` | `-1.6435683` | `0.6981012` |

### Model D2: Differential Stereo Correction $W_{\text{diff}}(z)$ (App $\to$ Instagram)
Compared to the old App recording, Instagram is **`2.2–3.8 dB` tighter mono** at `31.5–63 Hz` and **`1.5–2.9 dB` wider** across `1.6–6.3 kHz`:

$$W_{\text{diff}}(z) = H_{\text{LS}}(z; 120\text{ Hz}, 0.707, -3.5\text{ dB}) \cdot H_{\text{HS}}(z; 1600\text{ Hz}, 0.707, +2.4\text{ dB})$$

| Stage | Type | $f_0$ (Hz) | $Q$ | $G$ (dB) | $b_0$ (`48kHz`) | $b_1$ (`48kHz`) | $b_2$ (`48kHz`) | $a_1$ (`48kHz`) | $a_2$ (`48kHz`) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Sub-Bass Center Lock | Low-Shelf | 120.0 | 0.707 | -3.50 | `0.9977607` | `-1.9754783` | `0.9779169` | `-1.9754289` | `0.9757270` |
| Stereo Air Expansion | High-Shelf | 1600.0 | 0.707 | +2.40 | `1.2916922` | `-2.2279824` | `0.9795795` | `-1.6848719` | `0.7281613` |

---

## 6. Complete Unified End-to-End Instagram Audio Chain

$$x_{L,R}[n] \xrightarrow{\;H_{\text{IG}}(z)\;} \tilde{x}_{L,R}[n] \xrightarrow{\;\mathbf{M/S} + W(z)\;} \hat{x}_{L,R}[n] \xrightarrow{\;\times\, g_{\text{safe}}\;} \xrightarrow{\;G_{\text{lim}}[n]\;(-3.3\text{ dBFS} / -0.3\text{ dBFS})} y_{L,R}[n]$$

1. **Spectral Shaping $H_{\text{IG}}(z)$:** Remove `< 27 Hz` subsonic rumble (`+34 dB/oct`), keep `80–1000 Hz` flat within `±1.8 dB`, tame `100–630 Hz` boxiness, smooth `2–6 kHz` glare (`-4.36 dB/oct` warm tilt), and preserve air clarity.
2. **Frequency-Selective Spatial Image $W(z)$:** Lock `< 60 Hz` sub-bass to center mono ($\rho_{LR} \ge 0.95$) while maintaining clean stereo presence in `1.6–6.3 kHz`.
3. **Loudness & Headroom Discipline $D_{\text{IG}}[n]$:** Target `-14.1 LUFS` (`±0.5 LU`) with peak ceiling `-3.3 dBTP` (`-3.54 dBFS` sample peak), zero hard clipping ($\kappa_M \approx 3.1$), and zero excess reverb wet tail (`dry = 1.0`, `wet = 0.0` in Normal mode).
