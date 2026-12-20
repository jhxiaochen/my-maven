# my-maven

Static Maven repository for rebuilt Minecraft 1.12.2 / Forge artifacts.
Everything is served from the `gh-pages` branch at:

```
https://jhxiaochen.github.io/my-maven/
```

Plain HTTP, no authentication, no token — any build can resolve it.

## Artifacts

| Coordinate | What it is | Details |
| --- | --- | --- |
| `dev.xy177.worldedit:worldedit-forge-mc1.12.2` | WorldEdit Forge platform module from the height-extended / block-state fork | [docs/worldedit.md](docs/worldedit.md) |

## Consuming

```groovy
repositories {
    maven {
        name = 'MyMaven'
        url = 'https://jhxiaochen.github.io/my-maven/'
    }
}

dependencies {
    // Remapped (SRG) artifact: let Unimined remap it into development mappings.
    modCompileOnly 'dev.xy177.worldedit:worldedit-forge-mc1.12.2:6.1.2-dev-89322ee1'
    // Already dev-mapped artifact: remapping it again would break the names.
    // flatCompileOnly 'dev.xy177.worldedit:worldedit-forge-mc1.12.2:6.1.2-dev-89322ee1'
}
```

Every published POM declares no dependencies, so these artifacts never drag
transitive mods into a consumer's classpath. They are compile-time only; the
matching mod still has to be installed at runtime.

## Publishing

### From any machine or CI (no local clone required)

`tools/publish.ps1` shallow-clones the repository into a temporary directory,
stages the artifact, commits and pushes, then deletes the clone. Nothing is read
from or written to a working copy on the publishing machine, so it behaves the
same on every device.

```powershell
.\tools\publish.ps1 -Jar D:\build\depthsupdate-1.12.2-1.0.0.jar `
    -Group sayys.depthsupdate -Artifact depthsupdate -Version 1.12.2-1.0.0 `
    -Name "Depths Update" -Url https://github.com/DollanITH/Depths-Update `
    -License "GNU Affero General Public License v3.0" `
    -LicenseUrl https://www.gnu.org/licenses/agpl-3.0.html -Developer DollanITH
```

The push lands on `main`; `.github/workflows/publish.yml` then validates the
layout and deploys `maven/` to `gh-pages`.

Useful switches:

| Switch | Effect |
| --- | --- |
| `-Local` | Stage into the checkout this repository already is, do not push |
| `-RepoPath <dir>` | Work in an existing checkout instead of a temporary clone |
| `-NoPush` | Stage but skip commit/push (inspect the result first) |
| `-MetadataOnly` | Rewrite `maven-metadata.xml` for every staged artifact |
| `-Force` | Overwrite a coordinate that already exists |
| `-KeepTemp` | Keep the temporary clone for inspection |
| `-RepoUrl <url>` | Clone from another remote, e.g. `https://x-access-token:$TOKEN@github.com/jhxiaochen/my-maven.git` in CI |

From GitHub Actions in a project repository, grant the token access to this
repository and pass it through `-RepoUrl`:

```yaml
- name: Publish to my-maven
  shell: pwsh
  run: |
    ./tools/publish.ps1 -Jar build/libs/depthsupdate-1.12.2-1.0.0.jar `
      -Group sayys.depthsupdate -Artifact depthsupdate -Version 1.12.2-1.0.0 `
      -RepoUrl https://x-access-token:${{ secrets.MY_MAVEN_TOKEN }}@github.com/jhxiaochen/my-maven.git
```

`-Version` is mandatory for new projects. `-Commit` and `-BaseVersion` only
exist to build the WorldEdit `<base>-dev-<commit>` naming scheme.

### Why not Gradle `maven-publish`?

The build projects declare their embedded/bundled mods as `implementation`
(`embed` / `contain` extend it), and `components.java` copies those into the
POM. Consumers would then have to resolve `curse.maven:` and `modrinth:`
coordinates just to compile. Staging the built jar with this script keeps the
POM dependency-free, which is what a compile-only mod artifact should be.

## Layout

```
maven/<group as path>/<artifact>/
  maven-metadata.xml
  <version>/
    <artifact>-<version>.jar
    <artifact>-<version>.jar.sha1
    <artifact>-<version>.pom
    <artifact>-<version>.pom.sha1
```

`maven-metadata.xml` lists every staged version so IDEs and version lookups can
see them without downloading the directory listing. `.sha1` files are what
Gradle and Maven verify against.

## Version policy

A coordinate is never republished. Maven assumes immutability and both Gradle and
the local Maven cache will keep serving a stale artifact if a coordinate is
overwritten. Bump the version, or the build silently keeps resolving the old jar;
`tools/publish.ps1` refuses to overwrite unless `-Force` is passed.

The WorldEdit builds use `<base>-dev-<commit>`, for example
`6.1.11-dev-4fdf351e`. Those strings do not sort numerically, so prefer exact
coordinates over ranges or `latest` — the numeric prefix is only used to order
`maven-metadata.xml`.

Removing a version takes two steps: delete `<version>/` from `maven/` on `main`
and push, then delete the same directory from `gh-pages`, because the deploy step
runs with `keep_files: true` and never removes files by itself.

## Layout validation

CI refuses to deploy when a `.pom` has no matching `.jar`. Run the same check
locally before pushing:

```powershell
Get-ChildItem maven -Recurse -Filter *.pom | ForEach-Object {
    $jar = $_.FullName -replace '\.pom$', '.jar'
    if (-not (Test-Path -LiteralPath $jar)) { Write-Warning "missing jar: $jar" }
}
```

## License

Each artifact keeps its own upstream license; see the per-artifact document and
the POM of the version in question. This repository only redistributes built
artifacts.
