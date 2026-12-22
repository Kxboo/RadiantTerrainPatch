# Radiant Terrain Patch

Lets the Black Ops 3 Mod Tools' Radiant load **8K terrain pictures**. Stock Radiant stops at 4096.

### [Open the easy guide →](https://kxboo.github.io/RadiantTerrainPatch/)

## Use it

1. [Download](https://github.com/Kxboo/RadiantTerrainPatch/archive/refs/heads/main.zip) and unzip.
2. Close Radiant. Double-click **`RadiantPatch.bat`**.
3. Type **1**, press Enter. Done.

To undo it, run it again and type **3**.

## Do I need it?

You do if Radiant's log says this:

```
ERROR: Image size (8192,8192) exceeds the limit of 8192
```

(The message is misleading. Stock Radiant really stops at 4096.)

| | Needs the patch |
|---|---|
| Seeing 8K terrain in Radiant | Yes |
| The Launcher's **Light** step, which runs Radiant | Yes |
| The Launcher's **Link** step | No |
| Playing the finished map | No |

## Good to know

- **It edits your own Radiant** and keeps the stock file beside it. No game files are in this download.
- **If it doesn't recognize your Radiant, it changes nothing.**
- **Steam undoes it** when you verify or update the Mod Tools. Run it again.
- **Don't use 8192 pictures of the types HDR, Eye Caustic or Custom.** A patched Radiant may crash on them.
- **Option 2** also raises the light probe limit of one sun volume from 250 to 284. Leave it off unless you hit that limit.

## More

- [How it works](docs/HOW-IT-WORKS.md): every byte it changes, and how it was tested
- [Tests](tests/test_radiant_patch.py)

Not affiliated with Activision, Treyarch or Valve.
