# ENSA Games — Setup, Context & Continuation Guide

This file documents everything in the repository, what is stored on GitHub Releases, and how to restore and continue development on any new PC without depending on local machine state.

---

## 1. Repositories & Releases Overview

| Component | Repository / Location | Branch | What It Contains |
| :--- | :--- | :--- | :--- |
| **Full Campus Game + Launcher + VR** | `https://github.com/Marwane-Haddane/ensaf-campus-game` | `main` (`art/campus-quality-presets` merged) | Godot 4.3 project: launcher, Incident Response, Operation Blackout, After Hours (Zombie RPG), ENSA campus, PC VR, and Quest 3S build tooling (`Build-Quest3S.ps1`). |
| **Standalone Auditorium VR Edition** | `https://github.com/Marwane-Haddane/metaQuest-VRgame` | `main` | Lightweight standalone ENSA Auditorium edition (`auditorium-game`) with fast threaded section loading, interactive cinema remote/screen, Kali workstation + browser, fountain, and Quest 3S support. |
| **Editable Blender Sources (`.blend`)** | `ensaf-campus-game` Release `v0.3.0` → `ENSA-Blender-Sources-v0.3.0.zip` | — | `3D-modeling/` (`campus-design-v4`..`v10`, `3d models`, `references`, `tools`, `model-sample`) + standalone `.blend` files (`ENSA_Auditorium_High.blend`, `ensa-teaching-interior-form.blend`, `chaise.blend`, `poubelle.blend`). |
| **Standalone Builds & Quest APKs** | GitHub Releases (`v0.3.0`) on both repos | — | Windows zips (`ENSA-Games-Windows-v0.3.0.zip`, `ENSA-Auditorium-Windows-v0.3.0.zip`) and Quest 3S APKs (`ENSA-Games-Quest3S.apk`, `ENSA-Auditorium-Quest3S.apk`). |

---

## 2. Game Context & Modes

- **Engine:** Godot 4.3 (GDScript, GL Compatibility renderer on desktop; OpenXR / Mobile Vulkan for VR).
- **Cybersecurity — Incident Response (`Mission 01: The borrowed session`):** First-person campus mission at the training workstation (`design/GAMEPLAY.md`, `design/incident.json`). Seven ordered actions on a simulated Linux-style desktop (`pwd`, `ls`, `cd`, `cat`, `ir help`, `ir report`) with an evidence journal and debrief.
- **Cybersecurity — Operation Blackout (`CY-2026-002`):** Network investigation, Python permutation exercise, log preservation, and remediation inside the virtual workstation (`design/BLACKOUT.md`). Uses Python 3 on `PATH` if installed, or its bounded built-in AST interpreter.
- **Zombie Survival — After Hours:** Mode in the launcher where players restore power, meet Shaun, fight/evade infected enemies, upgrade gear, and reach extraction.
- **Auditorium & Campus Exploration:** Interactive reception/atrium/cream doors (`E`), quick-travel (`Tab`), auditorium cinema remote (`E` / `R` / `C` / `F` / `F11`), server rack inspection (`E`), and Low/Medium/High graphics presets.
- **VR Support:** Meta Quest 3S standalone ARM64 APK (`Build-Quest3S.ps1`) and PC VR via Meta Horizon Link (`PLAY-VR.cmd`).

### Key Documentation in This Repo
- `README.md` — Play, controls, Quest 3S, PC VR, and project structure.
- `docs/ENSA-GAMES-ARCHITECTURE.md` — Launcher lifecycle, mode adapters, saves, and settings.
- `design/GAMEPLAY.md` & `design/BLACKOUT.md` — Cybersecurity mission designs.
- `ASSET-APPROVALS.md` & `CREDITS.md` — 3D model provenance and licenses.

---

## 3. Where the 3D Models Live

- **Runtime models (already in Git / Git LFS):**
  - `assets/campus.glb` & `assets/campus_low.glb` (stored in **Git LFS**).
  - `assets/user_models/` (desk, chair, server racks, gamer setup, bench, bin).
  - `assets/props/` (`telecommande.glb`, `fountain.glb`) and `assets/vegetation_high/`.
  - `assets/antigravity/zombie/` (characters, weapons, props).
- **Editable `.blend` files (in GitHub Release `v0.3.0`):**
  - Download `ENSA-Blender-Sources-v0.3.0.zip` from `ensaf-campus-game` Releases if you want to edit campus/prop `.blend` files in Blender and re-export `.glb`s.

---

## 4. Fresh PC Setup Instructions (From GitHub Only)

### Step 1 — Install Git LFS & Clone
`runtime/Godot.exe`, `assets/campus.glb`, and `assets/campus_low.glb` use **Git LFS**.

```powershell
git lfs install
git clone https://github.com/Marwane-Haddane/ensaf-campus-game.git
cd ensaf-campus-game
git lfs pull
```

### Step 2 — First-Time Godot Asset Import (Rebuilds `.godot/`)
Run `EDIT.cmd` once (or import headless) so Godot generates `.godot/imported/`:

```powershell
.\EDIT.cmd
```
After the initial import, double-click `PLAY.cmd` to run on Windows, or `PLAY-VR.cmd` for PC VR (with Meta Horizon Link OpenXR enabled).

### Step 3 — Optional: In-Game Browser (`cef_artifacts/`)
`cef_artifacts/` (~327 MB, `gdcef` Chromium runtime) is gitignored. Without it, web links fall back to your system browser.
- To restore it: download `gdcef` **`v0.17.0-godot4`** (Windows release artifacts) from `https://github.com/Lecrapouille/gdcef/releases` and place `cef_artifacts/` in the repo root (and optionally copy it to `../auditorium-game/cef_artifacts/`).

### Step 4 — Optional: Meta Quest 3S APK Build (`addons/godotopenxrvendors/`, Export Templates, JDK 17)
`addons/godotopenxrvendors/` and `tmp/quest3s-build/` are gitignored and downloaded automatically by `Build-Quest3S.ps1`.
1. Install **Android SDK** (via Android Studio SDK Manager: Android 14 / API 34, Build-Tools, Platform-Tools).
2. Enable Developer Mode on the Quest 3S and connect via USB-C.
3. Run:
   ```powershell
   .\Build-Quest3S.ps1 -DownloadDependencies -Install
   ```
   This downloads portable OpenJDK 17, Godot `4.3-stable` export templates, and `godotopenxrvendors` `3.1.2-stable`, exports `output/ENSA-Games-Quest3S.apk`, and installs it on the headset.

---

## 5. Verification Commands

```powershell
# Headless smoke test (mission, grounding, destinations)
.\runtime\Godot.exe --headless --path . -- --smoke-test

# Training state unit test
.\runtime\Godot.exe --headless --path . --script res://tests/training_state_test.gd

# Launcher XR opening test
.\runtime\Godot.exe --headless --path . --script res://tests/launcher_xr_opening_test.gd
```
