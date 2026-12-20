# Satisfactory Mod Development & Architecture Guide

> **Target Baseline:** Satisfactory **1.2+** | Satisfactory Mod Loader (**SML 3.12.x**) | Unreal Engine **`5.6.1-CSS`** | Wwise **`2025.1.6.9117`**
>
> **Official Documentation Hub:** [docs.ficsit.app](https://docs.ficsit.app/)

This guide provides an **architecture-first** blueprint for designing, structuring, building, and packaging mods for *Satisfactory*. It covers both **software architecture** (how Unreal Engine, SML, C++, Blueprints, multiplayer replication, and a multi-mod Git repository fit together) and **in-game building/structural architecture** (how custom buildables, holograms, snapping, and schematics work under the hood).

---

## Table of Contents

1. [How Satisfactory Modding Works Under the Hood](#1-how-satisfactory-modding-works-under-the-hood)
2. [Repository & Multi-Mod Workspace Architecture](#2-repository--multi-mod-workspace-architecture)
3. [Internal Mod Architecture: The C++ & Blueprint Split](#3-internal-mod-architecture-the-c--blueprint-split)
4. [SML Lifecycle & Mod Modules](#4-sml-lifecycle--mod-modules)
5. [State Persistence, Multiplayer & Dedicated Server Architecture](#5-state-persistence-multiplayer--dedicated-server-architecture)
6. [Extension & Hooking Architecture (From Cleanest to Lowest-Level)](#6-extension--hooking-architecture-from-cleanest-to-lowest-level)
7. [In-Game Building & Structural ("Architecture") Modding](#7-in-game-building--structural-architecture-modding)
8. [End-to-End Setup & Build Workflow](#8-end-to-end-setup--build-workflow)
9. [Open-Source Reference Mods & Examples](#9-open-source-reference-mods--examples)

---

## 1. How Satisfactory Modding Works Under the Hood

Unlike games that expose a sandboxed Lua or JSON scripting API out of the box, *Satisfactory* is a native **Unreal Engine 5** title running on a heavily customized engine branch maintained by Coffee Stain Studios (**`5.6.1-CSS`**).

Consequently, **a Satisfactory mod is an Unreal Engine Plugin (`.uplugin`)**—typically configured as a Game Feature / SML plugin—cooked and packaged against stub headers and data-only placeholder assets from the base game.

```mermaid
flowchart TD
    subgraph DevEnv["Development Environment (Design & Compile Time)"]
        UE["Unreal Engine 5.6.1-CSS<br/>(Custom CSS Fork)"]
        SP["SML Starter Project (FactoryGame.uproject)<br/>C++ Headers + Data-Only Base Game Asset Stubs"]
        WW["Audiokinetic Wwise 2025.1.6.9117<br/>(Required Audio Middleware Integration)"]
        MOD["Your Mod Plugin (Mods/YourMod/YourMod.uplugin)<br/>C++ Source + Blueprints + Meshes/UI"]
        ALP["Alpakit Editor Plugin<br/>Cooks Assets & Compiles Binaries (Win64 / Linux Server)"]
    end

    subgraph Runtime["Satisfactory Runtime (Player / Dedicated Server)"]
        SMM["Satisfactory Mod Manager (SMM)<br/>Installs .smod Packages & Resolves Dependencies"]
        BOOT["Bootstrapper & SML 3.12.x<br/>Loads Plugin DLLs/.so + Mounts Cooked .pak/.utoc"]
        FG["Satisfactory Base Game (FactoryGame)<br/>World, Buildables, Schematics, Networking"]
    end

    UE --> SP
    WW --> SP
    MOD --> SP
    SP --> ALP
    ALP -->|".smod / Cooked Plugin"| SMM
    SMM --> BOOT
    BOOT --> FG
```

### Core Ecosystem Components

| Component | Role in the Architecture |
| :--- | :--- |
| **Unreal Engine (`5.6.1-CSS`)** | Community-distributed build of Coffee Stain Studios' custom UE 5.6.1 fork. Standard Epic Games Launcher UE builds **cannot** compile or cook Satisfactory mods due to custom engine serialization and rendering changes. |
| **Starter Project (`SatisfactoryModLoader` repo)** | An Unreal project (`FactoryGame.uproject`) containing the `FactoryGame` C++ public headers, `SML` source, `Alpakit`, `ExampleMod`, and data-only stub `.uasset` files so your mod can reference base-game items, materials, and recipes without redistributing copyrighted game assets. |
| **SML (Satisfactory Mod Loader)** | Runtime framework (`v3.12.x` for Satisfactory 1.2) that discovers mod plugins, manages lifecycle modules, registers new content (recipes, schematics, buildables), provides Mod Configuration / Session Settings UIs, and executes C++ & Blueprint hooks. |
| **Wwise (`2025.1.6.9117`)** | *Satisfactory* replaces Unreal's native audio pipeline with Audiokinetic Wwise. The Starter Project requires exact-version Wwise integration to compile and cook—even for mods without custom audio. |
| **Alpakit (`SMLEditor`)** | Unreal Editor plugin that scaffolds new mod plugins and packages them for **Development** (auto-deploying directly to your local `Satisfactory/FactoryGame/Mods/` folder) or **Release** (multi-platform `.smod` archives for Windows Client, Windows Server, and Linux Dedicated Server). |
| **SMM & SMR (`ficsit.app`)** | **Satisfactory Mod Repository (SMR)** hosts published mods; **Satisfactory Mod Manager (SMM)** handles end-user installation, version matching, and local development profile management. |

---

## 2. Repository & Multi-Mod Workspace Architecture

### Key Architectural Principle: Decouple Your Repo from the Starter Project

The `SatisfactoryModLoader` Starter Project (`FactoryGame.uproject`) weighs several gigabytes once Wwise, `Intermediate/`, `Binaries/`, and `DerivedDataCache/` are populated, and its upstream history updates every time *Satisfactory* patches. **Do not commit the entire Starter Project into this repository.**

Instead, keep **this repository (`satisfactory_mods`)** purely for your own mod plugins, documentation, shared scripts, and raw source assets (e.g., `.blend` / `.fbx` / `.svg` files), and link each mod folder into a separate local clone of the Starter Project using **Windows Directory Junctions (`mklink /J`)**. This is the exact monorepo architecture used by prolific community modders (such as [SirDigby's `SatisfactoryMods` monorepo](https://github.com/mklierman/SatisfactoryMods)).

### Recommended Disk Layout

```text
D:\branches\
├── SML_Workspace\                        <-- Cloned from github.com/satisfactorymodding/SatisfactoryModLoader
│   ├── FactoryGame.uproject              <-- Opened in Unreal Engine 5.6.1-CSS & Visual Studio / Rider
│   ├── Source\                           <-- Base game header stubs & SML C++ source
│   ├── Content\                          <-- Base game data-only asset stubs
│   └── Mods\
│       ├── ExampleMod\                   <-- Built-in SML reference mod
│       ├── MyFirstArchMod\  ==========>  [Windows Directory Junction -> D:\branches\satisfactory_mods\mods\MyFirstArchMod]
│       └── MySecondMod\     ==========>  [Windows Directory Junction -> D:\branches\satisfactory_mods\mods\MySecondMod]
│
└── satisfactory_mods\                    <-- THIS GIT REPOSITORY (clean, fast, portable)
    ├── docs\
    │   └── satisfactory-modding-guide.md
    ├── raw_assets\                       <-- Optional: Blender (.blend), Substance, raw textures/icons
    ├── tools\                            <-- Helper PowerShell scripts (e.g., link-mods.ps1)
    └── mods\
        ├── MyFirstArchMod\               <-- Folder name MUST match Mod Reference (PascalCase)
        │   ├── MyFirstArchMod.uplugin    <-- Mod manifest, version, SML & mod dependencies
        │   ├── Config\
        │   │   └── AccessTransformers.ini
        │   ├── Content\                  <-- Blueprints, Root Modules, Schematics, Meshes (.uasset)
        │   ├── Resources\
        │   │   └── Icon128.png
        │   └── Source\
        │       └── MyFirstArchMod\       <-- Optional/Recommended C++ Module
        │           ├── MyFirstArchMod.Build.cs
        │           ├── Public\
        │           └── Private\
        └── MySecondMod\
            └── ...
```

### Creating the Directory Junction (PowerShell)

Once you create or move a mod plugin into `D:\branches\satisfactory_mods\mods\<ModReference>`, link it into the Starter Project with:

```powershell
New-Item -ItemType Junction `
  -Path "D:\branches\SML_Workspace\Mods\MyFirstArchMod" `
  -Target "D:\branches\satisfactory_mods\mods\MyFirstArchMod"
```

Unreal Engine, Visual Studio/Rider, and Alpakit treat directory junctions transparently as native folders, while Git inside `D:\branches\satisfactory_mods` only tracks your clean mod source and assets (be sure to `.gitignore` per-plugin `Binaries/` and `Intermediate/` folders!).

### Naming Constraint: The `ModReference`

Every mod has a permanent, unique **`ModReference`** (e.g., `StructuralSolutions`, `InfiniteNudge`):
- Must be alphanumeric (`PascalCase` by convention, no spaces or hyphens) and cannot start with a number.
- Must identically match `<ModReference>/<ModReference>.uplugin` and your published slug on `ficsit.app`.
- **Never rename `ModReference` after release**—doing so breaks existing player save games because Unreal serializes asset paths using `/<ModReference>/...`.

---

## 3. Internal Mod Architecture: The C++ & Blueprint Split

One of the most important architectural decisions in Satisfactory modding is dividing responsibilities cleanly between **C++** and **Blueprints**.

While pure-Blueprint mods (and pure-JSON `ContentLib` mods) are possible, **a hybrid C++ base + Blueprint asset layer** is the gold standard for maintainable, scalable mods:

```mermaid
flowchart LR
    subgraph CPP["C++ Layer (Source/ModRef/)"]
        C1["Custom Base Classes<br/>(AFGBuildable, AFGBuildableHologram)"]
        C2["World State & Save Logic<br/>(AModSubsystem + IFGSaveInterface)"]
        C3["Client-to-Server Networking<br/>(UFGRemoteCallObject RPCs)"]
        C4["Native Hooking<br/>(SUBSCRIBE_METHOD)"]
    end

    subgraph BP["Blueprint & Asset Layer (Content/)"]
        B1["Root Mod Modules<br/>(BP_GameWorldModule)"]
        B2["Data Definitions<br/>(UFGSchematic, UFGRecipe, Descriptors)"]
        B3["Concrete Buildable Prefabs<br/>(Meshes, Materials, Collision, Snapping)"]
        B4["UMG Widgets, Input Contexts,<br/>Asset Blueprint Hooks & Actor Mixins"]
    end

    C1 -->|"Inherited by"| B3
    C2 -->|"Referenced in"| B1
    B2 -->|"Registered by"| B1
    B3 -->|"Unlocked via"| B2
```

### Why Use Both?

1. **Never hardcode asset paths in C++ (`ConstructorHelpers::FObjectFinder`):** Hardcoded string paths in C++ are brittle and slow down loading. Instead, expose `UPROPERTY(EditDefaultsOnly)` fields (using `TObjectPtr<T>` or `TSubclassOf<T>`) on a C++ base class, and assign the assets visually in a Blueprint subclass inside the Unreal Editor.
2. **Keep Tick & Heavy Math in C++:** *Satisfactory* factories scale to tens of thousands of entities. Custom simulation ticks, hologram snapping math, and save serialization run orders of magnitude faster in C++.
3. **UE 5.6 (`SML 3.12`) C++ Conventions:**
   - Use **`TObjectPtr<UObjectType>`** instead of raw `UObjectType*` pointers for `UPROPERTY` class members (enforced across UE 5.6 headers).
   - Ensure your `<ModReference>.Build.cs` targets **`BuildSettingsVersion.V5`** and lists `"FactoryGame"` and `"SML"` in `PublicDependencyModuleNames`.

---

## 4. SML Lifecycle & Mod Modules

SML manages mod initialization through **Mod Modules** (`UModModule` subclasses). Rather than polling for world load events manually, SML automatically discovers and instantiates your mod's designated **Root Module** at each lifecycle boundary.

> **Constraint:** A mod can have **at most one Root Module (`bRootModule = true`) of each type** (`UGameInstanceModule`, `UGameWorldModule`, `UMenuWorldModule`). Sub-modules can be composed underneath a root module if you want to split large mods into feature sub-trees.

| Module Base Class | Lifecycle Scope | Primary Architectural Responsibilities |
| :--- | :--- | :--- |
| **`UGameInstanceModule`** | Created once at game startup; destroyed on game exit. | Register global **Mod Configurations**, custom global asset registries, input mapping contexts (`FGChildInputMappingContext`), or early initialization logic independent of any loaded save. |
| **`UGameWorldModule`** | Created every time a save/world loads; destroyed when returning to the Main Menu. | **Your mod's main gameplay entry point.** Declaratively registers:<br/>• `mSchematics` (`UFGSchematic` unlocks/milestones/AWESOME Shop items)<br/>• `mResearchTrees` (MAM trees)<br/>• `mModSubsystems` (`AModSubsystem` actors)<br/>• `mResourceSinkItemPointsTable` (AWESOME Sink point tables)<br/>• `mChatCommands` |
| **`UMenuWorldModule`** | Created whenever the 3D Main Menu world loads. | Main menu UI overlays or custom 3D scene props on the title screen. |

### Lifecycle Execution Phases

Every `UModModule` fires three ordered `DispatchLifecycleEvent` phases (`ELifecyclePhase`):
1. **`CONSTRUCTION`** — Early setup before standard world actors begin play.
2. **`INITIALIZATION`** — Primary phase where SML registers schematics, subsystems, and content arrays.
3. **`POST_INITIALIZATION`** — Safe phase for cross-mod integration or querying registries after all mods have registered their content.

---

## 5. State Persistence, Multiplayer & Dedicated Server Architecture

> **Architectural Rule #1:** *Never* design a Satisfactory mod for "Singleplayer first, Multiplayer later." Retrofitting replication in Unreal Engine requires rewriting your entire data flow. Furthermore, players expect mods on `ficsit.app` to run seamlessly on **Windows and Linux Dedicated Servers**.

### 1. Server Authority & Dedicated Server Safety
- **The Server owns truth:** Resource consumption, building placement, schematic unlocks, and inventory mutations must execute on the server (`HasAuthority() == true`).
- **Guard cosmetic code:** Dedicated servers have no local `APlayerController`, no HUD/UMG viewport, and do not render audio/particles visually. Always guard client-only UI/visual calls with `!IsRunningDedicatedServer()` or `IsLocallyControlled()`.

### 2. Global State & Save Persistence: `AModSubsystem`
When your mod needs world-level state or singleton logic (e.g., tracking custom architectural presets, global networks, or save-persistent counters):
- Subclass **`AModSubsystem`** in C++ (or Blueprint) and implement **`IFGSaveInterface`** (`ShouldSave_Implementation() { return true; }`).
- Mark persistent fields with **`UPROPERTY(SaveGame)`** (and `Replicated` if clients need to read them). Satisfactory's save serializer automatically saves and restores `SaveGame`-tagged properties, including `UObject*` / `AActor*` references.
- Set `ReplicationPolicy` on your `AModSubsystem` (e.g., `EModSubsystemReplicationPolicy::SpawnOnServer_Replicate` if clients need access, or `SpawnOnServer` for server-only state).
- Add the subsystem class to your `UGameWorldModule`'s **`Mod Subsystems`** array. Retrieve it anywhere via `AModSubsystem::Get<AMyCustomSubsystem>(WorldContext)`.

### 3. Client-to-Server Actions: `UFGRemoteCallObject` (RCO)
In Unreal Engine, a client can only invoke a `UFUNCTION(Server)` RPC on an Actor that the client's `APlayerController` **network-owns**. Clients do **not** own world buildings (`AFGBuildable`) or global `AModSubsystem` actors—so calling a `Server_` RPC directly on a building or UI widget from a client will silently fail!

Coffee Stain Studios solves this with **Remote Call Objects (`UFGRemoteCallObject`)**, which are instantiated per `AFGPlayerController` and owned by that client:

```cpp
UCLASS()
class MYFIRSTARCHMOD_API UMyArchRCO : public UFGRemoteCallObject
{
    GENERATED_BODY()
public:
    // Required by UE networking so the RCO channel replicates at least one property
    UPROPERTY(Replicated)
    bool bDummyReplicatedField = true;

    virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;

    // Called from client UI or build gun input; executes authoritatively on the Server!
    UFUNCTION(Server, Reliable)
    void Server_ApplyArchitecturalPreset(AFGBuildable* TargetBuildable, int32 PresetIndex);
};
```

- **Communication Summary:**
  - **Server $\rightarrow$ Clients:** Replicated properties / `OnRep_` callbacks / `NetMulticast` on `AModSubsystem` or `AFGBuildable`.
  - **Client $\rightarrow$ Server:** Call a `Server` RPC on your custom `UFGRemoteCallObject` (`PlayerController->GetRemoteCallObjectOfClass<UMyArchRCO>()`), which validates inputs and mutates the target `AFGBuildable` or `AModSubsystem` on the server.
- **Per-Save vs. Per-Install Config:**
  - Use SML **Mod Configurations** for client/install preferences (UI scale, keybind behavior, visual toggles).
  - Use SML **Session Settings** for gameplay rules tied to a specific save file (e.g., build cost multipliers), which SML automatically replicates to connected multiplayer clients.

---

## 6. Extension & Hooking Architecture (From Cleanest to Lowest-Level)

When modifying or extending base-game behavior, always prefer the **highest-level, least invasive mechanism** available so game updates don't break your mod:

| Tier | Mechanism | When to Use It | Update Resilience |
| :---: | :--- | :--- | :---: |
| **1** | **Standard Subclassing & SML Registration** | Adding new buildings (`AFGBuildable`), recipes (`UFGRecipe`), items, schematics (`UFGSchematic`), or subsystems (`AModSubsystem`). | **Highest** |
| **2** | **Data-Driven / `ContentLib`** | Pure data mods (adding/patching recipes, items, or schematic unlocks via JSON without custom logic) or exposing JSON extensibility for your own mod. | **Very High** |
| **3** | **Actor Mixins** *(SML 3.11+)* | Attaching custom components or extra `BeginPlay`/tick logic onto *existing* base-game Blueprint Actors without replacing the actor class. | **High** |
| **4** | **Asset-Based Blueprint Hooks** *(SML 3.11+)* | Intercepting or extending Blueprint-implemented base-game functions (common in base-game UI widgets like the HUD, Build Menu, MAM, or AWESOME Shop) via SML's visual Hook Graph assets. | **Medium–High** |
| **5** | **Access Transformers** (`Config/AccessTransformers.ini`) | Accessing `private`/`protected` C++ fields or methods in `FactoryGame` headers (`Friend`, `Accessor`, `BlueprintReadWrite`) without editing Starter Project header files. | **Medium–High** |
| **6** | **C++ Native Hooking** (`Patching/NativeHookManager.h`) | Intercepting native C++ functions in `FactoryGame` (`SUBSCRIBE_METHOD`, `SUBSCRIBE_METHOD_VIRTUAL`, `SUBSCRIBE_UOBJECT_METHOD_AFTER`) when no virtual override or delegate exists. | **Medium** *(re-verify on major patches)* |

### C++ Native Hooking Best Practices
If you need Tier 6 (`SUBSCRIBE_METHOD`), keep hooks minimal and defensive:
- Register hooks inside your C++ module's `StartupModule()`, guarded by **`#if !WITH_EDITOR`** if the hook should only fire in-game rather than inside the Unreal Editor!
- Prefer `SUBSCRIBE_METHOD_AFTER` whenever you only need to react to an event rather than override its return value or cancel execution (`scope.Cancel()`).
- Always let `scope(...)` run unless you intentionally replace the base function, so multiple mods hooking the same function remain compatible.

---

## 7. In-Game Building & Structural ("Architecture") Modding

In *Satisfactory*, structural building pieces—foundations, walls, roofs, pillars, beams, catwalks, barriers, and decorative frames—belong to the in-game **Architecture** category (typically unlocked via **AWESOME Shop** schematics). If you are building custom structural or architectural mods, understand how Satisfactory separates a structure into **five distinct classes/assets**:

```mermaid
flowchart LR
    SCH["1. UFGSchematic<br/>(EST_ResourceSink / AWESOME Shop)<br/>Coupon Cost & Shop Category"] -->|"Unlocks"| REC["2. UFGRecipe<br/>Build Gun Ingredients<br/>& 'Produced In: BuildGun'"]
    REC -->|"Produces"| DESC["3. UFGBuildingDescriptor<br/>Auto-generated or Custom<br/>Menu Name, Icon, Build Category"]
    DESC -->|"Spawns"| BLD["4. AFGBuildable Subclass<br/>Mesh, Collision, Paint Slots,<br/>Attachment Points"]
    BLD <-->|"Previewed & Placed by"| HOLO["5. AFGBuildableHologram<br/>Snapping, Rotation, Clearance,<br/>Zooping & Guidelines"]
```

### Key Architectural Classes for Structural Mods

1. **Choose the Right `AFGBuildable` Base Class:**
   - **`AFGBuildableFoundation`** / **`AFGBuildableRamp`**: Grid-aligned floor pieces supporting foundation snapping and zooping (`AFGFoundationHologram`).
   - **`AFGBuildableWall`** / **`AFGBuildableWallLightweight`**: Edge-snapping walls, windows, and angled walls (`AFGWallHologram`).
   - **`AFGBuildablePillar`** / **`AFGBuildableWalkway`**: Pillars and catwalks with dedicated snapping holograms.
   - **`AFGBuildableBeam`**: Freeform two-point / length-extruded structural beams (`AFGBeamHologram`), ideal for custom trusses, trim, cables, or pipes.
   - **`AFGBuildable` (Generic / Decorative)**: Props, lights, signs, or complex multi-part structures.

2. **Performance at Scale: Static & Lightweight Buildables:**
   - Structural mods can easily place **50,000+ pieces** in a single save.
   - **Disable Actor Ticking (`PrimaryActorTick.bCanEverTick = false`)** on all static architectural pieces!
   - Use base-game **Factory Material Instances** (`Factory_Inst` / CSS Customizer paintable shaders) so your meshes automatically integrate with Satisfactory's **Customizer** (swatches, finishes, concrete/asphalt/metal material swaps) and GPU instancing pipelines.
   - Investigate **`AFGLightweightBuildableSubsystem`** / lightweight buildable flags used by vanilla foundations and walls: lightweight buildables strip full `AActor` overhead down to compact data entries + Hierarchical Instanced Static Meshes (HISM) at runtime, saving massive amounts of memory and save/load time.

3. **Holograms (`AFGBuildableHologram`) Are Where Placement UX Lives:**
   - The `mHologramClass` property on your `AFGBuildable` determines how the Build Gun previews, snaps, rotates, zoops, and nudges the piece.
   - Reuse vanilla holograms (`AFGFoundationHologram`, `AFGWallHologram`, `AFGPillarHologram`, `AFGBeamHologram`) whenever possible—they give you **Zooping**, **Nudging**, **Guidelines**, and **Soft/Hard Clearance** for free!
   - Only subclass a Hologram in C++ when you need custom snapping rules, dynamic spline/procedural mesh generation, or multi-step placement modes (`UFGHologramBuildModeDescriptor`).

4. **Unlocking in the AWESOME Shop:**
   - Create a `UFGSchematic` asset with `Type` set to **`Resource Sink` (`EST_ResourceSink`)**.
   - Set its `Cost` to `Desc_ResourceSinkCoupon_C` (FICSIT Coupons), assign an AWESOME Shop category/subcategory (e.g., *Architecture*), add your `UFGRecipe` assets to its `Unlocks` (`BP_UnlockRecipe_C`), and list the schematic in your `UGameWorldModule`'s **`Schematics`** array.

---

## 8. End-to-End Setup & Build Workflow

### Step 1: Gain Access & Install `Unreal Engine 5.6.1-CSS`
*(GitHub hides private repositories behind a **404 Not Found** page until all three steps below are completed):*
1. **Link Epic Games $\leftrightarrow$ GitHub:** Connect your GitHub account at [`epicgames.com/account/connections`](https://www.epicgames.com/account/connections) and click **Join `@EpicGames`** in the invitation email/notification on [`github.com/EpicGames`](https://github.com/EpicGames). Verify that [`github.com/EpicGames/UnrealEngine`](https://github.com/EpicGames/UnrealEngine) loads without a 404.
2. **Unlock `satisfactorymodding/UnrealEngine`:** Visit [`https://linker.ficsit.app/link`](https://linker.ficsit.app/link), authorize with GitHub so it verifies your `@EpicGames` membership, and **accept the resulting GitHub invitation** to `satisfactorymodding/UnrealEngine` (check [`github.com/satisfactorymodding/UnrealEngine/invitations`](https://github.com/satisfactorymodding/UnrealEngine/invitations)).
3. **Download All Installer Parts:** Visit [`github.com/satisfactorymodding/UnrealEngine/releases/latest`](https://github.com/satisfactorymodding/UnrealEngine/releases/latest) and download **all** split installer files into the same folder:
   - `UnrealEngine-CSS-Editor-Win64.exe`
   - `UnrealEngine-CSS-Editor-Win64-1.bin` (and `-2.bin`, `-3.bin`, etc.)
4. Run `UnrealEngine-CSS-Editor-Win64.exe` to install the editor (requires ~40–60 GB). Verify it registers `5.6.1-CSS` under `HKCU\SOFTWARE\Epic Games\Unreal Engine\Builds`.

### Step 2: Clone the Starter Project & Integrate Wwise
1. Clone [`satisfactorymodding/SatisfactoryModLoader`](https://github.com/satisfactorymodding/SatisfactoryModLoader) into `D:\branches\SML_Workspace` on tag `v3.12.1`.
2. **Headless CLI Option (No Wwise Launcher GUI Needed):** Using the SML team's [`wwise-cli`](https://github.com/mircearoata/wwise-cli) (`tools\wwise-cli.exe`), run `.\tools\integrate-wwise.ps1` with your free Audiokinetic account credentials to download Wwise SDK **`2025.1.6.9117`** and integrate UE plugin **`2025.1.6.4248`** directly into `D:\branches\SML_Workspace\FactoryGame.uproject`.
3. **Alternative GUI Option:** Open **Audiokinetic Wwise Launcher** $\rightarrow$ **Unreal Engine** tab $\rightarrow$ browse to `D:\branches\SML_Workspace\FactoryGame.uproject` $\rightarrow$ **Integrate Wwise in Project**, switch dropdown from *Latest* to **All**, and select **`2025.1.6.9117`** (`2025.1.6.4248`). **Never click "Update" on Wwise prompts.**

### Step 3: Compile `FactoryEditor` (Headless CLI or IDE)
No C++ IDE is required if you have `Visual Studio Build Tools 2022` installed. You can compile the `FactoryEditor` target directly from PowerShell via `UnrealBuildTool`:

```powershell
& "D:\UnrealEngine-CSS\Engine\Build\BatchFiles\Build.bat" `
  FactoryEditor Win64 Development `
  -Project="D:\branches\SML_Workspace\FactoryGame.uproject" `
  -WaitMutex
```
*(Optional: Launch `FactoryGame.uproject` in `UnrealEditor.exe` whenever you need to create/inspect binary `.uasset` Blueprints, meshes, or materials).*

### Step 4: Scaffold a Mod Plugin & Link to This Repo
1. Create your plugin folder `D:\branches\satisfactory_mods\mods\<ModReference>` (containing `<ModReference>.uplugin` with `"BuiltInInitialFeatureState": "Active"`, `Source/<ModReference>/<ModReference>.Build.cs`, and `Public/` + `Private/` C++ files—use `D:\branches\SML_Workspace\Mods\GameFeatures\ExampleMod` as your reference template).
2. Create a Directory Junction (`mklink /J` / `New-Item -ItemType Junction`) from `D:\branches\SML_Workspace\Mods\GameFeatures\<ModReference>` (or `Mods\<ModReference>`) pointing to `D:\branches\satisfactory_mods\mods\<ModReference>`.

### Step 5: Test & Package (Headless CLI `RunUAT` or In-Editor Alpakit)
- **Headless CLI Packaging (Ideal for CLI / AI-Agent Workflows):**
  You can compile, cook, package, and deploy your mod straight to your Steam *Satisfactory* install from the terminal without opening Unreal Editor:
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
- **Maximizing Pure-Text / Code Authoring Without Blueprints:**
  - **Pure C++ Root Modules:** Set `bRootModule = true;` directly inside your C++ `UGameWorldModule` / `UGameInstanceModule` constructor—zero `.uasset` Blueprints needed for pure code/hook mods!
  - **Text-Based Content Definitions:** Pair C++ logic with **`ContentLib` JSON** files (`Recipes/`, `Schematics/`, `Items/`) to define unlocks and recipes in plain JSON rather than binary `.uasset` files.
  - **Automated Asset Importing:** When custom 3D meshes (`.fbx`) or icons (`.png`) need to be cooked into `.uasset` files, you can either import them via a headless Unreal Python commandlet (`UnrealEditor-Cmd.exe ... -ExecutePythonScript=import_assets.py`) or drop them into `UnrealEditor.exe` once.
- **In-Editor `Alpakit Dev` / `Alpakit Release`:** Available on the Unreal Editor toolbar for one-click visual packaging and multi-target (`Windows`, `WindowsServer`, `LinuxServer`) `.smod` release builds for [ficsit.app](https://ficsit.app/).

---

## 9. Open-Source Reference Mods & Examples

Studying battle-tested open-source mods is the fastest way to master Satisfactory's C++ headers and Blueprint patterns:

1. **`ExampleMod` (Built into the Starter Project)**
   - **Location:** `Mods/GameFeatures/ExampleMod` inside [`satisfactorymodding/SatisfactoryModLoader`](https://github.com/satisfactorymodding/SatisfactoryModLoader)
   - **What to study:** Canonical SML 3.12 setup for `UGameWorldModule`, `UMenuWorldModule`, Mod Configuration, custom items/buildables, CDO edits, and input mappings. See the *ExampleMod Feature List* on `docs.ficsit.app`.
2. **SirDigby's Multi-Mod Monorepo (`SatisfactoryMods`)**
   - **Repo:** [`github.com/mklierman/SatisfactoryMods`](https://github.com/mklierman/SatisfactoryMods)
   - **What to study:** Clean multi-mod monorepo layout containing *Infinite Nudge*, *Free Architecture*, *Quick Stack*, and *Infinite Dismantle*. Great examples of focused, surgical C++ hooks and hologram/build-gun interactions.
3. **`ContentLib`**
   - **Repo:** [`github.com/Nogg-aholic/ContentLib`](https://github.com/Nogg-aholic/ContentLib)
   - **What to study:** Dynamic runtime asset generation and registration of `UFGRecipe`, `UFGSchematic`, and item descriptors in C++.
4. **`FicsIt-Networks`**
   - **Repo:** [`github.com/Panakotta00/FicsIt-Networks`](https://github.com/Panakotta00/FicsIt-Networks)
   - **What to study:** Enterprise-scale C++ architecture in a Satisfactory mod—custom `AModSubsystem` managers, custom `AFGBuildable` networking components, RCO replication, custom UI, and persistence.
5. **Community Open-Source Directory & Discord**
   - **Directory:** [Open Source Examples on `docs.ficsit.app`](https://docs.ficsit.app/satisfactory-modding/latest/Development/OpenSourceExamples.html) (and look for the **Source** link in the sidebar of mods on [`ficsit.app`](https://ficsit.app/)).
   - **Community Hub:** The **Satisfactory Modding Discord** (`#help-using-docs`, `#mod-dev-discussion`) is actively staffed by SML maintainers and veteran modders.
