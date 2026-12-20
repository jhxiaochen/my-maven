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

### From a mod project (Gradle)

Projects stage their own artifact with `maven-publish` and push the result here.
The publishing machine never needs a clone of this repository: the push task
clones it into the project's `build/mymaven-work`, copies the staged tree over
`maven/`, commits and pushes.

Depths-Update implements this in `gradle/scripts/publish-mymaven.gradle`:

```powershell
./gradlew publishMyMavenPublicationToMyMavenStageRepository -Ppublish_to_mymaven=true   # stage into build/mymaven
./gradlew publishToMyMaven -Ppublish_to_mymaven=true                                   # stage + push
```

Coordinates come from `root_package` / `mod_id` / `mod_version`, and the published
artifact is the `remapJar` output (SRG names), so consumers use `modCompileOnly`.
Credentials are read from `-PmymavenToken=...`, then `MY_MAVEN_TOKEN`, otherwise
the local git credential helper is used.

In GitHub Actions:

```yaml
- name: Publish to my-maven
  run: ./gradlew publishToMyMaven -Ppublish_to_mymaven=true
  env:
    MY_MAVEN_TOKEN: ${{ secrets.MY_MAVEN_TOKEN }}
```

`MY_MAVEN_TOKEN` must be a personal access token with `contents: write` on
`jhxiaochen/my-maven`.

### Ad-hoc jars (no Gradle project)

`publish.ps1` stages a single jar with a generated POM. It is used for the
rebuilt WorldEdit jars, which have no Gradle project of their own:

```powershell
.\publish.ps1 -Jar <path> -Group <group> -Artifact <artifact> -Version <version> `
    -Name <name> -Url <project url> -License <license> -LicenseUrl <license url>
```

| Switch | Effect |
| --- | --- |
| *(none)* | Clone into a temporary directory, stage, commit and push |
| `-Local` | Stage into this checkout and do not push |
| `-RepoPath <dir>` | Work in an existing checkout instead of a temporary clone |
| `-NoPush` | Stage but skip commit/push |
| `-MetadataOnly` | Rewrite `maven-metadata.xml` for every staged artifact |
| `-Force` | Overwrite a coordinate that already exists |
| `-KeepTemp` | Keep the temporary clone for inspection |

### From this repository's Actions tab (no secret at all)

`Build and publish mod` builds a public mod repository on a GitHub runner and
commits the result here. It only uses the built-in `GITHUB_TOKEN`, so there is
nothing to configure: open **Actions → Build and publish mod → Run workflow** and
fill in the repository, ref, groupId, artifactId and (optionally) version. Leave
`version` empty to read `mod_version` from the project's `gradle.properties`.

The source project must already apply its `gradle/scripts/publish-mymaven.gradle`
so the staging task exists; the workflow discovers the task name automatically.
Pushing to `main` then triggers the regular `Publish Maven` deploy.

### Why the POM has no dependencies

The mod builds declare embedded/bundled mods as `implementation` (`embed` /
`contain` extend it), and `components.java` would copy those into the POM.
Consumers would then have to resolve `curse.maven:` and `modrinth:` coordinates
just to compile. Both publishing paths therefore emit a POM with no
`<dependencies>` at all, which is what a compile-only mod artifact should be.

## Layout

```
maven/<group as path>/<artifact>/
  maven-metadata.xml
  <version>/
    <artifact>-<version>.jar
    <artifact>-<version>.pom
    <artifact>-<version>.{md5,sha1,sha256,sha512}
```

`maven-metadata.xml` is rebuilt by `.github/workflows/publish.yml` on every
deploy from the version directories that are actually present, so it always
lists every version and never carries a stale checksum file.

## Version policy

A coordinate is never republished. Maven assumes immutability and both Gradle and
the local Maven cache will keep serving a stale artifact if a coordinate is
overwritten. Bump the version, or the build silently keeps resolving the old jar;
`publish.ps1` refuses to overwrite unless `-Force` is passed, and Gradle's
publishing task will simply produce an identical tree that has nothing to commit.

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
