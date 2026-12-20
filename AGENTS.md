# AGENTS.md — Satisfactory Mods Repository

## Project Overview
This repository (`D:\branches\satisfactory_mods`) is an **architecture-first multi-mod monorepo** for the game *Satisfactory* (**Satisfactory 1.2+ / SML `v3.12.1` / Unreal Engine `5.6.1-CSS`**).

Development is performed **strictly via headless CLI / AI coding agents** (e.g., Claude Code / Antigravity) with **no C++ IDE** (no Visual Studio IDE or JetBrains Rider). Always read [`docs/satisfactory-modding-guide.md`](docs/satisfactory-modding-guide.md) before designing new mods or altering build workflows.

---

## Verified Local Environment & Paths

The complete headless build and packaging toolchain is installed, configured, and verified on this machine:

| Resource | Local Path / Details |
| :--- | :--- |
| **This Mod Repository** | `D:\branches\satisfactory_mods` |
| **Unreal Engine (`5.6.1-CSS`)** | `D:\UnrealEngine-CSS` *(registered in `HKCU:\Software\Epic Games\Unreal Engine\Builds`)* |
| **SML Starter Project (`v3.12.1`)** | `D:\branches\SML_Workspace` (`FactoryGame.uproject`, includes `ExampleMod` under `Mods\GameFeatures\ExampleMod`) |
| **Wwise Integration** | SDK `2025.1.6.9117` / UE Plugin `2025.1.6.4248` integrated & patched in `D:\branches\SML_Workspace\Plugins\Wwise` *(cached in `%LOCALAPPDATA%\wwise-cli`; helper at `tools\integrate-wwise.ps1` using gitignored `tools\wwise-cli.exe`)* |
| **C++ Toolchain** | `Visual Studio Build Tools 2022` (`MSVC v143 14.44`, `Windows 11 SDK 10.0.26100`, `.NET Framework 4.6.2 & 4.8`, `.NET 8`) |
| **Steam *Satisfactory* Install** | `D:\SteamLibrary\steamapps\common\Satisfactory` *(Satisfactory Mod Manager is also installed)* |

> **Pre-Built Status:** `FactoryEditor Win64 Development` (`393/393` targets) has already been compiled cleanly against `D:\branches\SML_Workspace\FactoryGame.uproject`. Incremental C++ mod compiles take only seconds.

---

## Repository & Coding Conventions

1. **Keep This Repository Decoupled from `SML_Workspace`:**
   - Never copy or commit the Starter Project, engine files, `.exe` tools, or Unreal build outputs (`Binaries/`, `Intermediate/`, `Saved/`, `DerivedDataCache/`) into this repo.
   - Author each mod in `D:\branches\satisfactory_mods\mods\<ModReference>\` (`PascalCase`, matching `<ModReference>.uplugin`—never rename `ModReference` once released).
   - Expose each mod to Unreal/Alpakit via a **Windows Directory Junction**:
     ```powershell
     New-Item -ItemType Junction `
       -Path "D:\branches\SML_Workspace\Mods\GameFeatures\<ModReference>" `
       -Target "D:\branches\satisfactory_mods\mods\<ModReference>"
     ```
     *(Use `Mods\<ModReference>` only if creating a non-GameFeature plugin; compare against `D:\branches\SML_Workspace\Mods\GameFeatures\ExampleMod\ExampleMod.uplugin`).*

2. **Headless CLI-First Mod Architecture:**
   - Minimize binary `.uasset` surface area wherever practical so code remains diffable and editable in text:
     - **Pure C++ Root Modules:** Set `bRootModule = true;` directly inside your C++ `UGameWorldModule` / `UGameInstanceModule` constructor when Blueprint asset wiring isn't required.
     - **Text-Based Data Definitions:** Prefer `ContentLib` JSON files or C++ runtime registration for recipes, items, and schematics over hand-clicked binary Blueprints when feasible.
     - **Asset Imports:** When custom 3D meshes (`.fbx`) or textures/icons (`.png`) must be serialized as `.uasset` files, prefer scripted headless imports via `UnrealEditor-Cmd.exe ... -ExecutePythonScript=...` (`PythonScriptPlugin` and `EditorScriptingUtilities` are already enabled in `FactoryGame.uproject`).

3. **UE `5.6.1-CSS` & Multiplayer Rules:**
   - Target `BuildSettingsVersion.V5` in `<ModReference>.Build.cs` with `"FactoryGame"` and `"SML"` dependencies.
   - Use `TObjectPtr<T>` instead of raw pointers for `UPROPERTY` class members.
   - Design **server-authoritatively** from day one (Singleplayer, Multiplayer, and Dedicated Server safe):
     - World state & save persistence: `AModSubsystem` implementing `IFGSaveInterface` with `UPROPERTY(SaveGame)`.
     - Client $\rightarrow$ Server RPCs: `UFGRemoteCallObject` subclass (with at least one dummy `UPROPERTY(Replicated)` field).
     - Guard client-only UI/audio/cosmetic code with `!IsRunningDedicatedServer()`.
   - Prefer higher-level extension mechanisms (subclassing, `ContentLib`, Actor Mixins, Access Transformers in `Config/AccessTransformers.ini`) before dropping down to native C++ `SUBSCRIBE_METHOD` hooks (`#if !WITH_EDITOR`).

---

## Verified Headless CLI Commands

### 1. Fast C++ Compile Verification
Run this after C++ edits to verify compilation and inspect compiler diagnostics:

```powershell
& "D:\UnrealEngine-CSS\Engine\Build\BatchFiles\Build.bat" `
  FactoryEditor Win64 Development `
  -Project="D:\branches\SML_Workspace\FactoryGame.uproject" `
  -WaitMutex
```

### 2. Cook, Package & Deploy Mod to Local Steam *Satisfactory*
Compiles Shipping binaries, cooks plugin content, packages the mod, and deploys it directly to the local Steam installation:

```powershell
& "D:\UnrealEngine-CSS\Engine\Build\BatchFiles\RunUAT.bat" `
  -ScriptsForProject="D:\branches\SML_Workspace\FactoryGame.uproject" `
  PackagePlugin `
  -Project="D:\branches\SML_Workspace\FactoryGame.uproject" `
  -dlcname="<ModReference>" `
  -merge -build -clientconfig=Shipping -platform=Win64 `
  -nocompileeditor -installed `
  -CopyToGameDirectory_Windows="D:\SteamLibrary\steamapps\common\Satisfactory"
```
*(Add `-server -serverconfig=Shipping -serverplatform=Win64+Linux` when building full multi-target release archives once the UE v25 Clang 18.1.0 Linux cross-compile toolchain is installed).*

---

## Current Project Status
- [x] Research Satisfactory 1.2 / SML 3.12 / UE `5.6.1-CSS` architecture and document in [`docs/satisfactory-modding-guide.md`](docs/satisfactory-modding-guide.md).
- [x] Install & verify headless C++ compiler (`VS Build Tools 2022` + `.NET 4.6.2 Targeting Pack`), `Unreal Engine 5.6.1-CSS` (`D:\UnrealEngine-CSS`), `SML_Workspace` (`v3.12.1`), and Wwise `2025.1.6.9117.4248`.
- [x] Verify full baseline `FactoryEditor` C++ compilation (`393/393` actions succeeded).
- [ ] **Next Step:** Design architecture and scaffold the first mod under `mods/<ModReference>/`.
