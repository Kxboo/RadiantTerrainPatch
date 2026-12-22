# How it works

For people who want to check it. To just use it, see the [README](../README.md).

## The problem

Radiant checks every picture before it loads it. The check stops at **4096**, although its own error text says 8192. Pictures over that are refused, so large terrain has no textures in Radiant.

Raising the number alone is not enough. Radiant turns 8-bit pictures into 64 bits a pixel in memory. For 8192 x 8192 that size no longer fits in 32 bits: it wraps around to 0, and Radiant then writes into memory it never got. So the patch also makes that sum 64-bit.

## The 8K patch: 5 places, 32 bytes

| File offset | Stock | Patched | What it is |
|---|---|---|---|
| 17235962 | `41 81 f8 00 10 00 00` | `41 81 f8 00 20 00 00` | width limit 4096 → 8192 |
| 17235975 | `41 81 f9 00 10 00 00` | `41 81 f9 00 20 00 00` | height limit 4096 → 8192 |
| 17233447 | `0f af 4f 04 0f af 0f c1 e9 03` | `e9 71 00 00 00 90 90 90 90 90` | jump to the new sum |
| 17233565 | 19 unused bytes (`cc`) | `0f af 4f 04 8b 07 48 0f af c8 48 c1 e9 03 e9 81 ff ff ff` | the sum in 64 bits, then back |
| 70259468 | `9d 02 07 01` | `b0 02 07 01` | unwind table covers the new code |

## Optional: 284 light probes, 5 places, 9 bytes

| File offset | Stock | Patched | What it is |
|---|---|---|---|
| 5360325 | `81 3c 03 fa 00 00 00` | `81 3c 03 1c 01 00 00` | probes allowed in a sun volume |
| 5360338 | `41 b8 fa 00 00 00` | `41 b8 1c 01 00 00` | the same number in the error text |
| 18602923 | `41 bd fa 00 00 00` | `41 bd 1c 01 00 00` | probes the renderer looks at |
| 54065804 | `fa 00 00 00` | `1c 01 00 00` | probe buffer entries |
| 54065948 | `08 00 00 00` | `09 00 00 00` | probe mask words |

## Which Radiant it accepts

The public Mod Tools build 5284267. The tool compares the whole file by SHA-256 and leaves any other file alone.

| Radiant | SHA-256 |
|---|---|
| Stock | `b44c6d21426b9e33b4463345020671613efdc7678bd39e3b36d54634eb851091` |
| 8K | `1b4e38b7bcbc35c03bf024e5ee26eb7bff30a300f4c3559eaa67c852b89c9e26` |
| 284 probes | `9ae83b19079d193595361fd6b686d11908bf96162ef19fafffa7e4ee273b5110` |
| Both | `dba9451719f9d446195788f452cf3f27c3350024f69b1f57f022a277ad6ff6d5` |

## What was tested

- **8K:** used from November 2 to December 19, 2026 on five maps with 8192 terrain.
- **Link without the patch:** on December 22, 2026 a map with 8192 terrain was linked with stock Radiant. The Link converted the pictures itself, and they are in the finished map at full size.
- **284 probes:** one large Zombies map was compiled, lit, linked and played with 284.
- **The tool:** the tests run on throwaway copies. They cover on, off, a Steam verify in between, a Radiant that is open, missing rights, an unknown file, and a swap that fails halfway.

## Not known

- It has been run on one Windows 11 PC. Other setups, such as strict antivirus rules, are untested.
- 8192 x 8192 pictures of the types HDR, Eye Caustic or Custom may crash a patched Radiant. Stock refuses them.
- The Asset Property Editor has the same 4096 check. This patch doesn't change it.

## Command line

```
powershell -ExecutionPolicy Bypass -File RadiantPatch.ps1 -Action status
powershell -ExecutionPolicy Bypass -File RadiantPatch.ps1 -Action on
powershell -ExecutionPolicy Bypass -File RadiantPatch.ps1 -Action on -Probes
powershell -ExecutionPolicy Bypass -File RadiantPatch.ps1 -Action off
```

Add `-Bo3 "<your Black Ops 3 folder>"` if it isn't found by itself.
