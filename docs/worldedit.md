# WorldEdit Forge (1.12.2)

Rebuilt **WorldEdit Forge** platform jars for Minecraft 1.12.2, taken from the
fork at [DollanITH/WorldEdit](https://github.com/DollanITH/WorldEdit).

```
dev.xy177.worldedit:worldedit-forge-mc1.12.2
```

## Builds

Latest build: `6.1.2-dev-99e59410` (base version 6.1.2, fork commit `99e59410`).
It adds generic named block-state input and suggestions, including mixed numeric
ID/metadata forms, modded blocks, and metadata precedence for properties encoded
by legacy metadata. It also adds biome, item, tree, direction, snapshot, schematic,
and command-path completions across WorldEdit commands.

Older builds carry only the fork's height-range extension: `HeightManager`
extends the minimum and maximum Y of a world, and `MixinForgeWorld` forwards
`getMinY`/`getMaxY` to it.

| Version | Base | Fork commit |
| --- | --- | --- |
| `6.1.2-dev-99e59410` | 6.1.2 | `99e59410` |
| `6.1.2-dev-89322ee1` | 6.1.2 | `89322ee1` |
| `6.1.11-dev-4fdf351e` | 6.1.11 | `4fdf351e` |

## Consuming

```groovy
repositories {
    maven {
        name = 'MyMaven'
        url = 'https://jhxiaochen.github.io/my-maven/'
    }
}

dependencies {
    // Compile-time only: this jar is MCP-named, do not remap it.
    flatCompileOnly 'dev.xy177.worldedit:worldedit-forge-mc1.12.2:6.1.2-dev-99e59410'
}
```

`flatCompileOnly` is used by the consuming projects so Unimined does not try to
remap this already-built dev jar. Declaring it as `modCompileOnly` would run the
jar through the searge-to-mcp remapper a second time and break the names.

## Publishing a new build

```powershell
.\publish.ps1 -Jar "E:\WorldEdit\we\worldedit-forge\build\libs\worldedit-forge-mc1.12.2-6.1.2-dev.jar" -BaseVersion "6.1.2"
```

`-BaseVersion` must match the `version` in the fork's `build.gradle` (it is
`6.1.11` by default, so a 6.1.2 build needs it passed explicitly). Unless
`-Version` is given, the suffix comes from the fork's `HEAD`
(`WORLDEDIT_REPO`, default `E:\WorldEdit\we`); pass `-Version` or `-Commit` when
the jar was built from a different commit, or when publishing from a machine that
does not have the fork checked out.

The root `publish.ps1` is a thin wrapper over `tools/publish.ps1`: it clones the
repository into a temporary directory, stages the artifact and pushes, so the
publishing machine needs neither a clone of this repository nor the `E:` drive.
Add `-Local` to stage into a checkout and skip the push.

## POM

Each POM is a **modified version** of WorldEdit and records where the build came
from:

```xml
<properties>
  <worldedit.fork.commit>89322ee1</worldedit.fork.commit>
  <worldedit.fork.build.date>2026-12-11T01:11:09Z</worldedit.fork.build.date>
  <worldedit.upstream.source>https://github.com/EngineHub/WorldEdit</worldedit.upstream.source>
</properties>
```

## License

WorldEdit as a whole is licensed under the **GNU General Public License v3.0**,
and new contributions are licensed under the **GNU Lesser General Public License
v3.0**. The original `LICENSE.txt` of the upstream project applies unchanged;
this repository only redistributes built artifacts.

- Upstream source: https://github.com/EngineHub/WorldEdit
- Corresponding source of these builds (modified version, remapped to SRG names):
  https://github.com/DollanITH/WorldEdit
- GPLv3 text: https://www.gnu.org/licenses/gpl-3.0.html
